using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Abstractions;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.Routing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Filters;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Request-level idempotency.
    ///
    /// The review finding was that idempotency was derived from a newly created
    /// Order ID — a value that DIFFERS on every retry, so it could not deduplicate
    /// the client double-submit it was supposed to prevent. These tests drive the
    /// filter that replaced it.
    /// </summary>
    public class IdempotencyTests
    {
        private static readonly AccountPermissionResolver Perms = new();

        private static AccountContext Ctx(string accountId)
        {
            var ctx = new AccountContext();
            ctx.Populate($"u-{accountId}", accountId, "consumer", "owner", "active", Perms.ForRole("owner"));
            return ctx;
        }

        private static ApplicationDbContext SharedDb(string name)
        {
            var options = new DbContextOptionsBuilder<ApplicationDbContext>()
                .UseInMemoryDatabase(name)
                .ConfigureWarnings(w => w.Ignore(
                    Microsoft.EntityFrameworkCore.Diagnostics.InMemoryEventId.TransactionIgnoredWarning))
                .Options;
            return new ApplicationDbContext(options);
        }

        /// <summary>Runs the filter around a stub action and returns what the caller
        /// would receive, plus whether the action actually ran.</summary>
        private static async Task<(IActionResult? Result, bool ActionRan)> Invoke(
            ApplicationDbContext db,
            IAccountContext ctx,
            string? key,
            string body,
            Func<IActionResult> action,
            string path = "/api/v1/orders",
            string query = "")
        {
            var http = new DefaultHttpContext();
            http.Request.Method = "POST";
            http.Request.Path = path;
            http.Request.QueryString = new QueryString(query);
            http.Request.Body = new MemoryStream(Encoding.UTF8.GetBytes(body));
            http.Request.ContentType = "application/json";

            if (key != null) http.Request.Headers[IdempotencyFilter.HeaderName] = key;

            var actionContext = new ActionContext(http, new RouteData(), new ControllerActionDescriptor());

            var executing = new ActionExecutingContext(
                actionContext, new List<IFilterMetadata>(),
                new Dictionary<string, object?>(), controller: null!);

            var ran = false;

            var filter = new IdempotencyFilter(db, ctx, NullLogger<IdempotencyFilter>.Instance);

            await filter.OnActionExecutionAsync(executing, () =>
            {
                ran = true;
                var executed = new ActionExecutedContext(
                    actionContext, new List<IFilterMetadata>(), controller: null!)
                {
                    Result = action()
                };
                return Task.FromResult(executed);
            });

            // When the filter short-circuits it sets Result and never calls next().
            return (executing.Result ?? action(), ran);
        }

        private static IActionResult Created(string orderId) =>
            new ObjectResult(new { id = orderId, status = "pending" }) { StatusCode = 201 };

        private const string Body = """{"store_id":"s1","items":[{"product_id":"p1","quantity":1}]}""";

        // ── Without a key, nothing changes ────────────────────────────────

        [Fact]
        public async Task A_request_without_a_key_always_executes()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            var (_, ran1) = await Invoke(db, Ctx("acc1"), null, Body, () => Created("o1"));
            var (_, ran2) = await Invoke(db, Ctx("acc1"), null, Body, () => Created("o2"));

            // The header is optional; already-released clients must keep working.
            Assert.True(ran1);
            Assert.True(ran2);
            Assert.Equal(0, await db.IdempotencyRecords.CountAsync());
        }

        [Fact]
        public async Task A_blank_key_is_treated_as_absent()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());
            var (_, ran) = await Invoke(db, Ctx("acc1"), "   ", Body, () => Created("o1"));

            Assert.True(ran);
            Assert.Equal(0, await db.IdempotencyRecords.CountAsync());
        }

        // ── Same key, same payload → replay ───────────────────────────────

        [Fact]
        public async Task The_same_key_and_payload_replays_the_original_result()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            var (first, ran1) = await Invoke(db, Ctx("acc1"), "k1", Body, () => Created("order-A"));
            Assert.True(ran1);
            Assert.Equal(201, (first as ObjectResult)?.StatusCode);

            // The retry: same key, same body. The action must NOT run again —
            // this is the double-charge the old order-id-derived key could not stop.
            var (second, ran2) = await Invoke(db, Ctx("acc1"), "k1", Body, () => Created("order-B"));

            Assert.False(ran2);

            var replay = Assert.IsType<ContentResult>(second);
            Assert.Equal(201, replay.StatusCode);
            Assert.Contains("order-A", replay.Content);
            Assert.DoesNotContain("order-B", replay.Content!);
        }

        [Fact]
        public async Task A_replayed_response_uses_the_wire_naming_policy()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            await Invoke(db, Ctx("acc1"), "k1", Body,
                () => new ObjectResult(new { OrderId = "o1", IsPaid = false }) { StatusCode = 201 });

            var (second, _) = await Invoke(db, Ctx("acc1"), "k1", Body, () => Created("other"));

            // snake_case, matching Program.cs's JsonSerializerOptions — a replay
            // must be indistinguishable from the original response.
            var replay = Assert.IsType<ContentResult>(second);
            Assert.Contains("order_id", replay.Content!);
            Assert.Contains("is_paid", replay.Content!);
        }

        [Fact]
        public async Task Idempotency_survives_a_new_request_scope()
        {
            var name = Guid.NewGuid().ToString();

            await using (var db1 = SharedDb(name))
                await Invoke(db1, Ctx("acc1"), "k1", Body, () => Created("order-A"));

            // A different DbContext — a different request, or a different instance.
            // Persisted, so it works; an in-memory dictionary would not.
            await using var db2 = SharedDb(name);
            var (second, ran) = await Invoke(db2, Ctx("acc1"), "k1", Body, () => Created("order-B"));

            Assert.False(ran);
            Assert.Contains("order-A", Assert.IsType<ContentResult>(second).Content!);
        }

        // ── Same key, different payload → rejected ────────────────────────

        [Fact]
        public async Task The_same_key_with_a_different_payload_is_rejected()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            await Invoke(db, Ctx("acc1"), "k1", Body, () => Created("order-A"));

            var different = """{"store_id":"s2","items":[{"product_id":"p9","quantity":7}]}""";
            var (second, ran) = await Invoke(db, Ctx("acc1"), "k1", different, () => Created("order-B"));

            Assert.False(ran);

            var result = Assert.IsType<ObjectResult>(second);
            Assert.Equal(409, result.StatusCode);
            Assert.Equal("IDEMPOTENCY_KEY_REUSED",
                result.Value!.GetType().GetProperty("code")!.GetValue(result.Value));
        }

        [Fact]
        public async Task The_query_string_is_part_of_the_request_identity()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            await Invoke(db, Ctx("acc1"), "k1", Body, () => Created("order-A"), query: "?a=1");
            var (second, ran) = await Invoke(db, Ctx("acc1"), "k1", Body, () => Created("order-B"), query: "?a=2");

            Assert.False(ran);
            Assert.Equal(409, (second as ObjectResult)?.StatusCode);
        }

        // ── Scoping ───────────────────────────────────────────────────────

        [Fact]
        public async Task Keys_are_scoped_per_account()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            await Invoke(db, Ctx("acc1"), "shared-key", Body, () => Created("order-A"));

            // A different account using the same key string must not collide with,
            // or be able to read, the first account's stored response.
            var (second, ran) = await Invoke(db, Ctx("acc2"), "shared-key", Body, () => Created("order-B"));

            Assert.True(ran);
            Assert.Equal(201, (second as ObjectResult)?.StatusCode);
        }

        [Fact]
        public async Task Keys_are_scoped_per_endpoint()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            await Invoke(db, Ctx("acc1"), "k1", Body, () => Created("order-A"));

            // The same key on a different operation is a different request, not a
            // replay of the first.
            var (_, ran) = await Invoke(db, Ctx("acc1"), "k1", Body, () => Created("x"),
                path: "/api/v1/checkout");

            Assert.True(ran);
        }

        // ── What is and is not recorded ───────────────────────────────────

        [Fact]
        public async Task A_failed_request_is_not_recorded()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            await Invoke(db, Ctx("acc1"), "k1", Body,
                () => new ObjectResult(new { code = "ORDER_FAILED" }) { StatusCode = 500 });

            Assert.Equal(0, await db.IdempotencyRecords.CountAsync());

            // A retry after a transient failure must be allowed to succeed rather
            // than replay the 500 forever.
            var (_, ran) = await Invoke(db, Ctx("acc1"), "k1", Body, () => Created("order-A"));
            Assert.True(ran);
        }

        [Fact]
        public async Task The_request_body_is_hashed_not_stored()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            const string sensitive = """{"store_id":"s1","delivery_address":"Flat 4, 12 Rainbow St, Amman"}""";
            await Invoke(db, Ctx("acc1"), "k1", sensitive, () => Created("order-A"));

            var record = await db.IdempotencyRecords.AsNoTracking().SingleAsync();

            // The table must not become a second, longer-lived copy of the buyer's
            // address.
            Assert.DoesNotContain("Rainbow", record.RequestHash);
            Assert.DoesNotContain("Amman", record.RequestHash);
            Assert.Equal(64, record.RequestHash.Length);   // SHA-256, hex
        }

        [Fact]
        public async Task An_overlong_key_is_refused_rather_than_truncated()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            // Truncating would silently merge two distinct keys into one.
            var (result, ran) = await Invoke(
                db, Ctx("acc1"), new string('k', 300), Body, () => Created("order-A"));

            Assert.False(ran);
            Assert.Equal(400, (result as ObjectResult)?.StatusCode);
        }

        [Fact]
        public async Task The_key_is_not_derived_from_the_created_order_id()
        {
            await using var db = SharedDb(Guid.NewGuid().ToString());

            await Invoke(db, Ctx("acc1"), "client-chosen-key", Body, () => Created("server-order-id"));

            var record = await db.IdempotencyRecords.AsNoTracking().SingleAsync();

            // The stored key is the CLIENT's, which is repeatable across retries.
            // A key derived from the created order id would differ every attempt —
            // the defect this replaced.
            Assert.Equal("client-chosen-key", record.Key);
            Assert.DoesNotContain("server-order-id", record.Key);
        }
    }
}
