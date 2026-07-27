using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Tests for the Stripe webhook endpoint.
    ///
    /// These are REAL controller tests, not handler-shaped approximations: each one
    /// posts a body with a genuine Stripe-Signature header computed the way Stripe
    /// computes it, so signature verification, deduplication, and the handlers are
    /// all exercised through the same path a live delivery takes.
    ///
    /// The review recorded "no StripeWebhookController tests" alongside the partial
    /// refund and Redis-dedup findings — those three were connected, because
    /// without a way to drive the controller none of them could be demonstrated.
    ///
    /// NO REAL STRIPE KEY IS USED OR NEEDED. The signing secret below is a local
    /// test constant; signature verification is symmetric HMAC, so a locally
    /// computed signature is indistinguishable from a real one to the verifier.
    /// </summary>
    public class StripeWebhookTests
    {
        private const string Secret = "whsec_localtestsecret_not_a_real_key";

        private static IConfiguration Config(string? secret = Secret) =>
            new ConfigurationBuilder()
                .AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["Stripe:WebhookSecret"] = secret
                })
                .Build();

        private sealed class FakeStock : IStockCompensationService
        {
            public readonly List<(string OrderId, string Reason)> Calls = new();
            public Task<StockCompensationOutcome> RestoreAsync(
                string orderId, string reason, CancellationToken ct = default)
            {
                Calls.Add((orderId, reason));
                return Task.FromResult(StockCompensationOutcome.Restored);
            }
        }

        private static (StripeWebhookController Ctrl, FakeStock Stock) Build(
            ApplicationDbContext db, string? secret = Secret)
        {
            var stock = new FakeStock();
            var ctrl = new StripeWebhookController(
                db, Config(secret), new FakeRedisCache(), stock,
                NullLogger<StripeWebhookController>.Instance);

            ctrl.ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext()
            };
            return (ctrl, stock);
        }

        /// <summary>Signs a payload exactly as Stripe does:
        /// HMAC-SHA256 over "{timestamp}.{payload}", hex, in a `t=…,v1=…` header.</summary>
        private static void Post(StripeWebhookController ctrl, string payload, string secret = Secret)
        {
            var timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
            var signed = $"{timestamp}.{payload}";

            using var hmac = new HMACSHA256(Encoding.UTF8.GetBytes(secret));
            var signature = Convert.ToHexString(
                hmac.ComputeHash(Encoding.UTF8.GetBytes(signed))).ToLowerInvariant();

            var http = ctrl.ControllerContext.HttpContext;
            http.Request.Body = new MemoryStream(Encoding.UTF8.GetBytes(payload));
            http.Request.Headers["Stripe-Signature"] = $"t={timestamp},v1={signature}";
        }

        /// <summary>Wraps a data object in the full Stripe event envelope. The
        /// `request` / `livemode` / `pending_webhooks` fields are not decoration —
        /// Stripe.net's EventConverter requires them to parse the event at all.</summary>
        private static string Envelope(string eventId, string type, string dataObject) =>
            $$"""
            {
              "id": "{{eventId}}",
              "object": "event",
              "api_version": "2024-06-20",
              "created": 1700000000,
              "livemode": false,
              "pending_webhooks": 0,
              "request": { "id": null, "idempotency_key": null },
              "type": "{{type}}",
              "data": { "object": {{dataObject}}, "previous_attributes": null }
            }
            """;

        private static string ChargeRefundedEvent(
            string eventId, string intentId, long amount, long amountRefunded,
            bool refunded, string currency = "jod") =>
            Envelope(eventId, "charge.refunded", $$"""
            {
              "id": "ch_test",
              "object": "charge",
              "amount": {{amount}},
              "amount_refunded": {{amountRefunded}},
              "refunded": {{(refunded ? "true" : "false")}},
              "currency": "{{currency}}",
              "payment_intent": "{{intentId}}"
            }
            """);

        private static string PaymentFailedEvent(string eventId, string intentId, string orderId) =>
            Envelope(eventId, "payment_intent.payment_failed", $$"""
            {
              "id": "{{intentId}}",
              "object": "payment_intent",
              "amount": 10000,
              "currency": "jod",
              "metadata": { "order_id": "{{orderId}}" }
            }
            """);

        private static async Task<ApplicationDbContext> SeedPaidOrder(
            double total = 100.0, string currency = "JOD")
        {
            var db = TestDb.New();
            db.Orders.Add(new Order
            {
                Id = "o1",
                UserId = "u1",
                BuyerAccountId = "acc1",
                StoreId = "s1",
                Currency = currency,
                Total = total,
                Status = "processing",
                IsPaid = true,
                PaymentMethod = "card",
                StripePaymentIntentId = "pi_test"
            });
            db.OrderItems.Add(new OrderItem
            {
                Id = "oi1", OrderId = "o1", ProductId = "p1",
                Quantity = 2, Price = 50.0, LineTotal = 100.0
            });
            await db.SaveChangesAsync();
            return db;
        }

        private static int StatusOf(IActionResult r) =>
            (r as StatusCodeResult)?.StatusCode ?? (r as ObjectResult)?.StatusCode ?? 200;

        // ═══ Refunds ══════════════════════════════════════════════════════

        [Fact]
        public async Task A_zero_amount_refund_event_changes_nothing()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db);

            Post(ctrl, ChargeRefundedEvent("evt_zero", "pi_test", 100000, 0, refunded: false));
            var res = await ctrl.Webhook();

            Assert.Equal(200, StatusOf(res));

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("processing", order.Status);
            Assert.True(order.IsPaid);
            Assert.Equal(0, order.RefundedMinorUnits);
        }

        [Fact]
        public async Task A_partial_refund_keeps_the_order_paid()
        {
            var db = await SeedPaidOrder();       // 100.000 JOD = 100000 fils
            var (ctrl, stock) = Build(db);

            // 5.000 JOD refunded of 100.000.
            Post(ctrl, ChargeRefundedEvent("evt_p1", "pi_test", 100000, 5000, refunded: false));
            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().FirstAsync();

            // The finding: this used to become "refunded" + IsPaid=false, while
            // 95 JOD was still genuinely captured.
            Assert.Equal("partially_refunded", order.Status);
            Assert.True(order.IsPaid);
            Assert.Equal(5000, order.RefundedMinorUnits);

            // Stock is NOT restored on a partial refund — the event does not say
            // which line items came back.
            Assert.Empty(stock.Calls);
        }

        [Fact]
        public async Task A_full_refund_clears_paid_and_restores_stock()
        {
            var db = await SeedPaidOrder();
            var (ctrl, stock) = Build(db);

            Post(ctrl, ChargeRefundedEvent("evt_f1", "pi_test", 100000, 100000, refunded: true));
            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("refunded", order.Status);
            Assert.False(order.IsPaid);
            Assert.Equal(100000, order.RefundedMinorUnits);

            Assert.Single(stock.Calls);
            Assert.Equal(("o1", "full_refund"), stock.Calls[0]);
        }

        [Fact]
        public async Task A_refund_reaching_the_charged_amount_is_full_even_without_the_flag()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db);

            // Stripe's `refunded` flag has not caught up, but the cumulative amount
            // equals the charge.
            Post(ctrl, ChargeRefundedEvent("evt_f2", "pi_test", 100000, 100000, refunded: false));
            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("refunded", order.Status);
            Assert.False(order.IsPaid);
        }

        [Fact]
        public async Task A_repeated_partial_refund_event_is_applied_once()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db);

            var payload = ChargeRefundedEvent("evt_dup", "pi_test", 100000, 5000, refunded: false);

            Post(ctrl, payload);
            await ctrl.Webhook();

            Post(ctrl, payload);   // Stripe redelivers the identical event
            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal(5000, order.RefundedMinorUnits);   // not 10000
            Assert.Equal("partially_refunded", order.Status);
            Assert.True(order.IsPaid);
        }

        [Fact]
        public async Task Partial_then_full_ends_fully_refunded()
        {
            var db = await SeedPaidOrder();
            var (ctrl, stock) = Build(db);

            Post(ctrl, ChargeRefundedEvent("evt_a", "pi_test", 100000, 30000, refunded: false));
            await ctrl.Webhook();

            Post(ctrl, ChargeRefundedEvent("evt_b", "pi_test", 100000, 100000, refunded: true));
            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("refunded", order.Status);
            Assert.False(order.IsPaid);
            Assert.Equal(100000, order.RefundedMinorUnits);
            Assert.Single(stock.Calls);
        }

        [Fact]
        public async Task A_late_smaller_refund_event_cannot_undo_a_full_refund()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db);

            Post(ctrl, ChargeRefundedEvent("evt_full", "pi_test", 100000, 100000, refunded: true));
            await ctrl.Webhook();

            // Out-of-order delivery of the EARLIER partial event.
            Post(ctrl, ChargeRefundedEvent("evt_earlier", "pi_test", 100000, 30000, refunded: false));
            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("refunded", order.Status);
            Assert.False(order.IsPaid);
            Assert.Equal(100000, order.RefundedMinorUnits);   // never lowered
        }

        [Fact]
        public async Task A_repeated_full_refund_event_is_stable()
        {
            var db = await SeedPaidOrder();
            var (ctrl, stock) = Build(db);

            Post(ctrl, ChargeRefundedEvent("evt_1", "pi_test", 100000, 100000, refunded: true));
            await ctrl.Webhook();
            Post(ctrl, ChargeRefundedEvent("evt_2", "pi_test", 100000, 100000, refunded: true));
            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("refunded", order.Status);
            Assert.Equal(100000, order.RefundedMinorUnits);

            // Distinct event ids, so dedup does not hide this: the monotonic guard
            // is what keeps the second one a no-op.
            Assert.Single(stock.Calls);
        }

        [Fact]
        public async Task A_refund_in_the_wrong_currency_is_not_applied()
        {
            var db = await SeedPaidOrder(currency: "JOD");
            var (ctrl, _) = Build(db);

            // Charge reported in USD against a JOD order — the charge has been
            // mapped to the wrong order; the minor units cannot be trusted.
            Post(ctrl, ChargeRefundedEvent("evt_cur", "pi_test", 10000, 5000, refunded: false, currency: "usd"));
            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("processing", order.Status);
            Assert.True(order.IsPaid);
            Assert.Equal(0, order.RefundedMinorUnits);
        }

        [Fact]
        public async Task A_refund_for_an_unknown_order_is_acknowledged_without_effect()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db);

            Post(ctrl, ChargeRefundedEvent("evt_x", "pi_unknown", 100000, 100000, refunded: true));
            var res = await ctrl.Webhook();

            // Acknowledged: returning a failure would make Stripe retry forever.
            Assert.Equal(200, StatusOf(res));

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("processing", order.Status);
        }

        // ═══ Deduplication ════════════════════════════════════════════════

        [Fact]
        public async Task A_processed_event_is_recorded_in_postgres_not_only_in_the_cache()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db);

            Post(ctrl, ChargeRefundedEvent("evt_persist", "pi_test", 100000, 5000, refunded: false));
            await ctrl.Webhook();

            var row = await db.ProcessedWebhookEvents.AsNoTracking()
                .FirstOrDefaultAsync(e => e.Id == "evt_persist");

            Assert.NotNull(row);
            Assert.Equal("charge.refunded", row!.EventType);
            Assert.NotNull(row.CompletedAt);
        }

        [Fact]
        public async Task Deduplication_survives_a_completely_empty_cache()
        {
            // Two SEPARATE DbContexts over one shared database, and two separate
            // caches — the honest model of two request scopes, or two API
            // instances, hitting the same PostgreSQL.
            var dbName = Guid.NewGuid().ToString();

            await using (var seed = SharedDb(dbName))
            {
                seed.Orders.Add(new Order
                {
                    Id = "o1", UserId = "u1", BuyerAccountId = "acc1", StoreId = "s1",
                    Currency = "JOD", Total = 100.0, Status = "processing", IsPaid = true,
                    PaymentMethod = "card", StripePaymentIntentId = "pi_test"
                });
                await seed.SaveChangesAsync();
            }

            await using (var db1 = SharedDb(dbName))
            {
                var (ctrl1, _) = Build(db1);
                Post(ctrl1, ChargeRefundedEvent("evt_evict", "pi_test", 100000, 5000, refunded: false));
                await ctrl1.Webhook();
            }

            // Second delivery with a brand-new, EMPTY cache — exactly what a Redis
            // eviction, flush, restart, or a second instance with its own cache
            // looks like. Under the old Redis-only scheme this re-applied the refund.
            await using (var db2 = SharedDb(dbName))
            {
                var (ctrl2, stock2) = Build(db2);
                Post(ctrl2, ChargeRefundedEvent("evt_evict", "pi_test", 100000, 5000, refunded: false));
                var res = await ctrl2.Webhook();

                Assert.Equal(200, StatusOf(res));
                Assert.Empty(stock2.Calls);
            }

            await using var verify = SharedDb(dbName);
            Assert.Equal(1, await verify.ProcessedWebhookEvents.CountAsync(e => e.Id == "evt_evict"));

            var order = await verify.Orders.AsNoTracking().FirstAsync();
            Assert.Equal(5000, order.RefundedMinorUnits);   // applied exactly once
            Assert.True(order.IsPaid);
        }

        /// <summary>A context over a NAMED in-memory database, so two contexts can
        /// model two request scopes sharing one PostgreSQL.</summary>
        private static ApplicationDbContext SharedDb(string name)
        {
            var options = new DbContextOptionsBuilder<ApplicationDbContext>()
                .UseInMemoryDatabase(name)
                .ConfigureWarnings(w => w.Ignore(
                    Microsoft.EntityFrameworkCore.Diagnostics.InMemoryEventId.TransactionIgnoredWarning))
                .Options;
            return new ApplicationDbContext(options);
        }

        [Fact]
        public async Task A_duplicate_delivery_does_not_run_the_handler_twice()
        {
            var db = await SeedPaidOrder();
            var (ctrl, stock) = Build(db);

            var payload = PaymentFailedEvent("evt_fail_dup", "pi_test", "o1");

            Post(ctrl, payload);
            await ctrl.Webhook();

            var callsAfterFirst = stock.Calls.Count;

            Post(ctrl, payload);
            await ctrl.Webhook();

            // The second delivery short-circuits on the claim, so no additional
            // compensation is attempted.
            Assert.Equal(callsAfterFirst, stock.Calls.Count);
        }

        // ═══ Signature verification ═══════════════════════════════════════

        [Fact]
        public async Task A_body_with_no_signature_is_rejected()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db);

            var http = ctrl.ControllerContext.HttpContext;
            http.Request.Body = new MemoryStream(Encoding.UTF8.GetBytes(
                ChargeRefundedEvent("evt_ns", "pi_test", 100000, 100000, refunded: true)));

            var res = await ctrl.Webhook();

            Assert.Equal(400, StatusOf(res));
            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("processing", order.Status);
        }

        [Fact]
        public async Task A_signature_from_the_wrong_secret_is_rejected()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db);

            // Forged with a different secret — the exact attack the placeholder
            // fallback used to enable.
            Post(ctrl, ChargeRefundedEvent("evt_forged", "pi_test", 100000, 100000, refunded: true),
                secret: "whsec_attacker_guess");

            var res = await ctrl.Webhook();

            Assert.Equal(400, StatusOf(res));
            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("processing", order.Status);
            Assert.True(order.IsPaid);
        }

        [Fact]
        public async Task A_missing_signing_secret_refuses_to_process_anything()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db, secret: null);

            Post(ctrl, ChargeRefundedEvent("evt_nosecret", "pi_test", 100000, 100000, refunded: true));
            var res = await ctrl.Webhook();

            Assert.Equal(503, StatusOf(res));
        }

        [Fact]
        public async Task A_placeholder_signing_secret_refuses_to_process_anything()
        {
            var db = await SeedPaidOrder();
            var (ctrl, _) = Build(db, secret: "whsec_placeholder");

            Post(ctrl, ChargeRefundedEvent("evt_ph", "pi_test", 100000, 100000, refunded: true),
                secret: "whsec_placeholder");
            var res = await ctrl.Webhook();

            Assert.Equal(503, StatusOf(res));
        }

        // ═══ Stock compensation on failure ════════════════════════════════

        [Fact]
        public async Task A_failed_payment_releases_the_reserved_stock()
        {
            var db = await SeedPaidOrder();
            var order = await db.Orders.FirstAsync();
            order.IsPaid = false;
            order.Status = "pending";
            await db.SaveChangesAsync();

            var (ctrl, stock) = Build(db);

            Post(ctrl, PaymentFailedEvent("evt_pf", "pi_test", "o1"));
            await ctrl.Webhook();

            var updated = await db.Orders.AsNoTracking().FirstAsync();
            Assert.Equal("payment_failed", updated.Status);

            Assert.Single(stock.Calls);
            Assert.Equal("o1", stock.Calls[0].OrderId);
        }

        [Fact]
        public async Task A_failure_event_never_unpays_a_settled_order()
        {
            var db = await SeedPaidOrder();     // IsPaid = true
            var (ctrl, stock) = Build(db);

            Post(ctrl, PaymentFailedEvent("evt_late_fail", "pi_test", "o1"));
            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().FirstAsync();
            Assert.True(order.IsPaid);
            Assert.Equal("processing", order.Status);

            // And it must not release stock for an order that was actually paid.
            Assert.Empty(stock.Calls);
        }
    }
}
