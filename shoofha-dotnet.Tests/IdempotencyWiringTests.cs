using System;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Reflection;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Shoofha.Domain.Entities;
using Shoofha.WebApi.Controllers;
using Shoofha.WebApi.Filters;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// That the mechanism is actually CONNECTED to the endpoint it protects.
    ///
    /// WHY THIS IS ITS OWN FILE. Moving idempotency from an MVC action filter to
    /// middleware changed how an endpoint opts in: a <c>TypeFilterAttribute</c> is
    /// found by MVC's filter pipeline, whereas middleware can only see endpoint
    /// METADATA. Both are spelled `[Idempotent]` at the call site, so a mistake in
    /// that translation is invisible — the attribute stays where it was, the code
    /// compiles, every behavioural test passes against the probe controller, and the
    /// real order endpoint is silently unprotected.
    ///
    /// These tests assert the wiring itself rather than the behaviour.
    /// </summary>
    public class IdempotencyWiringTests : IAsyncLifetime
    {
        private RelationalApiHost _api = null!;

        private const string User1 = "u-1";
        private const string Account1 = "acc-1";
        private const string Body = """{"store_id":"s1","quantity":1}""";

        public async Task InitializeAsync()
        {
            _api = await RelationalApiHost.StartAsync();
            await _api.SeedAccountAsync(User1, Account1);
        }

        public async Task DisposeAsync() => await _api.DisposeAsync();

        // ── The real endpoint still opts in ───────────────────────────────

        [Fact]
        public void The_order_creation_endpoint_is_marked_idempotent()
        {
            // If this ever fails, order creation has quietly lost its double-submit
            // protection while every other idempotency test carries on passing.
            var create = typeof(OrdersController)
                .GetMethod(nameof(OrdersController.CreateOrder), BindingFlags.Public | BindingFlags.Instance);

            Assert.NotNull(create);
            Assert.NotNull(create!.GetCustomAttribute<IdempotentAttribute>());
        }

        [Fact]
        public void The_marker_is_a_plain_attribute_so_it_reaches_endpoint_metadata()
        {
            // MVC copies attributes on the action and its controller into
            // Endpoint.Metadata. A TypeFilterAttribute would still be found by the
            // FILTER pipeline — and never by middleware, which is where the work now
            // happens.
            Assert.True(typeof(Attribute).IsAssignableFrom(typeof(IdempotentAttribute)));
            Assert.False(
                typeof(Microsoft.AspNetCore.Mvc.TypeFilterAttribute)
                    .IsAssignableFrom(typeof(IdempotentAttribute)));
        }

        [Fact]
        public void A_marked_action_exposes_the_attribute_as_endpoint_metadata()
        {
            // The mechanism the middleware depends on, asserted against the real
            // routing table rather than assumed.
            var endpoints = _api.Services
                .GetRequiredService<EndpointDataSource>()
                .Endpoints
                .OfType<RouteEndpoint>()
                .ToList();

            var marked = endpoints.SingleOrDefault(e =>
                e.RoutePattern.RawText == "api/v1/probe/orders" &&
                e.Metadata.GetMetadata<IdempotentAttribute>() != null);

            Assert.NotNull(marked);

            var unmarked = endpoints.Single(e =>
                e.RoutePattern.RawText == "api/v1/probe/orders/unmarked");

            Assert.Null(unmarked.Metadata.GetMetadata<IdempotentAttribute>());
        }

        // ── Responses too large to retain ─────────────────────────────────

        [Fact]
        public async Task An_oversized_response_is_delivered_in_full_to_the_first_caller()
        {
            // The capture is a TEE, not a buffer-then-forward: exceeding the ceiling
            // must not truncate what the client receives.
            var response = await _api.Client.SendAsync(
                _api.Post("/api/v1/probe/orders/huge", User1, "k1", Body));

            Assert.Equal(HttpStatusCode.Created, response.StatusCode);
            Assert.True((await response.Content.ReadAsStringAsync()).Length > 400 * 1024);
        }

        [Fact]
        public async Task An_unretained_response_is_refused_rather_than_invented_or_rerun()
        {
            await _api.Client.SendAsync(_api.Post("/api/v1/probe/orders/huge", User1, "k1", Body));

            var replay = await _api.Client.SendAsync(
                _api.Post("/api/v1/probe/orders/huge", User1, "k1", Body));

            // Two things must both hold: the action does NOT run again (that is the
            // whole point), and no response body is fabricated for one we no longer
            // have.
            Assert.Equal(1, _api.Probe.Executions);
            Assert.Equal(HttpStatusCode.Conflict, replay.StatusCode);

            var code = JsonDocument.Parse(await replay.Content.ReadAsStringAsync())
                .RootElement.GetProperty("code").GetString();

            Assert.Equal("IDEMPOTENCY_RESPONSE_UNAVAILABLE", code);

            var record = await _api.WithDbAsync(db =>
                db.IdempotencyRecords.AsNoTracking().SingleAsync());

            Assert.True(record.ResponseTruncated);
            Assert.Null(record.ResponseBody);
            Assert.Equal(IdempotencyStatus.Completed, record.Status);
        }

        // ── The middleware is inert where it should be ────────────────────

        [Fact]
        public async Task A_request_that_matches_no_endpoint_passes_straight_through()
        {
            var request = new HttpRequestMessage(HttpMethod.Post, "/api/v1/does-not-exist")
            {
                Content = new StringContent(Body, System.Text.Encoding.UTF8, "application/json")
            };
            request.Headers.TryAddWithoutValidation("Idempotency-Key", "k1");

            var response = await _api.Client.SendAsync(request);

            Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
            Assert.Equal(0, await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()));
        }

        [Fact]
        public async Task A_get_request_is_untouched()
        {
            var request = new HttpRequestMessage(HttpMethod.Get, "/api/v1/probe/orders");
            request.Headers.TryAddWithoutValidation("Idempotency-Key", "k1");

            var response = await _api.Client.SendAsync(request);

            // Mapped for POST only, so this is a 405 — and nothing was claimed.
            Assert.Equal(HttpStatusCode.MethodNotAllowed, response.StatusCode);
            Assert.Equal(0, await _api.WithDbAsync(db => db.IdempotencyRecords.CountAsync()));
        }
    }
}
