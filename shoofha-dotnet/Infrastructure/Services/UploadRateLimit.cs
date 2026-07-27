using System;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Http;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Dedicated limits for the upload endpoints.
    ///
    /// WHY UPLOADS NEED THEIR OWN LIMITS: the global policy allows 100 requests per
    /// minute per caller. For a JSON endpoint that is fine. For an endpoint that
    /// accepts a 50 MB video it is not — 100 permitted requests a minute is up to
    /// 5 GB/min of ingest and storage per account, which is a cost and capacity
    /// problem long before it is a correctness problem. The global limiter also
    /// counts only REQUESTS, so it cannot express "how many of these may be in
    /// flight at once", which is the dimension that actually governs memory,
    /// sockets and temp-file handles.
    ///
    /// Two independent controls are therefore applied, because they bound two
    /// different resources:
    ///
    /// * <b>Rate</b> (<see cref="PolicyName"/>, a named policy on the endpoints) —
    ///   how many uploads an account may START per window. Bounds total ingest.
    /// * <b>Concurrency</b> (chained into the global limiter for upload paths) —
    ///   how many uploads an account may have IN FLIGHT. Bounds simultaneous
    ///   resource use, which is what a slow-upload attack targets.
    ///
    /// Both partition on the authenticated identity where there is one, falling
    /// back to the remote address. Partitioning matters: a single limiter shared
    /// across all callers would let one account's abuse deny service to everyone.
    /// </summary>
    public static class UploadRateLimit
    {
        public const string PolicyName = "upload";

        /// <summary>Uploads permitted per account per window.</summary>
        public const int PermitLimit = 20;

        public static readonly TimeSpan Window = TimeSpan.FromMinutes(1);

        /// <summary>Simultaneous in-flight uploads permitted per account.</summary>
        public const int ConcurrentLimit = 3;

        /// <summary>Path prefix the concurrency limiter applies to.</summary>
        public const string PathPrefix = "/api/v1/upload";

        /// <summary>
        /// Identity to partition on.
        ///
        /// Prefers the authenticated principal so that a shared NAT or carrier
        /// address cannot make one abusive account throttle every other user behind
        /// the same IP. Falls back to the remote address for unauthenticated
        /// traffic (which the endpoints reject anyway, but the limiter runs first).
        /// </summary>
        public static string PartitionKeyFor(HttpContext context) =>
            context.User.Identity?.IsAuthenticated == true
                ? context.User.Identity.Name ?? "authenticated"
                : context.Connection.RemoteIpAddress?.ToString() ?? "anonymous";

        public static bool IsUploadPath(HttpContext context) =>
            context.Request.Path.StartsWithSegments(
                PathPrefix, StringComparison.OrdinalIgnoreCase);

        /// <summary>The named rate policy applied via
        /// <c>[EnableRateLimiting(UploadRateLimit.PolicyName)]</c>.</summary>
        public static RateLimitPartition<string> RatePartition(HttpContext context) =>
            RateLimitPartition.GetFixedWindowLimiter(
                partitionKey: PartitionKeyFor(context),
                factory: _ => new FixedWindowRateLimiterOptions
                {
                    AutoReplenishment = true,
                    PermitLimit = PermitLimit,
                    QueueLimit = 0,
                    Window = Window
                });

        /// <summary>
        /// The concurrency partition, chained into the global limiter.
        ///
        /// Non-upload paths get <see cref="RateLimitPartition.GetNoLimiter{T}"/> so
        /// the chain is a genuine no-op for the rest of the API — chaining must not
        /// silently tighten unrelated endpoints.
        ///
        /// <c>QueueLimit = 0</c> means an over-concurrency upload is REJECTED rather
        /// than parked. Queueing would hold the request (and its body) open, which
        /// is the very resource being protected.
        /// </summary>
        public static RateLimitPartition<string> ConcurrencyPartition(HttpContext context)
        {
            if (!IsUploadPath(context))
                return RateLimitPartition.GetNoLimiter<string>("not-upload");

            return RateLimitPartition.GetConcurrencyLimiter(
                partitionKey: $"upload-concurrency:{PartitionKeyFor(context)}",
                factory: _ => new ConcurrencyLimiterOptions
                {
                    PermitLimit = ConcurrentLimit,
                    QueueLimit = 0,
                    QueueProcessingOrder = QueueProcessingOrder.OldestFirst
                });
        }
    }
}
