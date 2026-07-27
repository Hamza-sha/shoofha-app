using System;
using System.Security.Claims;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Http;
using Microsoft.IdentityModel.JsonWebTokens;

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

        /// <summary>Deletes permitted per caller per window. Lower than the upload
        /// budget: a delete is cheap for the caller and costs a storage round trip
        /// for us, which is the asymmetry an abusive loop exploits.</summary>
        public const int DeletePermitLimit = 30;

        /// <summary>The named rate policy for <c>DELETE /api/v1/upload</c>.</summary>
        public const string DeletePolicyName = "upload-delete";

        /// <summary>Path prefix the concurrency limiter applies to.</summary>
        public const string PathPrefix = "/api/v1/upload";

        /// <summary>
        /// Identity to partition on.
        ///
        /// WHAT WAS WRONG. This used <c>User.Identity.Name</c>, which for this API
        /// is the <c>ClaimTypes.Name</c> claim — and <c>JwtTokenGenerator</c> sets
        /// that from <c>User.Name</c>, the user's DISPLAY NAME. Display names are
        /// not unique and are chosen by the user. Two accounts both called "أحمد"
        /// therefore shared a single rate-limit bucket, so one of them could
        /// exhaust the other's upload budget, and anyone could deliberately collide
        /// with a target by renaming themselves to match. The value was also null
        /// for tokens without that claim, in which case every such caller shared
        /// the literal partition "authenticated" — one global bucket.
        ///
        /// <c>ClaimTypes.NameIdentifier</c> is the user id: server-assigned, stable
        /// and unique. It is what the resolver itself uses to establish identity.
        ///
        /// WHY NOT THE ACCOUNT ID. The limiter runs as middleware, before MVC, and
        /// the active account has not been resolved at that point. The only account
        /// identifier available here is the client-supplied
        /// <c>X-Shoofha-Account-Id</c> header, which is unvalidated at this stage —
        /// partitioning on it would let a caller evade the limit by rotating the
        /// header. The user id is at least as strict: one user with several accounts
        /// shares one budget rather than multiplying it.
        ///
        /// The fallbacks never collapse into a shared bucket. An authenticated
        /// caller with no usable subject claim, and an unauthenticated caller with
        /// no remote address, both fall back to the connection id — which is unique
        /// per connection, so a missing value can never make one caller's abuse
        /// throttle everyone else.
        /// </summary>
        public static string PartitionKeyFor(HttpContext context)
        {
            if (context.User.Identity?.IsAuthenticated == true)
            {
                var subject =
                    context.User.FindFirst(ClaimTypes.NameIdentifier)?.Value ??
                    context.User.FindFirst(JwtRegisteredClaimNames.Sub)?.Value;

                if (!string.IsNullOrEmpty(subject)) return $"user:{subject}";
            }

            var ip = context.Connection.RemoteIpAddress?.ToString();
            if (!string.IsNullOrEmpty(ip)) return $"ip:{ip}";

            return $"conn:{context.Connection.Id}";
        }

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
        /// The named rate policy for the delete endpoint.
        ///
        /// Delete had NO dedicated limit: it fell through to the global 100/min
        /// budget, which is the budget a JSON read gets. Every permitted call is a
        /// round trip to object storage, so the endpoint was a cheap way for an
        /// authenticated caller to generate sustained load against the bucket. It is
        /// separate from the upload policy on purpose — sharing one bucket would let
        /// deletes consume the upload allowance and vice versa.
        /// </summary>
        public static RateLimitPartition<string> DeletePartition(HttpContext context) =>
            RateLimitPartition.GetFixedWindowLimiter(
                partitionKey: $"upload-delete:{PartitionKeyFor(context)}",
                factory: _ => new FixedWindowRateLimiterOptions
                {
                    AutoReplenishment = true,
                    PermitLimit = DeletePermitLimit,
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
