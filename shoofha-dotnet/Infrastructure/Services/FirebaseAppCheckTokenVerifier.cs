using System;
using System.Collections.Generic;
using System.IdentityModel.Tokens.Jwt;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Extensions.Logging;
using Microsoft.IdentityModel.Tokens;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>Supplies the signing keys used to validate App Check tokens.
    /// Abstracted so tests can inject a local key instead of reaching the network.</summary>
    public interface IAppCheckKeyProvider
    {
        Task<IEnumerable<SecurityKey>> GetSigningKeysAsync(CancellationToken cancellationToken);
    }

    /// <summary>
    /// Fetches and caches Google's App Check JWKS.
    ///
    /// Cached because the document changes rarely and a network round trip per
    /// request would put Google's availability directly in the path of every API
    /// call. On a fetch failure the last good key set is reused if there is one —
    /// otherwise verification fails, which with Enforce=false means requests still
    /// flow (monitor mode) and with Enforce=true means we fail closed rather than
    /// silently accepting unverified tokens.
    /// </summary>
    public sealed class FirebaseAppCheckKeyProvider : IAppCheckKeyProvider
    {
        private readonly IHttpClientFactory _httpClientFactory;
        private readonly AppCheckOptions _options;
        private readonly ILogger<FirebaseAppCheckKeyProvider> _logger;

        private readonly SemaphoreSlim _refreshLock = new(1, 1);
        private IEnumerable<SecurityKey>? _cachedKeys;
        private DateTimeOffset _cachedAt = DateTimeOffset.MinValue;

        public FirebaseAppCheckKeyProvider(
            IHttpClientFactory httpClientFactory,
            AppCheckOptions options,
            ILogger<FirebaseAppCheckKeyProvider> logger)
        {
            _httpClientFactory = httpClientFactory;
            _options = options;
            _logger = logger;
        }

        public async Task<IEnumerable<SecurityKey>> GetSigningKeysAsync(CancellationToken cancellationToken)
        {
            if (_cachedKeys != null &&
                DateTimeOffset.UtcNow - _cachedAt < _options.JwksCacheDuration)
            {
                return _cachedKeys;
            }

            await _refreshLock.WaitAsync(cancellationToken);
            try
            {
                // Re-check: another caller may have refreshed while we waited.
                if (_cachedKeys != null &&
                    DateTimeOffset.UtcNow - _cachedAt < _options.JwksCacheDuration)
                {
                    return _cachedKeys;
                }

                var client = _httpClientFactory.CreateClient("appcheck-jwks");
                var json = await client.GetStringAsync(_options.JwksUri, cancellationToken);
                var keys = new JsonWebKeySet(json).GetSigningKeys();

                _cachedKeys = keys;
                _cachedAt = DateTimeOffset.UtcNow;
                return keys;
            }
            catch (Exception ex)
            {
                if (_cachedKeys != null)
                {
                    _logger.LogWarning(ex,
                        "App Check JWKS refresh failed; continuing with the cached key set.");
                    return _cachedKeys;
                }

                _logger.LogError(ex, "App Check JWKS fetch failed and no cached key set exists.");
                return Array.Empty<SecurityKey>();
            }
            finally
            {
                // Must always release: a leaked permit would deadlock every
                // subsequent refresh, and with a 60-minute cache that failure
                // would surface long after the request that caused it.
                _refreshLock.Release();
            }
        }
    }

    /// <summary>
    /// Verifies Firebase App Check tokens.
    ///
    /// WHAT THIS IS FOR: App Check attests that a request came from a genuine build
    /// of the app on a genuine device. It is an anti-abuse signal and nothing more.
    /// It NEVER answers "who is this user?" and must never be treated as
    /// authorization — the JWT bearer identity and the account/ownership checks in
    /// each controller remain the only authorization mechanism. A valid App Check
    /// token on a request that lacks ownership of a resource is still a denial.
    /// </summary>
    public sealed class FirebaseAppCheckTokenVerifier : IAppCheckTokenVerifier
    {
        private readonly IAppCheckKeyProvider _keyProvider;
        private readonly AppCheckOptions _options;
        private readonly IRedisCacheService _cache;
        private readonly ILogger<FirebaseAppCheckTokenVerifier> _logger;

        private static readonly JwtSecurityTokenHandler Handler = new() { MapInboundClaims = false };

        public FirebaseAppCheckTokenVerifier(
            IAppCheckKeyProvider keyProvider,
            AppCheckOptions options,
            IRedisCacheService cache,
            ILogger<FirebaseAppCheckTokenVerifier> logger)
        {
            _keyProvider = keyProvider;
            _options = options;
            _cache = cache;
            _logger = logger;
        }

        public async Task<AppCheckResult> VerifyAsync(
            string? token, CancellationToken cancellationToken = default)
        {
            if (string.IsNullOrWhiteSpace(token))
                return AppCheckResult.Fail(AppCheckFailure.Missing);

            if (!_options.IsConfigured)
            {
                // No project number: we cannot check the audience, so we cannot
                // verify anything meaningfully. Say so rather than pretending.
                _logger.LogError("App Check verification attempted with no ProjectNumber configured.");
                return AppCheckResult.Fail(AppCheckFailure.NotConfigured);
            }

            if (!Handler.CanReadToken(token))
                return AppCheckResult.Fail(AppCheckFailure.Malformed);

            var keys = await _keyProvider.GetSigningKeysAsync(cancellationToken);
            if (!keys.Any())
                return AppCheckResult.Fail(AppCheckFailure.InvalidSignature);

            var parameters = new TokenValidationParameters
            {
                ValidateIssuer = true,
                ValidIssuer = _options.ExpectedIssuer,
                ValidateAudience = true,
                ValidAudience = _options.ExpectedAudience,
                ValidateLifetime = true,
                ValidateIssuerSigningKey = true,
                IssuerSigningKeys = keys,
                ClockSkew = _options.ClockSkew,
                // App Check tokens are RS256. Pinning the algorithm blocks the
                // classic "alg: none" and HMAC-confusion downgrades.
                ValidAlgorithms = new[] { SecurityAlgorithms.RsaSha256 }
            };

            System.Security.Claims.ClaimsPrincipal principal;
            SecurityToken validated;
            try
            {
                principal = Handler.ValidateToken(token, parameters, out validated);
            }
            catch (SecurityTokenExpiredException)
            {
                return AppCheckResult.Fail(AppCheckFailure.Expired);
            }
            catch (SecurityTokenInvalidAudienceException)
            {
                return AppCheckResult.Fail(AppCheckFailure.WrongAudience);
            }
            catch (SecurityTokenInvalidIssuerException)
            {
                return AppCheckResult.Fail(AppCheckFailure.WrongIssuer);
            }
            catch (SecurityTokenInvalidSignatureException)
            {
                return AppCheckResult.Fail(AppCheckFailure.InvalidSignature);
            }
            catch (SecurityTokenException)
            {
                return AppCheckResult.Fail(AppCheckFailure.Malformed);
            }
            catch (ArgumentException)
            {
                return AppCheckResult.Fail(AppCheckFailure.Malformed);
            }

            var appId = principal.FindFirst("sub")?.Value;

            if (_options.RejectReplayedTokens)
            {
                var replayed = await IsReplayAsync(token, validated.ValidTo, cancellationToken);
                if (replayed) return AppCheckResult.Fail(AppCheckFailure.Replayed);
            }

            return AppCheckResult.Success(appId);
        }

        /// <summary>
        /// Single-use enforcement backed by the shared cache.
        ///
        /// SCOPE, stated precisely so this is not mistaken for more than it is:
        /// it rejects a token this deployment has already accepted, for as long as
        /// that token would otherwise remain valid. It relies on the cache being
        /// shared across instances; with a per-instance cache a replay against a
        /// different instance would not be caught. Google's own replay protection
        /// (the App Check `consume` API) is authoritative and independent of this.
        ///
        /// Off by default because it requires every legitimate client to fetch a
        /// fresh token per request, which the current Flutter client does not do.
        /// </summary>
        private async Task<bool> IsReplayAsync(
            string token, DateTime validTo, CancellationToken cancellationToken)
        {
            // Key on a hash, never the token itself — a cache dump must not leak
            // usable credentials.
            var hash = Convert.ToHexString(
                SHA256.HashData(Encoding.UTF8.GetBytes(token)));
            var key = $"appcheck:seen:{hash}";

            var seen = await _cache.GetAsync<string>(key);
            if (!string.IsNullOrEmpty(seen)) return true;

            var ttl = validTo - DateTime.UtcNow;
            if (ttl <= TimeSpan.Zero) ttl = TimeSpan.FromMinutes(1);

            await _cache.SetAsync(key, "1", ttl);
            return false;
        }
    }
}
