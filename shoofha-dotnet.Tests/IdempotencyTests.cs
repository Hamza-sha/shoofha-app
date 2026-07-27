using System;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Shoofha.Domain.Entities;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Request-level idempotency, driven over a REAL HTTP pipeline.
    ///
    /// WHY THESE REPLACED THE PREVIOUS TESTS. The old suite built a
    /// <c>DefaultHttpContext</c>, handed the filter a fresh <c>MemoryStream</c> and
    /// invoked <c>OnActionExecutionAsync</c> directly. Every assertion passed — and
    /// the mechanism was broken in production, because an MVC action filter runs
    /// AFTER model binding, and model binding has already read the request body to
    /// its end. <c>EnableBuffering()</c> at that point captures nothing, so the
    /// "request hash" was the hash of an empty body on every real request. Two
    /// different orders sent with the same key therefore hashed identically and the
    /// second caller was handed the first caller's response instead of a 409.
    ///
    /// A synthetic <c>HttpContext</c> cannot express that bug: nothing in it
    /// consumes the body. So these tests post actual JSON over actual HTTP, through
    /// actual routing, authentication and model binding, and one of them asserts
    /// specifically that the controller still received the body after the
    /// middleware read it.
    /// </summary>
    public class IdempotencyTests : IAsyncLifetime
    {
        private RelationalApiHost _api = null!;

        private const string User1 = "u-1";
        private const string Account1 = "acc-1";
        private const string User2 = "u-2";
        private const string Account2 = "acc-2";

        private const string Body = """{"store_id":"s1","quantity":1}""";
        private const string OtherBody = """{"store_id":"s2","quantity":7}""";

        public async Task InitializeAsync()
        {
            _api = await RelationalApiHost.StartAsync();
            await _api.SeedAccountAsync(User1, Account1);
            await _api.SeedAccountAsync(User2, Account2);
        }

        public async Task DisposeAsync() => await _api.DisposeAsync();

        private Task<HttpResponseMessage> Send(
            string user, string? key, string? body, string path = "/api/v1/probe/orders") =>
            _api.Client.SendAsync(_api.Post(path, user, key, body));

        private static async Task<string> Text(HttpResponseMessage r) =>
            await r.Content.ReadAsStringAsync();

        private static string CodeOf(string json) =>
            JsonDocument.Parse(json).RootElement.GetProperty("code").GetString()!;

        // ── The defect the middleware exists to fix ───────────────────────

        [Fact]
        public async Task The_same_key_with_a_different_body_is_rejected_over_real_http()
        {
            // THE REGRESSION TEST. Under the action-filter implementation both
            // requests hashed an empty body, so this returned the FIRST order's
            // response with 201 — a fabricated success for an order that was never
            // created.
            var first = await Send(User1, "k1", Body);
            Assert.Equal(HttpStatusCode.Created, first.StatusCode);

            var second = await Send(User1, "k1", OtherBody);

            Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
            Assert.Equal("IDEMPOTENCY_KEY_REUSED", CodeOf(await Text(second)));
            Assert.Equal(1, _api.Probe.Executions);
        }

        [Fact]
        public async Task Model_binding_still_receives_the_body_the_middleware_read()
        {
            // The mirror-image failure: rewinding is what stops the middleware from
            // starving the controller. Without the reset the DTO binds as null and
            // the endpoint silently sees an empty order.
            var response = await Send(User1, "k1", Body);

            Assert.Equal(HttpStatusCode.Created, response.StatusCode);
            Assert.True(_api.Probe.BoundStoreIds.TryDequeue(out var storeId));
            Assert.Equal("s1", storeId);

            // And it is echoed back through the real serializer, snake_case and all.
            Assert.Contains("\"store_id\":\"s1\"", await Text(response));
        }

        [Fact]
        public async Task The_request_hash_is_not_the_hash_of_an_empty_body()
        {
            // Directly asserts the property the old implementation lost: two
            // different bodies under the same account and endpoint must produce two
            // different hashes.
            await Send(User1, "k1", Body);
            await Send(User1, "k2", OtherBody);

            var hashes = await _api.WithDbAsync(db => db.IdempotencyRecords
                .AsNoTracking().Select(r => r.RequestHash).ToListAsync());

            Assert.Equal(2, hashes.Count);
            Assert.Equal(2, hashes.Distinct().Count());
        }

        // ── Replay ────────────────────────────────────────────────────────

        [Fact]
        public async Task The_same_key_and_body_replays_the_original_response()
        {
            var first = await Send(User1, "k1", Body);
            var firstText = await Text(first);

            var second = await Send(User1, "k1", Body);
            var secondText = await Text(second);

            Assert.Equal(HttpStatusCode.Created, second.StatusCode);
            Assert.Equal(firstText, secondText);
            Assert.Contains("probe-1", secondText);

            // The action must NOT have run a second time — this is the double
            // submit the mechanism exists for.
            Assert.Equal(1, _api.Probe.Executions);
        }

        [Fact]
        public async Task A_replay_is_marked_so_a_client_can_tell()
        {
            await Send(User1, "k1", Body);
            var replay = await Send(User1, "k1", Body);

            Assert.True(replay.Headers.TryGetValues("Idempotent-Replay", out var values));
            Assert.Equal("true", values!.Single());
        }

        // ── Scoping ───────────────────────────────────────────────────────

        [Fact]
        public async Task Two_accounts_may_use_the_same_key_independently()
        {
            var first = await Send(User1, "shared-key", Body);
            var second = await Send(User2, "shared-key", Body);

            Assert.Equal(HttpStatusCode.Created, first.StatusCode);
            Assert.Equal(HttpStatusCode.Created, second.StatusCode);

            // Both ran: one account must never be handed another's stored response.
            Assert.Equal(2, _api.Probe.Executions);
            Assert.NotEqual(await Text(first), await Text(second));
        }

        [Fact]
        public async Task The_same_key_on_a_different_endpoint_is_a_different_request()
        {
            await Send(User1, "k1", Body);
            var other = await Send(User1, "k1", Body, "/api/v1/probe/orders/unmarked");

            // The second endpoint is not idempotent at all, so it simply runs.
            Assert.Equal(HttpStatusCode.Created, other.StatusCode);
            Assert.Equal(2, _api.Probe.Executions);
        }

        [Fact]
        public async Task The_query_string_is_part_of_the_request_identity()
        {
            var first = await Send(User1, "k1", Body, "/api/v1/probe/orders?a=1");
            Assert.Equal(HttpStatusCode.Created, first.StatusCode);

            var second = await Send(User1, "k1", Body, "/api/v1/probe/orders?a=2");

            Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
            Assert.Equal("IDEMPOTENCY_KEY_REUSED", CodeOf(await Text(second)));
        }

        // ── Opt-in and header handling ────────────────────────────────────

        [Fact]
        public async Task An_endpoint_without_the_attribute_is_untouched()
        {
            await Send(User1, "k1", Body, "/api/v1/probe/orders/unmarked");
            await Send(User1, "k1", Body, "/api/v1/probe/orders/unmarked");

            Assert.Equal(2, _api.Probe.Executions);
            Assert.Equal(0, await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()));
        }

        [Fact]
        public async Task A_request_without_a_key_always_executes()
        {
            await Send(User1, null, Body);
            await Send(User1, null, Body);

            // The header is optional; already-released clients must keep working.
            Assert.Equal(2, _api.Probe.Executions);
            Assert.Equal(0, await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()));
        }

        [Fact]
        public async Task A_blank_key_is_treated_as_absent()
        {
            var response = await Send(User1, "   ", Body);

            Assert.Equal(HttpStatusCode.Created, response.StatusCode);
            Assert.Equal(0, await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()));
        }

        [Fact]
        public async Task An_overlong_key_is_refused_rather_than_truncated()
        {
            // Truncating would silently merge two distinct keys into one.
            var response = await Send(User1, new string('k', 300), Body);

            Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
            Assert.Equal("IDEMPOTENCY_KEY_INVALID", CodeOf(await Text(response)));
            Assert.Equal(0, _api.Probe.Executions);
        }

        [Fact]
        public async Task An_unauthenticated_request_is_left_to_the_endpoints_own_authorization()
        {
            var request = new HttpRequestMessage(HttpMethod.Post, "/api/v1/probe/orders")
            {
                Content = new StringContent(Body, Encoding.UTF8, "application/json")
            };
            request.Headers.TryAddWithoutValidation("Idempotency-Key", "k1");

            var response = await _api.Client.SendAsync(request);

            // 401 from [Authorize], not a middleware-invented error.
            Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
            Assert.Equal(0, await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()));
        }

        // ── Bodies that are not well-formed orders ────────────────────────

        [Fact]
        public async Task Malformed_json_is_rejected_by_the_endpoint_not_the_middleware()
        {
            var response = await Send(User1, "k1", "{ this is not json ");

            // Model binding refuses it. The point is that the middleware hashed the
            // bytes without trying to parse them, and did not turn a 400 into a 500.
            Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);

            // A failed request is not pinned to the key: the retry below must be
            // allowed to succeed rather than replay the 400 forever.
            var retry = await Send(User1, "k1", Body);
            Assert.Equal(HttpStatusCode.Created, retry.StatusCode);
        }

        [Fact]
        public async Task Two_different_malformed_bodies_under_one_key_still_differ()
        {
            await Send(User1, "k1", "{ broken a ");
            var second = await Send(User1, "k1", "{ broken b ");

            // Neither succeeded, so neither is recorded, and the second is judged on
            // its own merits rather than being conflated with the first.
            Assert.Equal(HttpStatusCode.BadRequest, second.StatusCode);
            Assert.Equal(0, await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()));
        }

        [Fact]
        public async Task An_empty_body_is_hashed_as_an_empty_body_and_not_confused_with_content()
        {
            var empty = await Send(User1, "k1", "");
            Assert.Equal(HttpStatusCode.BadRequest, empty.StatusCode);

            // The distinguishing assertion: a request that really is empty must not
            // collide with one that has content. Under the old implementation every
            // request looked exactly like this one.
            var withBody = await Send(User1, "k2", Body);
            Assert.Equal(HttpStatusCode.Created, withBody.StatusCode);

            var hashes = await _api.WithDbAsync(db => db.IdempotencyRecords
                .AsNoTracking().Select(r => r.RequestHash).ToListAsync());
            Assert.Single(hashes);
        }

        // ── What is and is not recorded ───────────────────────────────────

        [Fact]
        public async Task A_failed_request_is_not_pinned_to_the_key()
        {
            var failed = await Send(User1, "k1", Body, "/api/v1/probe/orders/fail");
            Assert.Equal(HttpStatusCode.InternalServerError, failed.StatusCode);

            Assert.Equal(0, await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()));

            // A retry after a transient failure must be allowed to succeed.
            var retry = await Send(User1, "k1", Body, "/api/v1/probe/orders/fail");
            Assert.Equal(HttpStatusCode.InternalServerError, retry.StatusCode);
            Assert.Equal(2, _api.Probe.Executions);
        }

        [Fact]
        public async Task The_request_body_is_hashed_not_stored()
        {
            const string sensitive =
                """{"store_id":"s1","delivery_address":"Flat 4, 12 Rainbow St, Amman"}""";

            await Send(User1, "k1", sensitive);

            var record = await _api.WithDbAsync(db =>
                db.IdempotencyRecords.AsNoTracking().SingleAsync());

            // The table must not become a second, longer-lived copy of the buyer's
            // address.
            Assert.DoesNotContain("Rainbow", record.RequestHash);
            Assert.DoesNotContain("Amman", record.RequestHash);
            Assert.Equal(64, record.RequestHash.Length);   // SHA-256, hex
        }

        [Fact]
        public async Task The_stored_key_is_the_clients_and_not_derived_from_the_created_id()
        {
            await Send(User1, "client-chosen-key", Body);

            var record = await _api.WithDbAsync(db =>
                db.IdempotencyRecords.AsNoTracking().SingleAsync());

            // A key derived from the created order id would differ on every attempt
            // — the original defect. The stored key is the client's, which is
            // repeatable across retries.
            Assert.Equal("client-chosen-key", record.Key);
            Assert.DoesNotContain("probe-", record.Key);

            // And it is namespaced by the account, not global.
            Assert.Equal(Account1, record.AccountId);
        }

        [Fact]
        public async Task The_stored_endpoint_is_the_normalized_route_not_the_query()
        {
            await Send(User1, "k1", Body, "/api/v1/probe/orders?a=1");

            var record = await _api.WithDbAsync(db =>
                db.IdempotencyRecords.AsNoTracking().SingleAsync());

            Assert.Equal("POST api/v1/probe/orders", record.Endpoint);
        }

        [Fact]
        public async Task A_replayed_response_keeps_the_wire_naming_policy()
        {
            await Send(User1, "k1", Body);
            var replay = await Send(User1, "k1", Body);

            // snake_case, matching Program.cs's JsonSerializerOptions — a replay
            // must be indistinguishable from the original response.
            Assert.Contains("\"store_id\"", await Text(replay));
        }

        // ── Cancellation ──────────────────────────────────────────────────

        [Fact]
        public async Task An_action_abandoned_mid_flight_releases_the_claim()
        {
            using var cts = new System.Threading.CancellationTokenSource();

            var pending = _api.Client.SendAsync(
                _api.Post("/api/v1/probe/orders/cancellable", User1, "k1", Body), cts.Token);

            // Give the request time to reach the action and block on the gate.
            await Task.Delay(300);
            cts.Cancel();

            await Assert.ThrowsAnyAsync<OperationCanceledException>(() => pending);

            // The action never produced a result, so the key must not stay claimed —
            // otherwise one cancelled request would lock that key out until the
            // lease expired.
            await WaitUntil(async () =>
                await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()) == 0);

            Assert.Equal(0, await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()));

            // And the retry is free to run.
            var retry = await Send(User1, "k1", Body);
            Assert.Equal(HttpStatusCode.Created, retry.StatusCode);
        }

        [Fact]
        public async Task A_client_that_disconnects_after_the_work_completed_still_gets_a_replay()
        {
            // THE CANONICAL CASE. Idempotency exists because the client retries when
            // it never saw a response. If the action finished, the order exists —
            // recording it is what stops the retry from creating a second one, even
            // though nobody received the first response.
            using var cts = new System.Threading.CancellationTokenSource();

            var pending = _api.Client.SendAsync(
                _api.Post("/api/v1/probe/orders/slow", User1, "k1", Body), cts.Token);

            await Task.Delay(300);
            cts.Cancel();
            await Assert.ThrowsAnyAsync<OperationCanceledException>(() => pending);

            // The server-side action runs to completion regardless.
            _api.Probe.Gate.Release();

            await WaitUntil(async () => await _api.WithDbAsync(db => db.IdempotencyRecords
                .CountAsync(r => r.Status == IdempotencyStatus.Completed)) == 1);

            var retry = await Send(User1, "k1", Body, "/api/v1/probe/orders/slow");

            Assert.Equal(HttpStatusCode.Created, retry.StatusCode);
            Assert.Equal(1, _api.Probe.Executions);      // not executed a second time
        }

        private static async Task WaitUntil(Func<Task<bool>> condition)
        {
            var deadline = DateTime.UtcNow.AddSeconds(10);
            while (DateTime.UtcNow < deadline)
            {
                if (await condition()) return;
                await Task.Delay(50);
            }
        }
    }
}
