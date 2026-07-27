using System;
using System.Collections.Generic;
using System.IdentityModel.Tokens.Jwt;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.IdentityModel.Tokens;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Middleware;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// App Check hardening — the review findings.
    ///
    /// Covers segment-safe exemption matching (`/auth` must not exempt `/authx`),
    /// forced JWKS refresh on an unknown `kid` with rate limiting, and explicit
    /// algorithm-confusion attacks (`alg: none`, HS256 signed with the RSA public
    /// key).
    ///
    /// ═══ APP CHECK IS NOT ACTIVE ═══
    /// These tests exercise implemented CODE. App Check ships Enabled=false and
    /// Enforce=false, so none of this rejects anything in a live deployment today —
    /// see the final tests in this file, which pin those defaults.
    /// </summary>
    public class AppCheckHardeningTests
    {
        private const string ProjectNumber = "123456789012";

        private static readonly RSA SigningRsa = RSA.Create(2048);
        private static readonly RsaSecurityKey SigningKey = new(SigningRsa) { KeyId = "kid-current" };

        private static readonly RSA RotatedRsa = RSA.Create(2048);
        private static readonly RsaSecurityKey RotatedKey = new(RotatedRsa) { KeyId = "kid-rotated" };

        private static AppCheckOptions Options(bool enabled = true, bool enforce = true) => new()
        {
            Enabled = enabled,
            Enforce = enforce,
            ProjectNumber = ProjectNumber,
            AllowMissingTokenInDevelopment = false
        };

        /// <summary>Key provider that starts with one key and can "rotate".</summary>
        private sealed class RotatingKeyProvider : IAppCheckKeyProvider
        {
            private List<SecurityKey> _keys;
            public int ForcedRefreshes;
            public string? LastRequestedKid;
            public List<SecurityKey>? RefreshYields;

            public RotatingKeyProvider(params SecurityKey[] keys) => _keys = keys.ToList();

            public Task<IEnumerable<SecurityKey>> GetSigningKeysAsync(CancellationToken ct) =>
                Task.FromResult<IEnumerable<SecurityKey>>(_keys);

            public Task<IEnumerable<SecurityKey>> RefreshForUnknownKeyAsync(string? kid, CancellationToken ct)
            {
                ForcedRefreshes++;
                LastRequestedKid = kid;
                if (RefreshYields != null) _keys = RefreshYields;
                return Task.FromResult<IEnumerable<SecurityKey>>(_keys);
            }
        }

        private static FirebaseAppCheckTokenVerifier Verifier(
            AppCheckOptions options, IAppCheckKeyProvider provider) =>
            new(provider, options, new FakeRedisCache(),
                NullLogger<FirebaseAppCheckTokenVerifier>.Instance);

        private static string Token(
            RsaSecurityKey? key = null,
            string algorithm = SecurityAlgorithms.RsaSha256)
        {
            var handler = new JwtSecurityTokenHandler();
            var now = DateTime.UtcNow;

            var descriptor = new SecurityTokenDescriptor
            {
                Issuer = $"https://firebaseappcheck.googleapis.com/{ProjectNumber}",
                Audience = $"projects/{ProjectNumber}",
                NotBefore = now.AddMinutes(-5),
                IssuedAt = now.AddMinutes(-5),
                Expires = now.AddMinutes(30),
                Subject = new System.Security.Claims.ClaimsIdentity(
                    new[] { new System.Security.Claims.Claim("sub", "1:123:android:abc") }),
                SigningCredentials = new SigningCredentials(key ?? SigningKey, algorithm)
            };

            return handler.WriteToken(handler.CreateToken(descriptor));
        }

        private static string Base64Url(byte[] bytes) =>
            Convert.ToBase64String(bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_');

        // ═══ Algorithm confusion ══════════════════════════════════════════

        [Fact]
        public async Task An_alg_none_token_is_rejected()
        {
            var now = DateTimeOffset.UtcNow;

            // Hand-built: no library will willingly mint an unsigned token.
            var header = Base64Url(Encoding.UTF8.GetBytes(
                """{"alg":"none","typ":"JWT","kid":"kid-current"}"""));

            var claims = Base64Url(Encoding.UTF8.GetBytes(
                $$"""
                {
                  "iss":"https://firebaseappcheck.googleapis.com/{{ProjectNumber}}",
                  "aud":["projects/{{ProjectNumber}}"],
                  "sub":"1:123:android:abc",
                  "iat":{{now.AddMinutes(-5).ToUnixTimeSeconds()}},
                  "exp":{{now.AddMinutes(30).ToUnixTimeSeconds()}}
                }
                """));

            // Empty signature — the defining feature of the attack.
            var token = $"{header}.{claims}.";

            var result = await Verifier(Options(), new RotatingKeyProvider(SigningKey))
                .VerifyAsync(token);

            Assert.False(result.Ok);
        }

        [Fact]
        public async Task An_alg_none_token_with_a_junk_signature_is_rejected()
        {
            var now = DateTimeOffset.UtcNow;
            var header = Base64Url(Encoding.UTF8.GetBytes("""{"alg":"none","typ":"JWT"}"""));
            var claims = Base64Url(Encoding.UTF8.GetBytes(
                $$"""{"iss":"https://firebaseappcheck.googleapis.com/{{ProjectNumber}}","aud":["projects/{{ProjectNumber}}"],"sub":"x","exp":{{now.AddMinutes(30).ToUnixTimeSeconds()}}}"""));

            var token = $"{header}.{claims}.{Base64Url(Encoding.UTF8.GetBytes("not-a-signature"))}";

            var result = await Verifier(Options(), new RotatingKeyProvider(SigningKey))
                .VerifyAsync(token);

            Assert.False(result.Ok);
        }

        [Fact]
        public async Task An_hs256_token_signed_with_the_rsa_public_key_is_rejected()
        {
            // The classic RSA→HMAC confusion: the attacker takes the PUBLIC key
            // (which is, by definition, public) and uses it as an HMAC secret. A
            // verifier that picks its algorithm from the token's own header would
            // accept this. ValidAlgorithms pins RS256, so it cannot.
            var publicKeyBytes = SigningRsa.ExportRSAPublicKey();
            var hmacKey = new SymmetricSecurityKey(publicKeyBytes) { KeyId = "kid-current" };

            var handler = new JwtSecurityTokenHandler();
            var now = DateTime.UtcNow;

            var descriptor = new SecurityTokenDescriptor
            {
                Issuer = $"https://firebaseappcheck.googleapis.com/{ProjectNumber}",
                Audience = $"projects/{ProjectNumber}",
                Expires = now.AddMinutes(30),
                NotBefore = now.AddMinutes(-5),
                Subject = new System.Security.Claims.ClaimsIdentity(
                    new[] { new System.Security.Claims.Claim("sub", "1:123:android:abc") }),
                SigningCredentials = new SigningCredentials(hmacKey, SecurityAlgorithms.HmacSha256)
            };

            var token = handler.WriteToken(handler.CreateToken(descriptor));

            var result = await Verifier(Options(), new RotatingKeyProvider(SigningKey))
                .VerifyAsync(token);

            Assert.False(result.Ok);
        }

        [Fact]
        public async Task An_rs512_token_is_rejected_even_though_it_is_a_strong_algorithm()
        {
            // Algorithm pinning is exact, not "anything RSA and strong enough":
            // App Check tokens are RS256, so anything else is not a Google token.
            var token = Token(algorithm: SecurityAlgorithms.RsaSha512);

            var result = await Verifier(Options(), new RotatingKeyProvider(SigningKey))
                .VerifyAsync(token);

            Assert.False(result.Ok);
        }

        // ═══ Key rotation ═════════════════════════════════════════════════

        [Fact]
        public async Task An_unknown_kid_triggers_a_forced_refresh()
        {
            // The cached set holds only the OLD key; the token is signed with the
            // rotated one. Without a forced refresh every genuine token would fail
            // until the cache TTL expired — up to an hour.
            var provider = new RotatingKeyProvider(SigningKey)
            {
                RefreshYields = new List<SecurityKey> { SigningKey, RotatedKey }
            };

            var result = await Verifier(Options(), provider).VerifyAsync(Token(key: RotatedKey));

            Assert.Equal(1, provider.ForcedRefreshes);
            Assert.Equal("kid-rotated", provider.LastRequestedKid);
            Assert.True(result.Ok);
        }

        [Fact]
        public async Task A_known_kid_does_not_trigger_a_refresh()
        {
            var provider = new RotatingKeyProvider(SigningKey);

            var result = await Verifier(Options(), provider).VerifyAsync(Token());

            Assert.Equal(0, provider.ForcedRefreshes);
            Assert.True(result.Ok);
        }

        [Fact]
        public async Task A_refresh_that_still_lacks_the_key_fails_closed()
        {
            // Refetching does not mean accepting. If the key genuinely is not
            // Google's, the token is still rejected.
            var provider = new RotatingKeyProvider(SigningKey);

            var result = await Verifier(Options(), provider).VerifyAsync(Token(key: RotatedKey));

            Assert.Equal(1, provider.ForcedRefreshes);
            Assert.False(result.Ok);
        }

        // ═══ Forced-refresh rate limiting ═════════════════════════════════

        [Fact]
        public async Task Forced_refreshes_are_rate_limited_against_junk_kids()
        {
            // An unknown kid is attacker-controllable — anyone can mint a JWT with
            // `kid: "whatever"`. Without a rate limit, a stream of junk tokens turns
            // this service into a request amplifier against Google's JWKS endpoint.
            var http = new CountingJwksHandler();
            var options = Options();
            options.ForcedRefreshIntervalSeconds = 3600;   // one per hour

            var provider = new FirebaseAppCheckKeyProvider(
                new SingleHandlerFactory(http), options,
                NullLogger<FirebaseAppCheckKeyProvider>.Instance);

            for (var i = 0; i < 25; i++)
                await provider.RefreshForUnknownKeyAsync($"junk-kid-{i}", CancellationToken.None);

            // One fetch, not 25.
            Assert.Equal(1, http.Requests);
        }

        [Fact]
        public async Task The_rate_limit_cannot_be_configured_to_zero()
        {
            // A configured 0 would disable the limit entirely — the one value that
            // must not be reachable.
            var options = new AppCheckOptions { ForcedRefreshIntervalSeconds = 0 };
            Assert.True(options.ForcedRefreshInterval >= TimeSpan.FromSeconds(1));

            var negative = new AppCheckOptions { ForcedRefreshIntervalSeconds = -500 };
            Assert.True(negative.ForcedRefreshInterval >= TimeSpan.FromSeconds(1));
        }

        [Fact]
        public async Task A_failed_jwks_fetch_with_no_cache_yields_no_keys_rather_than_throwing()
        {
            var http = new CountingJwksHandler { Throws = new System.Net.Http.HttpRequestException("dns") };

            var provider = new FirebaseAppCheckKeyProvider(
                new SingleHandlerFactory(http), Options(),
                NullLogger<FirebaseAppCheckKeyProvider>.Instance);

            var keys = await provider.GetSigningKeysAsync(CancellationToken.None);

            // Fail closed: no keys means no token can verify.
            Assert.Empty(keys);
        }

        // ═══ Segment-safe exemptions ══════════════════════════════════════

        private static async Task<int> Run(AppCheckOptions options, string path, string? token = null)
        {
            var context = new DefaultHttpContext();
            context.Request.Path = path;
            context.Request.Method = "POST";
            if (token != null) context.Request.Headers[AppCheckMiddleware.HeaderName] = token;

            var reached = false;
            var middleware = new AppCheckMiddleware(
                _ => { reached = true; return Task.CompletedTask; },
                options,
                new StubEnv("Production"),
                NullLogger<AppCheckMiddleware>.Instance);

            await middleware.InvokeAsync(context, Verifier(options, new RotatingKeyProvider(SigningKey)));

            return reached ? 200 : context.Response.StatusCode;
        }

        [Theory]
        [InlineData("/api/v1/auth")]
        [InlineData("/api/v1/auth/login")]
        [InlineData("/api/v1/auth/verify-otp")]
        [InlineData("/health")]
        [InlineData("/metrics")]
        public async Task Genuinely_exempt_paths_pass_without_a_token(string path)
        {
            Assert.Equal(200, await Run(Options(), path));
        }

        [Theory]
        [InlineData("/api/v1/authx")]
        [InlineData("/api/v1/authorize")]
        [InlineData("/api/v1/auth-bypass")]
        [InlineData("/healthz")]
        [InlineData("/metricsx")]
        public async Task A_lookalike_path_is_NOT_exempt(string path)
        {
            // The finding: raw StartsWith made `/api/v1/auth` exempt
            // `/api/v1/authx` too, so every exempt prefix silently claimed a whole
            // namespace of sibling routes.
            Assert.Equal(401, await Run(Options(), path));
        }

        [Fact]
        public async Task An_exempt_prefix_configured_with_a_trailing_slash_still_matches()
        {
            var options = Options();
            options.ExemptPathPrefixes = new List<string> { "/api/v1/auth/" };

            Assert.Equal(200, await Run(options, "/api/v1/auth/login"));
            Assert.Equal(401, await Run(options, "/api/v1/authx"));
        }

        [Fact]
        public async Task An_exempt_prefix_configured_without_a_leading_slash_still_matches()
        {
            var options = Options();
            options.ExemptPathPrefixes = new List<string> { "api/v1/auth" };

            Assert.Equal(200, await Run(options, "/api/v1/auth/login"));
        }

        [Fact]
        public async Task Exemption_matching_is_case_insensitive()
        {
            Assert.Equal(200, await Run(Options(), "/API/V1/AUTH/login"));
        }

        // ═══ App Check is implemented, disabled, and not enforced ═════════

        [Fact]
        public void By_default_app_check_is_disabled_entirely()
        {
            // IMPLEMENTED but OFF. The middleware is a no-op until the owner
            // enables it.
            var defaults = new AppCheckOptions();
            Assert.False(defaults.Enabled);
        }

        [Fact]
        public void Even_when_enabled_enforcement_is_off_by_default()
        {
            // Monitor mode is the correct first rollout stage: no released build
            // sends a token, so enforcing first would lock out every install.
            var defaults = new AppCheckOptions();
            Assert.False(defaults.Enforce);
        }

        [Fact]
        public async Task With_the_shipped_defaults_nothing_is_rejected()
        {
            // The live behaviour today, asserted rather than assumed.
            var shipped = new AppCheckOptions();
            Assert.Equal(200, await Run(shipped, "/api/v1/orders"));
            Assert.Equal(200, await Run(shipped, "/api/v1/upload/video"));
        }

        [Fact]
        public async Task In_monitor_mode_an_invalid_token_still_passes()
        {
            var options = Options(enabled: true, enforce: false);
            Assert.Equal(200, await Run(options, "/api/v1/orders", token: "not-a-jwt"));
        }

        private sealed class StubEnv : IHostEnvironment
        {
            public StubEnv(string name) => EnvironmentName = name;
            public string EnvironmentName { get; set; }
            public string ApplicationName { get; set; } = "Shoofha.Tests";
            public string ContentRootPath { get; set; } = "";
            public Microsoft.Extensions.FileProviders.IFileProvider ContentRootFileProvider { get; set; } = null!;
        }

        private sealed class CountingJwksHandler : System.Net.Http.HttpMessageHandler
        {
            public int Requests;
            public Exception? Throws;

            protected override Task<System.Net.Http.HttpResponseMessage> SendAsync(
                System.Net.Http.HttpRequestMessage request, CancellationToken ct)
            {
                Requests++;
                if (Throws != null) throw Throws;

                return Task.FromResult(new System.Net.Http.HttpResponseMessage(System.Net.HttpStatusCode.OK)
                {
                    Content = new System.Net.Http.StringContent("""{"keys":[]}""")
                });
            }
        }

        private sealed class SingleHandlerFactory : System.Net.Http.IHttpClientFactory
        {
            private readonly System.Net.Http.HttpMessageHandler _handler;
            public SingleHandlerFactory(System.Net.Http.HttpMessageHandler handler) => _handler = handler;
            public System.Net.Http.HttpClient CreateClient(string name) =>
                new(_handler, disposeHandler: false) { BaseAddress = new Uri("https://example.invalid") };
        }
    }
}
