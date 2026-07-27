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

        /// <summary>
        /// Forces a JWKS refetch, ignoring the cache TTL, when a token presents a
        /// `kid` the cached set does not contain.
        ///
        /// WHY THIS IS NEEDED: Google rotates App Check signing keys. Between a
        /// rotation and the cache expiring — up to 60 minutes by default — every
        /// token signed with the new key fails verification against a stale key
        /// set. In monitor mode that is an hour of false alarms; with enforcement
        /// on it is an hour of locked-out clients. Waiting for a TTL to expire is
        /// the wrong response to "we have positive evidence the cache is stale".
        ///
        /// MUST BE RATE-LIMITED BY THE IMPLEMENTATION. An unknown kid is
        /// attacker-controllable: anyone can mint an unsigned JWT with
        /// `kid: "whatever"`. Refetching unconditionally would turn that into an
        /// amplified request flood against Google's JWKS endpoint, sourced from us.
        /// </summary>
        Task<IEnumerable<SecurityKey>> RefreshForUnknownKeyAsync(
            string? keyId, CancellationToken cancellationToken);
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

        /// <summary>
        /// The key set and the time it was fetched, as ONE immutable value.
        ///
        /// WHY A SNAPSHOT AND NOT TWO FIELDS: `_cachedKeys` and `_cachedAt` were
        /// separate mutable fields read without synchronisation. A reader could
        /// observe a newly assigned key set alongside the OLD timestamp (or the
        /// reverse), because the two writes are independent and unordered as seen
        /// from another thread. The consequences run both ways — treating a fresh
        /// set as expired, or a stale set as fresh — and a torn read of a non-volatile
        /// reference has no guarantee of visibility at all. Publishing a single
        /// reference makes the pair atomic by construction: a reader sees either
        /// the whole old snapshot or the whole new one.
        /// </summary>
        private sealed record KeySnapshot(IReadOnlyList<SecurityKey> Keys, DateTimeOffset FetchedAt);

        private volatile KeySnapshot? _snapshot;

        /// <summary>When a forced (unknown-kid) refresh was last permitted. Read and
        /// written only under <see cref="_refreshLock"/>.</summary>
        private DateTimeOffset _lastForcedRefresh = DateTimeOffset.MinValue;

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
            var current = _snapshot;
            if (IsFresh(current)) return current!.Keys;

            return await RefreshAsync(force: false, cancellationToken);
        }

        public async Task<IEnumerable<SecurityKey>> RefreshForUnknownKeyAsync(
            string? keyId, CancellationToken cancellationToken)
        {
            var current = _snapshot;

            // Already have this kid — nothing to do. This is also the cheap
            // rejection for a replayed unknown-kid probe once the real rotation has
            // been picked up.
            if (current != null && ContainsKey(current.Keys, keyId))
                return current.Keys;

            return await RefreshAsync(force: true, cancellationToken);
        }

        private bool IsFresh(KeySnapshot? snapshot) =>
            snapshot != null &&
            DateTimeOffset.UtcNow - snapshot.FetchedAt < _options.JwksCacheDuration;

        private static bool ContainsKey(IReadOnlyList<SecurityKey> keys, string? keyId)
        {
            if (string.IsNullOrEmpty(keyId)) return false;
            foreach (var key in keys)
                if (string.Equals(key.KeyId, keyId, StringComparison.Ordinal)) return true;
            return false;
        }

        private async Task<IEnumerable<SecurityKey>> RefreshAsync(
            bool force, CancellationToken cancellationToken)
        {
            await _refreshLock.WaitAsync(cancellationToken);
            try
            {
                // Re-check: another caller may have refreshed while we waited.
                var current = _snapshot;
                if (!force && IsFresh(current)) return current!.Keys;

                if (force)
                {
                    // RATE LIMIT. An unknown kid is attacker-controllable — anyone
                    // can mint a JWT with `kid: "whatever"` — so an unconditional
                    // refetch would let a stream of junk tokens turn this service
                    // into an amplifier against Google's JWKS endpoint. One forced
                    // refresh per interval is enough to pick up a real rotation
                    // promptly while capping the outbound rate at a constant.
                    var since = DateTimeOffset.UtcNow - _lastForcedRefresh;
                    if (since < _options.ForcedRefreshInterval)
                    {
                        _logger.LogDebug(
                            "App Check forced JWKS refresh suppressed (last was {Seconds:F0}s ago).",
                            since.TotalSeconds);
                        return current?.Keys ?? (IReadOnlyList<SecurityKey>)Array.Empty<SecurityKey>();
                    }

                    _lastForcedRefresh = DateTimeOffset.UtcNow;
                }

                var client = _httpClientFactory.CreateClient("appcheck-jwks");
                var json = await client.GetStringAsync(_options.JwksUri, cancellationToken);
                var keys = new JsonWebKeySet(json).GetSigningKeys().ToList();

                // Published as one reference — see KeySnapshot.
                _snapshot = new KeySnapshot(keys, DateTimeOffset.UtcNow);
                return keys;
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                var fallback = _snapshot;
                if (fallback != null)
                {
                    _logger.LogWarning(ex,
                        "App Check JWKS refresh failed; continuing with the cached key set.");
                    return fallback.Keys;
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

            // ── Key rotation ──────────────────────────────────────────────
            // If the token names a `kid` the cached set does not hold, Google has
            // very likely rotated. Refetch NOW rather than waiting out the cache
            // TTL, during which every genuine token would fail. The provider
            // rate-limits this, because an unknown kid is attacker-controllable.
            //
            // Reading the header is safe here: CanReadToken already succeeded, and
            // nothing from the header is TRUSTED — it only selects which verified
            // key set to attempt validation against. The signature check below is
            // unchanged and remains the only thing that decides validity.
            var keyId = TryReadKeyId(token);
            if (keyId != null && !keys.Any(k => string.Equals(k.KeyId, keyId, StringComparison.Ordinal)))
            {
                keys = await _keyProvider.RefreshForUnknownKeyAsync(keyId, cancellationToken);
            }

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
        /// Reads the `kid` header without validating anything.
        ///
        /// Returns null on any problem rather than throwing: this value is only a
        /// HINT about which key set to fetch. It never influences whether the token
        /// is accepted — that remains entirely the signature check under pinned
        /// RS256 — so a malformed or hostile header can at worst cause a
        /// rate-limited JWKS refresh.
        /// </summary>
        private static string? TryReadKeyId(string token)
        {
            try
            {
                return Handler.ReadJwtToken(token).Header?.Kid;
            }
            catch
            {
                return null;
            }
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
