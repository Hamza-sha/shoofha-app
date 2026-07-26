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

        private bool IsExempt(PathString path)
        {
            var value = path.Value;
            if (string.IsNullOrEmpty(value)) return true;

            foreach (var prefix in _options.ExemptPathPrefixes)
            {
                if (value.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
                    return true;
            }
            return false;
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
