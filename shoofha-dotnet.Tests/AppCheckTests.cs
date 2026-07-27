using System;
using System.Collections.Generic;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Cryptography;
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
    /// App Check verification tests.
    ///
    /// These use a LOCALLY GENERATED RSA key rather than Google's real JWKS, so the
    /// suite is hermetic — no network, no Firebase project, no owner credentials.
    /// That is the whole reason IAppCheckKeyProvider is an interface: the
    /// verification logic (issuer, audience, lifetime, algorithm pinning, replay)
    /// is exactly the production code path, only the key source is substituted.
    /// </summary>
    public class AppCheckTests
    {
        private const string ProjectNumber = "123456789012";

        private static readonly RSA SigningRsa = RSA.Create(2048);
        private static readonly RsaSecurityKey SigningKey = new(SigningRsa) { KeyId = "test-key-1" };

        /// <summary>A DIFFERENT key, used to forge a token with a valid shape but an
        /// untrusted signature.</summary>
        private static readonly RSA AttackerRsa = RSA.Create(2048);
        private static readonly RsaSecurityKey AttackerKey = new(AttackerRsa) { KeyId = "test-key-1" };

        private sealed class LocalKeyProvider : IAppCheckKeyProvider
        {
            private readonly SecurityKey[] _keys;

            /// <summary>How many times an unknown kid forced a refresh — the
            /// rate-limited path.</summary>
            public int ForcedRefreshes;

            public LocalKeyProvider(params SecurityKey[] keys) => _keys = keys;

            public Task<IEnumerable<SecurityKey>> GetSigningKeysAsync(CancellationToken ct) =>
                Task.FromResult<IEnumerable<SecurityKey>>(_keys);

            public Task<IEnumerable<SecurityKey>> RefreshForUnknownKeyAsync(string? keyId, CancellationToken ct)
            {
                ForcedRefreshes++;
                return Task.FromResult<IEnumerable<SecurityKey>>(_keys);
            }
        }

        private sealed class NoKeyProvider : IAppCheckKeyProvider
        {
            public Task<IEnumerable<SecurityKey>> GetSigningKeysAsync(CancellationToken ct) =>
                Task.FromResult<IEnumerable<SecurityKey>>(Array.Empty<SecurityKey>());

            public Task<IEnumerable<SecurityKey>> RefreshForUnknownKeyAsync(string? keyId, CancellationToken ct) =>
                Task.FromResult<IEnumerable<SecurityKey>>(Array.Empty<SecurityKey>());
        }

        private static AppCheckOptions Options(
            bool enabled = true,
            bool enforce = true,
            string projectNumber = ProjectNumber,
            bool rejectReplays = false) =>
            new()
            {
                Enabled = enabled,
                Enforce = enforce,
                ProjectNumber = projectNumber,
                RejectReplayedTokens = rejectReplays,
                ClockSkewSeconds = 0
            };

        private static FirebaseAppCheckTokenVerifier Verifier(
            AppCheckOptions options,
            IAppCheckKeyProvider? provider = null,
            IRedisCacheService? cache = null) =>
            new(provider ?? new LocalKeyProvider(SigningKey),
                options,
                cache ?? new FakeRedisCache(),
                NullLogger<FirebaseAppCheckTokenVerifier>.Instance);

        /// <summary>Mints a token that looks exactly like a Firebase App Check
        /// token: RS256, aud `projects/{number}`, iss the App Check endpoint.</summary>
        private static string Token(
            string? audience = null,
            string? issuer = null,
            DateTime? expires = null,
            RsaSecurityKey? key = null,
            string subject = "1:123456789012:android:abcdef",
            string algorithm = SecurityAlgorithms.RsaSha256)
        {
            var handler = new JwtSecurityTokenHandler();
            var now = DateTime.UtcNow;

            var descriptor = new SecurityTokenDescriptor
            {
                Issuer = issuer ?? $"https://firebaseappcheck.googleapis.com/{ProjectNumber}",
                Audience = audience ?? $"projects/{ProjectNumber}",
                NotBefore = now.AddMinutes(-5),
                IssuedAt = now.AddMinutes(-5),
                Expires = expires ?? now.AddMinutes(30),
                Subject = new System.Security.Claims.ClaimsIdentity(
                    new[] { new System.Security.Claims.Claim("sub", subject) }),
                SigningCredentials = new SigningCredentials(key ?? SigningKey, algorithm)
            };

            return handler.CreateToken(descriptor) is JwtSecurityToken jwt
                ? handler.WriteToken(jwt)
                : throw new InvalidOperationException();
        }

        // ═════════════════════════════════════════════════════════════════
        //  Verifier
        // ═════════════════════════════════════════════════════════════════

        [Fact]
        public async Task Valid_token_is_accepted_and_returns_the_app_id()
        {
            var result = await Verifier(Options()).VerifyAsync(Token());

            Assert.True(result.Ok);
            Assert.Equal(AppCheckFailure.None, result.Failure);
            Assert.Equal("1:123456789012:android:abcdef", result.AppId);
        }

        [Fact]
        public async Task Missing_token_is_reported_as_missing()
        {
            var verifier = Verifier(Options());

            Assert.Equal(AppCheckFailure.Missing, (await verifier.VerifyAsync(null)).Failure);
            Assert.Equal(AppCheckFailure.Missing, (await verifier.VerifyAsync("")).Failure);
            Assert.Equal(AppCheckFailure.Missing, (await verifier.VerifyAsync("   ")).Failure);
        }

        [Fact]
        public async Task Malformed_token_is_rejected()
        {
            var verifier = Verifier(Options());

            Assert.Equal(AppCheckFailure.Malformed, (await verifier.VerifyAsync("not-a-jwt")).Failure);
            Assert.Equal(AppCheckFailure.Malformed, (await verifier.VerifyAsync("a.b")).Failure);
            Assert.False((await verifier.VerifyAsync("....")).Ok);
        }

        [Fact]
        public async Task Expired_token_is_rejected()
        {
            var expired = Token(expires: DateTime.UtcNow.AddMinutes(-1));

            var result = await Verifier(Options()).VerifyAsync(expired);

            Assert.False(result.Ok);
            Assert.Equal(AppCheckFailure.Expired, result.Failure);
        }

        [Fact]
        public async Task Token_for_a_different_project_is_rejected()
        {
            // Right shape, right signature, WRONG audience — i.e. a token minted
            // for someone else's Firebase project.
            var foreign = Token(audience: "projects/999999999999");

            var result = await Verifier(Options()).VerifyAsync(foreign);

            Assert.False(result.Ok);
            Assert.Equal(AppCheckFailure.WrongAudience, result.Failure);
        }

        [Fact]
        public async Task Token_from_a_wrong_issuer_is_rejected()
        {
            var badIssuer = Token(issuer: "https://evil.example.com/123456789012");

            var result = await Verifier(Options()).VerifyAsync(badIssuer);

            Assert.False(result.Ok);
            Assert.Equal(AppCheckFailure.WrongIssuer, result.Failure);
        }

        [Fact]
        public async Task Token_signed_by_an_untrusted_key_is_rejected()
        {
            // Correct issuer, correct audience, unexpired — but signed by a key
            // that is not in the trusted set. Same kid, to prove the check is on
            // the signature and not on the key id.
            var forged = Token(key: AttackerKey);

            var result = await Verifier(Options()).VerifyAsync(forged);

            Assert.False(result.Ok);
            Assert.Equal(AppCheckFailure.InvalidSignature, result.Failure);
        }

        [Fact]
        public async Task Verification_fails_when_no_signing_keys_are_available()
        {
            // JWKS unreachable and nothing cached. Must fail, never pass through.
            var result = await Verifier(Options(), new NoKeyProvider()).VerifyAsync(Token());

            Assert.False(result.Ok);
            Assert.Equal(AppCheckFailure.InvalidSignature, result.Failure);
        }

        [Fact]
        public async Task Missing_project_number_reports_not_configured()
        {
            var result = await Verifier(Options(projectNumber: "")).VerifyAsync(Token());

            Assert.False(result.Ok);
            Assert.Equal(AppCheckFailure.NotConfigured, result.Failure);
        }

        [Fact]
        public async Task Replay_is_rejected_only_when_enabled()
        {
            var token = Token();

            // Disabled (the default): the same token may be presented twice.
            var permissive = Verifier(Options(rejectReplays: false));
            Assert.True((await permissive.VerifyAsync(token)).Ok);
            Assert.True((await permissive.VerifyAsync(token)).Ok);

            // Enabled: the second presentation is refused.
            var strict = Verifier(Options(rejectReplays: true), cache: new FakeRedisCache());
            Assert.True((await strict.VerifyAsync(token)).Ok);
            var second = await strict.VerifyAsync(token);
            Assert.False(second.Ok);
            Assert.Equal(AppCheckFailure.Replayed, second.Failure);
        }

        [Fact]
        public async Task Replay_cache_never_stores_the_raw_token()
        {
            var cache = new FakeRedisCache();
            var token = Token();

            await Verifier(Options(rejectReplays: true), cache: cache).VerifyAsync(token);

            foreach (var key in cache.Store.Keys)
            {
                Assert.DoesNotContain(token, key);
            }
            foreach (var value in cache.Store.Values)
            {
                Assert.NotEqual(token, value as string);
            }
        }

        // ═════════════════════════════════════════════════════════════════
        //  Middleware
        // ═════════════════════════════════════════════════════════════════

        private sealed class StubEnv : IHostEnvironment
        {
            public string EnvironmentName { get; set; } = Environments.Production;
            public string ApplicationName { get; set; } = "Shoofha.Tests";
            public string ContentRootPath { get; set; } = ".";
            public Microsoft.Extensions.FileProviders.IFileProvider ContentRootFileProvider { get; set; } =
                new Microsoft.Extensions.FileProviders.NullFileProvider();
        }

        private static async Task<(int Status, bool Reached)> RunMiddlewareAsync(
            AppCheckOptions options,
            string environment,
            string path = "/api/v1/orders",
            string? token = null,
            IAppCheckKeyProvider? provider = null)
        {
            var reached = false;
            var env = new StubEnv { EnvironmentName = environment };

            var middleware = new AppCheckMiddleware(
                _ => { reached = true; return Task.CompletedTask; },
                options,
                env,
                NullLogger<AppCheckMiddleware>.Instance);

            var context = new DefaultHttpContext();
            context.Request.Path = path;
            context.Request.Method = "POST";
            context.Response.Body = new System.IO.MemoryStream();
            if (token != null)
                context.Request.Headers[AppCheckMiddleware.HeaderName] = token;

            await middleware.InvokeAsync(
                context,
                Verifier(options, provider ?? new LocalKeyProvider(SigningKey)));

            return (context.Response.StatusCode, reached);
        }

        [Fact]
        public async Task Middleware_is_a_no_op_when_disabled()
        {
            var (status, reached) = await RunMiddlewareAsync(
                Options(enabled: false), Environments.Production);

            Assert.True(reached);
            Assert.Equal(200, status);
        }

        [Fact]
        public async Task Middleware_allows_a_valid_token_in_production()
        {
            var (status, reached) = await RunMiddlewareAsync(
                Options(), Environments.Production, token: Token());

            Assert.True(reached);
            Assert.Equal(200, status);
        }

        [Fact]
        public async Task Middleware_rejects_a_missing_token_in_production_when_enforcing()
        {
            var (status, reached) = await RunMiddlewareAsync(
                Options(enforce: true), Environments.Production, token: null);

            Assert.False(reached);
            Assert.Equal(401, status);
        }

        [Fact]
        public async Task Monitor_mode_logs_but_allows_the_request()
        {
            // The first stage of the rollout: verification runs, failures are
            // observable, nothing is rejected.
            var (status, reached) = await RunMiddlewareAsync(
                Options(enforce: false), Environments.Production, token: null);

            Assert.True(reached);
            Assert.Equal(200, status);
        }

        [Fact]
        public async Task Development_may_proceed_without_a_token()
        {
            var (status, reached) = await RunMiddlewareAsync(
                Options(enforce: true), Environments.Development, token: null);

            Assert.True(reached);
            Assert.Equal(200, status);
        }

        [Fact]
        public async Task Production_never_honours_the_development_bypass()
        {
            // The bypass flag is set, but the environment is Production. The
            // environment check must win — otherwise a stray `true` in a production
            // config becomes a global bypass.
            var options = Options(enforce: true);
            options.AllowMissingTokenInDevelopment = true;

            var (status, reached) = await RunMiddlewareAsync(
                options, Environments.Production, token: null);

            Assert.False(reached);
            Assert.Equal(401, status);
        }

        [Fact]
        public async Task Development_bypass_does_not_excuse_an_invalid_token()
        {
            // Only Missing/NotConfigured are excused in development. A token that
            // is present but forged must still be refused, so local testing cannot
            // hide a real signature bug.
            var (status, reached) = await RunMiddlewareAsync(
                Options(enforce: true), Environments.Development, token: Token(key: AttackerKey));

            Assert.False(reached);
            Assert.Equal(401, status);
        }

        [Theory]
        [InlineData("/health")]
        [InlineData("/metrics")]
        [InlineData("/hangfire/jobs")]
        [InlineData("/swagger/index.html")]
        [InlineData("/api/v1/auth/login")]
        [InlineData("/api/v1/payments/webhook")]
        public async Task Exempt_paths_bypass_enforcement(string path)
        {
            var (status, reached) = await RunMiddlewareAsync(
                Options(enforce: true), Environments.Production, path: path, token: null);

            Assert.True(reached, $"{path} should be exempt");
            Assert.Equal(200, status);
        }

        [Fact]
        public async Task Rejection_does_not_disclose_which_check_failed()
        {
            // The response must not become an oracle that helps someone forge a
            // token by telling them exactly what was wrong.
            var env = new StubEnv { EnvironmentName = Environments.Production };
            var options = Options(enforce: true);

            var middleware = new AppCheckMiddleware(
                _ => Task.CompletedTask, options, env, NullLogger<AppCheckMiddleware>.Instance);

            var context = new DefaultHttpContext();
            context.Request.Path = "/api/v1/orders";
            var body = new System.IO.MemoryStream();
            context.Response.Body = body;
            context.Request.Headers[AppCheckMiddleware.HeaderName] = Token(audience: "projects/999");

            await middleware.InvokeAsync(context, Verifier(options));

            body.Position = 0;
            var text = new System.IO.StreamReader(body).ReadToEnd();

            Assert.Contains("APP_CHECK_REQUIRED", text);
            Assert.DoesNotContain("Audience", text, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("signature", text, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("projects/", text);
        }

        [Fact]
        public void Default_options_are_inert()
        {
            // Adding this code must not change runtime behaviour until the owner
            // opts in. If either default flips to true, this test fails.
            var defaults = new AppCheckOptions();

            Assert.False(defaults.Enabled);
            Assert.False(defaults.Enforce);
            Assert.False(defaults.RejectReplayedTokens);
            Assert.False(defaults.IsConfigured);
        }

        [Fact]
        public void Expected_audience_and_issuer_match_the_firebase_format()
        {
            var options = Options();

            Assert.Equal($"projects/{ProjectNumber}", options.ExpectedAudience);
            Assert.Equal(
                $"https://firebaseappcheck.googleapis.com/{ProjectNumber}",
                options.ExpectedIssuer);
        }
    }
}
