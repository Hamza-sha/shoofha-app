using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// SIMULTANEOUS requests carrying the same Idempotency-Key.
    ///
    /// WHAT THESE PROVE THAT THE OTHER TESTS CANNOT. The previous design executed
    /// the action first and recorded the result afterwards. Every sequential test
    /// passed, because a retry that arrives after the first request finished does
    /// find a record. The failing case was the one idempotency is actually for: two
    /// requests in flight at once. Both found no record, both executed, and both
    /// created an order and decremented stock.
    ///
    /// The fix is a claim row inserted BEFORE the action runs, under a unique index.
    /// That guarantee belongs to the storage engine, so it cannot be demonstrated on
    /// the EF in-memory provider — which enforces no unique index and has no
    /// transactions, and would let a broken implementation pass. These run against
    /// SQLite, a real relational engine that raises a real constraint violation on
    /// the losing insert.
    ///
    /// PostgreSQL is the deployment target and is NOT what runs here: no PostgreSQL
    /// instance and no container runtime are available in this environment. The
    /// unique index and the conditional update are ordinary SQL, but confirming them
    /// on PostgreSQL remains a release gate.
    /// </summary>
    public class IdempotencyConcurrencyTests
    {
        private const string User1 = "u-1";
        private const string Account1 = "acc-1";
        private const string User2 = "u-2";
        private const string Account2 = "acc-2";

        private const string Body = """{"store_id":"s1","quantity":1}""";
        private const string OtherBody = """{"store_id":"s2","quantity":9}""";

        private static async Task<RelationalApiHost> HostAsync(
            double waitTimeoutSeconds = 10, double claimLeaseSeconds = 60)
        {
            var api = await RelationalApiHost.StartAsync(settings: new Dictionary<string, string?>
            {
                ["Idempotency:WaitTimeoutSeconds"] =
                    waitTimeoutSeconds.ToString(System.Globalization.CultureInfo.InvariantCulture),
                ["Idempotency:ClaimLeaseSeconds"] =
                    claimLeaseSeconds.ToString(System.Globalization.CultureInfo.InvariantCulture),
                ["Idempotency:PollIntervalMilliseconds"] = "50"
            });

            await api.SeedAccountAsync(User1, Account1);
            await api.SeedAccountAsync(User2, Account2);
            return api;
        }

        private static async Task<string> Text(HttpResponseMessage r) =>
            await r.Content.ReadAsStringAsync();

        private static string CodeOf(string json) =>
            JsonDocument.Parse(json).RootElement.GetProperty("code").GetString()!;

        /// <summary>Waits until the claim row for a key exists, so the second request
        /// is genuinely concurrent rather than merely later.</summary>
        private static async Task WaitForClaimAsync(RelationalApiHost api, string key)
        {
            var deadline = DateTime.UtcNow.AddSeconds(10);
            while (DateTime.UtcNow < deadline)
            {
                var claimed = await api.WithDbAsync(db => db.IdempotencyRecords
                    .AsNoTracking()
                    .AnyAsync(r => r.Key == key && r.Status == IdempotencyStatus.InProgress));
                if (claimed) return;
                await Task.Delay(25);
            }

            throw new InvalidOperationException("The first request never took the claim.");
        }

        // ── The defect ────────────────────────────────────────────────────

        [Fact]
        public async Task Two_simultaneous_identical_requests_execute_the_action_once()
        {
            await using var api = await HostAsync();

            // The first request claims the key and then blocks inside the action.
            var first = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));

            await WaitForClaimAsync(api, "k1");

            // The second arrives while the first is still executing. Under the old
            // "execute, then record" design this ran the action a second time and
            // created a second order.
            var second = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));

            api.Probe.Gate.Release();

            var firstResponse = await first;
            var secondResponse = await second;

            Assert.Equal(HttpStatusCode.Created, firstResponse.StatusCode);
            Assert.Equal(HttpStatusCode.Created, secondResponse.StatusCode);

            // ONE execution, and the loser was handed the winner's response.
            Assert.Equal(1, api.Probe.Executions);
            Assert.Equal(await Text(firstResponse), await Text(secondResponse));

            Assert.True(secondResponse.Headers.Contains("Idempotent-Replay"));
            Assert.False(firstResponse.Headers.Contains("Idempotent-Replay"));
        }

        [Fact]
        public async Task Only_one_claim_row_exists_for_a_key()
        {
            await using var api = await HostAsync();

            var first = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));
            await WaitForClaimAsync(api, "k1");
            var second = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));

            api.Probe.Gate.Release();
            await first;
            await second;

            Assert.Equal(1, await api.WithDbAsync(db =>
                db.IdempotencyRecords.CountAsync(r => r.Key == "k1")));
        }

        [Fact]
        public async Task A_concurrent_request_with_a_different_payload_is_refused_without_waiting()
        {
            // The wait timeout is long, so if the refusal were reached by waiting it
            // would take at least that long.
            await using var api = await HostAsync(waitTimeoutSeconds: 10);

            var first = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));
            await WaitForClaimAsync(api, "k1");

            var stopwatch = Stopwatch.StartNew();
            var second = await api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", OtherBody));
            stopwatch.Stop();

            api.Probe.Gate.Release();
            await first;

            Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
            Assert.Equal("IDEMPOTENCY_KEY_REUSED", CodeOf(await Text(second)));

            // A different payload must NEVER wait for, or reuse, work done for a
            // different request.
            Assert.True(stopwatch.Elapsed < TimeSpan.FromSeconds(5),
                $"refusal took {stopwatch.Elapsed}, so it waited on the other request");

            Assert.Equal(1, api.Probe.Executions);
        }

        [Fact]
        public async Task A_loser_that_waits_too_long_gets_a_typed_retryable_refusal()
        {
            await using var api = await HostAsync(waitTimeoutSeconds: 1);

            var first = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));
            await WaitForClaimAsync(api, "k1");

            var second = await api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));

            api.Probe.Gate.Release();
            await first;

            Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);

            var body = await Text(second);
            Assert.Equal("IDEMPOTENCY_REQUEST_IN_PROGRESS", CodeOf(body));

            // Typed as retryable, and it says when.
            Assert.True(JsonDocument.Parse(body).RootElement.GetProperty("retryable").GetBoolean());
            Assert.True(second.Headers.Contains("Retry-After"));

            // The refusal did not execute the action.
            Assert.Equal(1, api.Probe.Executions);
        }

        [Fact]
        public async Task Different_accounts_may_hold_the_same_key_simultaneously()
        {
            await using var api = await HostAsync();

            var first = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "shared", Body));
            await WaitForClaimAsync(api, "shared");

            var second = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User2, "shared", Body));

            api.Probe.Gate.Release();
            api.Probe.Gate.Release();

            var firstResponse = await first;
            var secondResponse = await second;

            Assert.Equal(HttpStatusCode.Created, firstResponse.StatusCode);
            Assert.Equal(HttpStatusCode.Created, secondResponse.StatusCode);

            // Neither blocked the other, and neither read the other's response.
            Assert.Equal(2, api.Probe.Executions);
            Assert.NotEqual(await Text(firstResponse), await Text(secondResponse));

            var accounts = await api.WithDbAsync(db => db.IdempotencyRecords
                .AsNoTracking().Select(r => r.AccountId).ToListAsync());
            Assert.Equal(2, accounts.Distinct().Count());
        }

        // ── Abandoned claims ──────────────────────────────────────────────

        [Fact]
        public async Task An_expired_claim_is_reacquired_rather_than_blocking_the_key_forever()
        {
            // A one-second lease stands in for "the process that claimed this died".
            await using var api = await HostAsync(waitTimeoutSeconds: 1, claimLeaseSeconds: 1);

            var abandoned = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));
            await WaitForClaimAsync(api, "k1");

            // Let the lease expire.
            await Task.Delay(1500);

            var recovered = await api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));

            Assert.Equal(HttpStatusCode.Created, recovered.StatusCode);
            Assert.Equal(2, api.Probe.Executions);   // the abandoned one plus this

            api.Probe.Gate.Release();
            api.Probe.Gate.Release();
            await abandoned;
        }

        [Fact]
        public async Task A_zombie_claim_holder_cannot_overwrite_the_new_owners_result()
        {
            await using var api = await HostAsync(waitTimeoutSeconds: 1, claimLeaseSeconds: 1);

            var abandoned = api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));
            await WaitForClaimAsync(api, "k1");
            await Task.Delay(1500);

            var recovered = await api.Client.SendAsync(
                api.Post("/api/v1/probe/orders/slow", User1, "k1", Body));
            var recoveredBody = await Text(recovered);

            // Now let the abandoned request finish. Its claim token is stale, so its
            // completion write must not match a row — otherwise the late finisher
            // would replace the result the client was already given.
            api.Probe.Gate.Release();
            api.Probe.Gate.Release();
            await abandoned;

            var stored = await api.WithDbAsync(db =>
                db.IdempotencyRecords.AsNoTracking().SingleAsync(r => r.Key == "k1"));

            Assert.Equal(IdempotencyStatus.Completed, stored.Status);
            Assert.Equal(recoveredBody, stored.ResponseBody);
        }

        // ── The storage guarantee itself ──────────────────────────────────

        [Fact]
        public async Task The_unique_constraint_is_enforced_by_the_database()
        {
            // The claim protocol is only as good as this. EF's in-memory provider
            // does NOT enforce unique indexes, so a suite built on it would pass
            // while the production guarantee was missing entirely.
            await using var api = await HostAsync();

            await api.WithDbAsync(async db =>
            {
                db.IdempotencyRecords.Add(Claim("dup"));
                await db.SaveChangesAsync();
            });

            await Assert.ThrowsAsync<DbUpdateException>(() => api.WithDbAsync(async db =>
            {
                db.IdempotencyRecords.Add(Claim("dup"));
                await db.SaveChangesAsync();
            }));

            Assert.Equal(1, await api.WithDbAsync(db =>
                db.IdempotencyRecords.CountAsync(r => r.Key == "dup")));
        }

        [Fact]
        public async Task The_same_key_on_a_different_endpoint_is_not_a_duplicate()
        {
            await using var api = await HostAsync();

            await api.WithDbAsync(async db =>
            {
                db.IdempotencyRecords.Add(Claim("k", endpoint: "POST api/v1/a"));
                db.IdempotencyRecords.Add(Claim("k", endpoint: "POST api/v1/b"));
                await db.SaveChangesAsync();
            });

            Assert.Equal(2, await api.WithDbAsync(db =>
                db.IdempotencyRecords.CountAsync(r => r.Key == "k")));
        }

        private static IdempotencyRecord Claim(string key, string endpoint = "POST api/v1/probe/orders") =>
            new()
            {
                AccountId = Account1,
                Key = key,
                Endpoint = endpoint,
                RequestHash = new string('a', 64),
                Status = IdempotencyStatus.InProgress
            };
    }
}
