using System;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Services;

namespace Shoofha.WebApi.Middleware
{
    /// <summary>
    /// Verifies the Firebase App Check token on protected API routes.
    ///
    /// WHY THIS EXISTS: App Check was initialized in the Flutter app
    /// (`AppCheckService.initialize()` in main.dart) but provided zero backend
    /// protection — `AppCheckService.getToken()` had no callers, no token was ever
    /// attached to a request, and no server verified one. Initializing an
    /// attestation SDK without server-side verification protects nothing; it only
    /// looks like it does.
    ///
    /// ROLLOUT SAFETY: this middleware defaults to disabled, and even when enabled
    /// defaults to Enforce=false ("monitor mode"), where failures are counted and
    /// logged but no request is rejected. That ordering is required, not merely
    /// cautious: no released build sends a token today, so enabling enforcement
    /// first would lock out every existing install. See
    /// docs/remediation/APP_CHECK_ENFORCEMENT_PLAN.md.
    ///
    /// App Check NEVER substitutes for authentication or authorization. It runs
    /// alongside them and its result is not used to grant anything.
    /// </summary>
    public sealed class AppCheckMiddleware
    {
        public const string HeaderName = "X-Firebase-AppCheck";

        private readonly RequestDelegate _next;
        private readonly AppCheckOptions _options;
        private readonly IHostEnvironment _env;
        private readonly ILogger<AppCheckMiddleware> _logger;

        public AppCheckMiddleware(
            RequestDelegate next,
            AppCheckOptions options,
            IHostEnvironment env,
            ILogger<AppCheckMiddleware> logger)
        {
            _next = next;
            _options = options;
            _env = env;
            _logger = logger;
        }

        public async Task InvokeAsync(HttpContext context, IAppCheckTokenVerifier verifier)
        {
            if (!_options.Enabled || IsExempt(context.Request.Path))
            {
                await _next(context);
                return;
            }

            var token = context.Request.Headers[HeaderName].FirstOrDefault();
            var result = await verifier.VerifyAsync(token, context.RequestAborted);

            if (result.Ok)
            {
                await _next(context);
                return;
            }

            // A development build may proceed without a token so local work and
            // integration tests remain possible. Production NEVER honours this,
            // regardless of configuration — that check is on the environment, not
            // on a flag, so a stray `true` in a production config file cannot
            // become a global bypass.
            var devBypassApplies =
                !_env.IsProduction() &&
                _options.AllowMissingTokenInDevelopment &&
                result.Failure is AppCheckFailure.Missing or AppCheckFailure.NotConfigured;

            if (devBypassApplies)
            {
                _logger.LogDebug(
                    "App Check {Failure} allowed in {Environment}.",
                    result.Failure, _env.EnvironmentName);
                await _next(context);
                return;
            }

            if (!_options.Enforce)
            {
                // Monitor mode: record and continue. This is what makes a staged
                // rollout measurable before it can break anyone.
                _logger.LogWarning(
                    "App Check {Failure} on {Method} {Path} (monitor mode — request allowed).",
                    result.Failure, context.Request.Method, context.Request.Path);
                await _next(context);
                return;
            }

            _logger.LogWarning(
                "App Check {Failure} on {Method} {Path} — rejected.",
                result.Failure, context.Request.Method, context.Request.Path);

            await WriteRejectionAsync(context);
        }

        /// <summary>
        /// Segment-safe exemption matching.
        ///
        /// WHAT WAS WRONG: this used a raw `string.StartsWith`, so the `/api/v1/auth`
        /// exemption also exempted `/api/v1/authx`, `/api/v1/authorize`, and any
        /// future route that merely began with those characters. Every exempt prefix
        /// therefore silently claimed a whole namespace of sibling routes. An
        /// attacker does not even need to find such a route today — the next person
        /// to add `/api/v1/uploads` under a `/api/v1/upload` exemption creates the
        /// hole by accident.
        ///
        /// <see cref="PathString.StartsWithSegments"/> matches on path SEGMENT
        /// boundaries: `/api/v1/auth` matches `/api/v1/auth` and `/api/v1/auth/login`
        /// but never `/api/v1/authx`.
        ///
        /// An empty path is treated as exempt, unchanged: there is no route to
        /// protect and the request will 404 regardless.
        /// </summary>
        private bool IsExempt(PathString path)
        {
            if (!path.HasValue || string.IsNullOrEmpty(path.Value)) return true;

            foreach (var prefix in _options.ExemptPathPrefixes)
            {
                if (string.IsNullOrWhiteSpace(prefix)) continue;

                if (path.StartsWithSegments(
                        new PathString(Normalize(prefix)), StringComparison.OrdinalIgnoreCase))
                    return true;
            }
            return false;
        }

        /// <summary>PathString requires a leading slash and rejects a trailing one
        /// as a segment boundary; normalising here means a configured value like
        /// "api/v1/auth/" cannot silently stop matching.</summary>
        private static string Normalize(string prefix)
        {
            var value = prefix.Trim();
            if (!value.StartsWith('/')) value = "/" + value;
            if (value.Length > 1 && value.EndsWith('/')) value = value.TrimEnd('/');
            return value;
        }

        private static async Task WriteRejectionAsync(HttpContext context)
        {
            context.Response.StatusCode = StatusCodes.Status401Unauthorized;
            context.Response.ContentType = "application/json; charset=utf-8";

            // Standard project error envelope. The message is deliberately generic:
            // it must not tell a caller WHICH check failed, since that turns the
            // endpoint into an oracle for forging tokens. The specific failure goes
            // to the server log only.
            var payload = JsonSerializer.Serialize(new
            {
                code = "APP_CHECK_REQUIRED",
                message = "تعذّر التحقق من التطبيق. يرجى تحديث التطبيق والمحاولة مرة أخرى.",
                detail = "تعذّر التحقق من التطبيق. يرجى تحديث التطبيق والمحاولة مرة أخرى.",
                errors = new { }
            });

            await context.Response.WriteAsync(payload);
        }
    }
}
