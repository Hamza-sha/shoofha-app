using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Security.Claims;
using System.Threading;
using System.Threading.RateLimiting;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Shoofha.Infrastructure.Services;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Who shares a rate-limit bucket with whom.
    ///
    /// THE DEFECT. The partition key was <c>User.Identity.Name</c>, which for this
    /// API resolves to the <c>ClaimTypes.Name</c> claim — and
    /// <c>JwtTokenGenerator</c> fills that claim with <c>User.Name</c>, the user's
    /// DISPLAY NAME. Display names are user-chosen and not unique, so two accounts
    /// that happened to pick the same name shared one bucket and either could
    /// exhaust the other's upload budget. Worse, it was targetable: rename yourself
    /// to match someone and you are in their bucket. And when the claim was absent
    /// the expression fell back to the literal string "authenticated", collapsing
    /// every such caller into a single global bucket.
    ///
    /// These tests pin the identity the partition is derived from, because that
    /// choice is invisible in behaviour until two callers collide.
    /// </summary>
    public class UploadRateLimitPartitionTests
    {
        private static HttpContext Caller(
            string? userId, string displayName, string ip = "10.0.0.1",
            string path = "/api/v1/upload/video")
        {
            var context = new DefaultHttpContext();
            context.Request.Path = path;
            context.Connection.RemoteIpAddress = IPAddress.Parse(ip);

            var claims = new List<Claim> { new(ClaimTypes.Name, displayName) };
            if (userId != null) claims.Add(new Claim(ClaimTypes.NameIdentifier, userId));

            context.User = new ClaimsPrincipal(new ClaimsIdentity(claims, "TestAuth"));
            return context;
        }

        private static HttpContext Anonymous(string? ip)
        {
            var context = new DefaultHttpContext();
            context.Request.Path = "/api/v1/upload/video";
            if (ip != null) context.Connection.RemoteIpAddress = IPAddress.Parse(ip);
            return context;
        }

        // ── The regression ────────────────────────────────────────────────

        [Fact]
        public void Two_users_with_identical_display_names_do_not_share_a_bucket()
        {
            // THE REGRESSION TEST. Both are called "أحمد". Under the previous key
            // these produced the same partition, so one could consume the other's
            // upload allowance — and could do so deliberately.
            var first = Caller("user-1", "أحمد");
            var second = Caller("user-2", "أحمد");

            Assert.NotEqual(
                UploadRateLimit.PartitionKeyFor(first),
                UploadRateLimit.PartitionKeyFor(second));
        }

        [Fact]
        public void Two_users_with_identical_display_names_behind_one_ip_do_not_share_a_bucket()
        {
            // A shared NAT or carrier address must not reintroduce the collision by
            // the back door.
            var first = Caller("user-1", "أحمد", ip: "10.0.0.7");
            var second = Caller("user-2", "أحمد", ip: "10.0.0.7");

            Assert.NotEqual(
                UploadRateLimit.PartitionKeyFor(first),
                UploadRateLimit.PartitionKeyFor(second));
        }

        [Fact]
        public async Task One_user_exhausting_the_limit_does_not_throttle_a_namesake()
        {
            using var limiter = PartitionedRateLimiter.Create<HttpContext, string>(
                UploadRateLimit.RatePartition);

            var leases = new List<RateLimitLease>();
            for (var i = 0; i < UploadRateLimit.PermitLimit; i++)
                leases.Add(await limiter.AcquireAsync(Caller("user-1", "أحمد"), 1, CancellationToken.None));

            Assert.All(leases, l => Assert.True(l.IsAcquired));

            // user-1 is now out of permits.
            var exhausted = await limiter.AcquireAsync(
                Caller("user-1", "أحمد"), 1, CancellationToken.None);
            Assert.False(exhausted.IsAcquired);

            // The namesake is unaffected — the property the display-name key lost.
            var namesake = await limiter.AcquireAsync(
                Caller("user-2", "أحمد"), 1, CancellationToken.None);
            Assert.True(namesake.IsAcquired);

            foreach (var l in leases) l.Dispose();
            exhausted.Dispose();
            namesake.Dispose();
        }

        [Fact]
        public void The_same_user_keeps_one_bucket_even_after_renaming()
        {
            // The corollary: identity is the user id, so changing a display name is
            // not a way to reset the budget.
            var before = Caller("user-1", "أحمد");
            var after = Caller("user-1", "محمد");

            Assert.Equal(
                UploadRateLimit.PartitionKeyFor(before),
                UploadRateLimit.PartitionKeyFor(after));
        }

        [Fact]
        public void The_partition_is_not_the_display_name()
        {
            // Direct assertion, so a future refactor that reintroduces the display
            // name fails here rather than silently.
            var key = UploadRateLimit.PartitionKeyFor(Caller("user-1", "أحمد"));

            Assert.DoesNotContain("أحمد", key);
            Assert.Contains("user-1", key);
        }

        // ── Fallbacks never collapse into one bucket ──────────────────────

        [Fact]
        public void An_authenticated_caller_without_a_subject_claim_falls_back_to_its_address()
        {
            // Previously every such caller became the literal partition
            // "authenticated" — one bucket for all of them.
            var first = Caller(userId: null, "أحمد", ip: "10.0.0.1");
            var second = Caller(userId: null, "أحمد", ip: "10.0.0.2");

            Assert.NotEqual(
                UploadRateLimit.PartitionKeyFor(first),
                UploadRateLimit.PartitionKeyFor(second));
        }

        [Fact]
        public void Unauthenticated_callers_are_partitioned_by_address()
        {
            Assert.NotEqual(
                UploadRateLimit.PartitionKeyFor(Anonymous("10.0.0.1")),
                UploadRateLimit.PartitionKeyFor(Anonymous("10.0.0.2")));
        }

        [Fact]
        public void A_caller_with_no_address_falls_back_to_its_connection_not_a_shared_constant()
        {
            var first = Anonymous(null);
            var second = Anonymous(null);

            // Two different connections with no remote address must not share a
            // bucket: a shared constant here would let one such caller throttle
            // every other one.
            first.Connection.Id = "conn-a";
            second.Connection.Id = "conn-b";

            Assert.NotEqual(
                UploadRateLimit.PartitionKeyFor(first),
                UploadRateLimit.PartitionKeyFor(second));
        }

        [Fact]
        public void An_authenticated_caller_and_an_unauthenticated_one_never_collide()
        {
            // The prefixes exist so a user id can never be mistaken for an address.
            var authenticated = UploadRateLimit.PartitionKeyFor(Caller("10.0.0.1", "أحمد"));
            var anonymous = UploadRateLimit.PartitionKeyFor(Anonymous("10.0.0.1"));

            Assert.NotEqual(authenticated, anonymous);
        }

        // ── Delete gets its own budget ────────────────────────────────────

        [Fact]
        public void Delete_and_upload_do_not_share_a_bucket()
        {
            var caller = Caller("user-1", "أحمد", path: "/api/v1/upload");

            Assert.NotEqual(
                UploadRateLimit.RatePartition(caller).PartitionKey,
                UploadRateLimit.DeletePartition(caller).PartitionKey);
        }

        [Fact]
        public void Delete_is_partitioned_by_identity_too()
        {
            var first = Caller("user-1", "أحمد", path: "/api/v1/upload");
            var second = Caller("user-2", "أحمد", path: "/api/v1/upload");

            Assert.NotEqual(
                UploadRateLimit.DeletePartition(first).PartitionKey,
                UploadRateLimit.DeletePartition(second).PartitionKey);
        }

        [Fact]
        public async Task The_delete_limiter_actually_rejects_over_the_limit()
        {
            // Delete previously had no dedicated limit at all: it inherited the
            // global 100/min budget a JSON read gets, while every call costs a round
            // trip to object storage.
            using var limiter = PartitionedRateLimiter.Create<HttpContext, string>(
                UploadRateLimit.DeletePartition);

            HttpContext Deleter() => Caller("user-1", "أحمد", path: "/api/v1/upload");

            var leases = new List<RateLimitLease>();
            for (var i = 0; i < UploadRateLimit.DeletePermitLimit; i++)
                leases.Add(await limiter.AcquireAsync(Deleter(), 1, CancellationToken.None));

            Assert.All(leases, l => Assert.True(l.IsAcquired));

            var overflow = await limiter.AcquireAsync(Deleter(), 1, CancellationToken.None);
            Assert.False(overflow.IsAcquired);

            foreach (var l in leases) l.Dispose();
            overflow.Dispose();
        }

        [Fact]
        public void Concurrency_partitions_use_the_same_identity()
        {
            var first = Caller("user-1", "أحمد", ip: "10.0.0.7");
            var second = Caller("user-2", "أحمد", ip: "10.0.0.7");

            Assert.NotEqual(
                UploadRateLimit.ConcurrencyPartition(first).PartitionKey,
                UploadRateLimit.ConcurrencyPartition(second).PartitionKey);
        }
    }
}
