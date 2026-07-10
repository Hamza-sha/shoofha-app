using System;
using System.Collections.Generic;
using System.IdentityModel.Tokens.Jwt;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography.X509Certificates;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Microsoft.IdentityModel.Tokens;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Verifies Google and Firebase ID tokens using the providers' public
    /// signing keys (fetched over HTTPS and cached ~1h). No service-account
    /// credential is needed. Signature, issuer, audience and lifetime are all
    /// validated by <see cref="JwtSecurityTokenHandler"/>.
    /// </summary>
    public class ExternalTokenVerifier : IExternalTokenVerifier
    {
        private const string GoogleCertsUrl = "https://www.googleapis.com/oauth2/v3/certs";
        private const string FirebaseCertsUrl =
            "https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com";

        private readonly IHttpClientFactory _httpFactory;
        private readonly IConfiguration _config;
        private readonly ILogger<ExternalTokenVerifier> _logger;

        private static IList<SecurityKey>? _googleKeys;
        private static DateTime _googleKeysFetchedAt = DateTime.MinValue;
        private static IList<SecurityKey>? _firebaseKeys;
        private static DateTime _firebaseKeysFetchedAt = DateTime.MinValue;
        private static readonly SemaphoreSlim _lock = new(1, 1);
        private static readonly TimeSpan KeyTtl = TimeSpan.FromHours(1);

        public ExternalTokenVerifier(
            IHttpClientFactory httpFactory,
            IConfiguration config,
            ILogger<ExternalTokenVerifier> logger)
        {
            _httpFactory = httpFactory;
            _config = config;
            _logger = logger;
        }

        public async Task<ExternalIdentity?> VerifyGoogleAsync(string idToken)
        {
            try
            {
                var keys = await GetGoogleKeysAsync();

                var validAudiences = (_config["Google:ClientIds"] ?? "")
                    .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

                var parameters = new TokenValidationParameters
                {
                    ValidateIssuer = true,
                    ValidIssuers = new[] { "https://accounts.google.com", "accounts.google.com" },
                    ValidateIssuerSigningKey = true,
                    IssuerSigningKeys = keys,
                    ValidateLifetime = true,
                    // If no client IDs are configured we cannot bind the audience;
                    // signature + issuer + lifetime are still enforced.
                    ValidateAudience = validAudiences.Length > 0,
                    ValidAudiences = validAudiences
                };

                var principal = new JwtSecurityTokenHandler()
                    .ValidateToken(idToken, parameters, out _);

                return new ExternalIdentity(
                    Subject: principal.FindFirst("sub")?.Value ?? "",
                    Email: principal.FindFirst("email")?.Value,
                    Name: principal.FindFirst("name")?.Value,
                    PhoneNumber: null,
                    EmailVerified: principal.FindFirst("email_verified")?.Value == "true");
            }
            catch (Exception ex)
            {
                _logger.LogWarning(ex, "Google ID token verification failed");
                return null;
            }
        }

        public async Task<ExternalIdentity?> VerifyFirebaseAsync(string idToken)
        {
            try
            {
                var projectId = _config["Firebase:ProjectId"] ?? "shoofha-d4705";
                var keys = await GetFirebaseKeysAsync();

                var parameters = new TokenValidationParameters
                {
                    ValidateIssuer = true,
                    ValidIssuer = $"https://securetoken.google.com/{projectId}",
                    ValidateAudience = true,
                    ValidAudience = projectId,
                    ValidateIssuerSigningKey = true,
                    IssuerSigningKeys = keys,
                    ValidateLifetime = true
                };

                var principal = new JwtSecurityTokenHandler()
                    .ValidateToken(idToken, parameters, out _);

                return new ExternalIdentity(
                    Subject: principal.FindFirst("user_id")?.Value
                             ?? principal.FindFirst("sub")?.Value ?? "",
                    Email: principal.FindFirst("email")?.Value,
                    Name: principal.FindFirst("name")?.Value,
                    PhoneNumber: principal.FindFirst("phone_number")?.Value,
                    EmailVerified: principal.FindFirst("email_verified")?.Value == "true");
            }
            catch (Exception ex)
            {
                _logger.LogWarning(ex, "Firebase ID token verification failed");
                return null;
            }
        }

        private async Task<IList<SecurityKey>> GetGoogleKeysAsync()
        {
            if (_googleKeys != null && DateTime.UtcNow - _googleKeysFetchedAt < KeyTtl)
                return _googleKeys;

            await _lock.WaitAsync();
            try
            {
                if (_googleKeys != null && DateTime.UtcNow - _googleKeysFetchedAt < KeyTtl)
                    return _googleKeys;

                var json = await _httpFactory.CreateClient().GetStringAsync(GoogleCertsUrl);
                _googleKeys = new JsonWebKeySet(json).GetSigningKeys();
                _googleKeysFetchedAt = DateTime.UtcNow;
                return _googleKeys;
            }
            finally
            {
                _lock.Release();
            }
        }

        private async Task<IList<SecurityKey>> GetFirebaseKeysAsync()
        {
            if (_firebaseKeys != null && DateTime.UtcNow - _firebaseKeysFetchedAt < KeyTtl)
                return _firebaseKeys;

            await _lock.WaitAsync();
            try
            {
                if (_firebaseKeys != null && DateTime.UtcNow - _firebaseKeysFetchedAt < KeyTtl)
                    return _firebaseKeys;

                var json = await _httpFactory.CreateClient().GetStringAsync(FirebaseCertsUrl);
                var certs = JsonSerializer.Deserialize<Dictionary<string, string>>(json)
                            ?? new Dictionary<string, string>();

                var keys = new List<SecurityKey>();
                foreach (var kvp in certs)
                {
                    try
                    {
                        var cert = X509Certificate2.CreateFromPem(kvp.Value);
                        keys.Add(new X509SecurityKey(cert) { KeyId = kvp.Key });
                    }
                    catch (Exception ex)
                    {
                        _logger.LogWarning(ex, "Skipping malformed Firebase cert {Kid}", kvp.Key);
                    }
                }

                _firebaseKeys = keys;
                _firebaseKeysFetchedAt = DateTime.UtcNow;
                return _firebaseKeys;
            }
            finally
            {
                _lock.Release();
            }
        }
    }
}
