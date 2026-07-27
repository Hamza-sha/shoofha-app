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
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Controllers;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Stripe webhook claim lifecycle, against a REAL RELATIONAL database.
    ///
    /// THE DEFECT THESE EXIST FOR. A claim row is written BEFORE the event is
    /// processed. The previous code treated the row's mere existence as proof the
    /// event had been handled, so a process that died after claiming and before
    /// finishing left a row that said "handled" about work that never happened.
    /// Every Stripe retry then matched that row and was discarded as a duplicate —
    /// permanently, silently, and the more reliably Stripe retried the more
    /// thoroughly the event was suppressed. A payment marked succeeded would never
    /// mark the order paid; a refund would never be applied.
    ///
    /// The in-memory provider cannot demonstrate the fix: it enforces no unique
    /// index and has no transactions, so the race and the constraint that resolves
    /// it are both absent. SQLite is a genuine relational engine and raises a real
    /// constraint violation on the losing insert.
    ///
    /// PostgreSQL is the deployment target and is NOT what runs here — no PostgreSQL
    /// instance and no container runtime are available in this environment.
    /// Confirming the same behaviour on PostgreSQL remains a release gate.
    /// </summary>
    public class StripeWebhookClaimRecoveryTests : IAsyncLifetime
    {
        private const string Secret = "whsec_localtestsecret_not_a_real_key";

        private string _dbPath = null!;
        private string _connectionString = null!;
        private SqliteConnection _keepAlive = null!;

        public async Task InitializeAsync()
        {
            _dbPath = Path.Combine(Path.GetTempPath(), $"shoofha-webhook-{Guid.NewGuid():N}.db");
            _connectionString = new SqliteConnectionStringBuilder
            {
                DataSource = _dbPath,
                Cache = SqliteCacheMode.Shared,
                Pooling = true
            }.ToString();

            _keepAlive = new SqliteConnection(_connectionString);
            await _keepAlive.OpenAsync();

            await using (var pragma = _keepAlive.CreateCommand())
            {
                pragma.CommandText = "PRAGMA journal_mode=WAL; PRAGMA busy_timeout=15000;";
                await pragma.ExecuteNonQueryAsync();
            }

            await using var db = Db();
            await db.Database.EnsureCreatedAsync();
        }

        public async Task DisposeAsync()
        {
            await _keepAlive.CloseAsync();
            await _keepAlive.DisposeAsync();
            SqliteConnection.ClearAllPools();
            try { File.Delete(_dbPath); } catch (IOException) { }
        }

        /// <summary>A NEW DbContext over the SAME database — the honest model of a
        /// second request scope, a second API instance, or a restarted process.</summary>
        private ApplicationDbContext Db() =>
            new(new DbContextOptionsBuilder<ApplicationDbContext>()
                .UseSqlite(_connectionString, o => o.CommandTimeout(15))
                .Options);

        private static IConfiguration Config(double leaseSeconds = 300) =>
            new ConfigurationBuilder()
                .AddInMemoryCollection(new Dictionary<string, string?>
                {
                    ["Stripe:WebhookSecret"] = Secret,
                    ["Stripe:WebhookClaimLeaseSeconds"] =
                        leaseSeconds.ToString(System.Globalization.CultureInfo.InvariantCulture)
                })
                .Build();

        private sealed class RecordingStock : IStockCompensationService
        {
            public readonly List<(string OrderId, string Reason)> Calls = new();

            public Task<StockCompensationOutcome> RestoreAsync(
                string orderId, string reason, CancellationToken ct = default)
            {
                Calls.Add((orderId, reason));
                return Task.FromResult(StockCompensationOutcome.Restored);
            }
        }

        /// <summary>A stock service that fails, to drive the handler-exception path.</summary>
        private sealed class ExplodingStock : IStockCompensationService
        {
            public bool Armed = true;
            public int Attempts;

            public Task<StockCompensationOutcome> RestoreAsync(
                string orderId, string reason, CancellationToken ct = default)
            {
                Attempts++;
                if (Armed) throw new InvalidOperationException("simulated downstream failure");
                return Task.FromResult(StockCompensationOutcome.Restored);
            }
        }

        private static (StripeWebhookController Ctrl, RecordingStock Stock) Build(
            ApplicationDbContext db, IRedisCacheService cache, double leaseSeconds = 300)
        {
            var stock = new RecordingStock();
            return (Controller(db, cache, stock, leaseSeconds), stock);
        }

        private static StripeWebhookController Controller(
            ApplicationDbContext db,
            IRedisCacheService cache,
            IStockCompensationService stock,
            double leaseSeconds = 300)
        {
            var ctrl = new StripeWebhookController(
                db, Config(leaseSeconds), cache, stock,
                NullLogger<StripeWebhookController>.Instance);

            ctrl.ControllerContext = new ControllerContext { HttpContext = new DefaultHttpContext() };
            return ctrl;
        }

        /// <summary>Signs a payload exactly as Stripe does: HMAC-SHA256 over
        /// "{timestamp}.{payload}", hex, in a `t=…,v1=…` header. No real Stripe key
        /// is used or needed — verification is symmetric HMAC.</summary>
        private static void Post(StripeWebhookController ctrl, string payload)
        {
            var timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
            using var hmac = new HMACSHA256(Encoding.UTF8.GetBytes(Secret));
            var signature = Convert.ToHexString(
                hmac.ComputeHash(Encoding.UTF8.GetBytes($"{timestamp}.{payload}"))).ToLowerInvariant();

            var http = ctrl.ControllerContext.HttpContext;
            http.Request.Body = new MemoryStream(Encoding.UTF8.GetBytes(payload));
            http.Request.Headers["Stripe-Signature"] = $"t={timestamp},v1={signature}";
        }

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

        private static string RefundEvent(
            string eventId, long amount, long amountRefunded, bool refunded) =>
            Envelope(eventId, "charge.refunded", $$"""
            {
              "id": "ch_test",
              "object": "charge",
              "amount": {{amount}},
              "amount_refunded": {{amountRefunded}},
              "refunded": {{(refunded ? "true" : "false")}},
              "currency": "jod",
              "payment_intent": "pi_test"
            }
            """);

        private static string SucceededEvent(string eventId) =>
            Envelope(eventId, "payment_intent.succeeded", """
            {
              "id": "pi_test",
              "object": "payment_intent",
              "amount": 100000,
              "currency": "jod",
              "metadata": { "order_id": "o1" }
            }
            """);

        private static string FailedEvent(string eventId) =>
            Envelope(eventId, "payment_intent.payment_failed", """
            {
              "id": "pi_test",
              "object": "payment_intent",
              "amount": 100000,
              "currency": "jod",
              "metadata": { "order_id": "o1" }
            }
            """);

        private static int StatusOf(IActionResult r) =>
            (r as StatusCodeResult)?.StatusCode ?? (r as ObjectResult)?.StatusCode ?? 200;

        private async Task SeedOrderAsync(bool isPaid = true, string status = "processing")
        {
            await using var db = Db();

            // SQLite enforces foreign keys, so the order's owner, store and product
            // have to exist. The in-memory provider enforced none of this, which is
            // part of why it could not stand in for the real thing.
            db.Users.Add(new User
            {
                Id = "u1", Name = "Buyer", Phone = "+962790000001",
                Email = "buyer@example.test", PasswordHash = "not-a-real-hash", Role = "user"
            });
            db.Accounts.Add(new Account
            {
                Id = "acc1", Username = "buyer", NormalizedUsername = "buyer",
                DisplayName = "Buyer", AccountType = "personal", Status = "active"
            });
            db.Stores.Add(new Store
            {
                Id = "s1", OwnerId = "u1", AccountId = "acc1",
                Name = "Store", Slug = "store", Category = "fashion"
            });
            db.Products.Add(new Product
            {
                Id = "p1", StoreId = "s1", Name = "Product", Category = "fashion",
                Price = 50.0, Stock = 10
            });

            db.Orders.Add(new Order
            {
                Id = "o1",
                UserId = "u1",
                BuyerAccountId = "acc1",
                StoreId = "s1",
                Currency = "JOD",
                Total = 100.0,
                Status = status,
                IsPaid = isPaid,
                PaymentMethod = "card",
                StripePaymentIntentId = "pi_test"
            });
            db.OrderItems.Add(new OrderItem
            {
                Id = "oi1", OrderId = "o1", ProductId = "p1",
                Quantity = 2, Price = 50.0, LineTotal = 100.0
            });
            await db.SaveChangesAsync();
        }

        /// <summary>Writes the row a crashed delivery leaves behind: claimed, never
        /// completed.</summary>
        private async Task SeedAbandonedClaimAsync(string eventId, TimeSpan age)
        {
            await using var db = Db();
            db.ProcessedWebhookEvents.Add(new ProcessedWebhookEvent
            {
                Id = eventId,
                EventType = "charge.refunded",
                ClaimedAt = DateTime.UtcNow - age,
                CompletedAt = null
            });
            await db.SaveChangesAsync();
        }

        // ═══ Completed events ═════════════════════════════════════════════

        [Fact]
        public async Task A_completed_event_is_acknowledged_without_reprocessing()
        {
            await SeedOrderAsync();
            var cache = new FakeRedisCache();

            await using (var db = Db())
            {
                var (ctrl, _) = Build(db, cache);
                Post(ctrl, RefundEvent("evt_done", 100000, 5000, refunded: false));
                Assert.Equal(200, StatusOf(await ctrl.Webhook()));
            }

            await using (var db = Db())
            {
                var (ctrl, stock) = Build(db, cache);
                Post(ctrl, RefundEvent("evt_done", 100000, 5000, refunded: false));

                // Duplicate-safe SUCCESS: the effect was applied, so telling Stripe
                // to retry would be wrong.
                Assert.Equal(200, StatusOf(await ctrl.Webhook()));
                Assert.Empty(stock.Calls);
            }

            await using var verify = Db();
            var order = await verify.Orders.AsNoTracking().SingleAsync();
            Assert.Equal(5000, order.RefundedMinorUnits);   // applied exactly once
        }

        [Fact]
        public async Task A_payment_success_retry_does_not_pay_the_order_twice()
        {
            await SeedOrderAsync(isPaid: false, status: "pending");
            var cache = new FakeRedisCache();

            await using (var db = Db())
            {
                var (ctrl, _) = Build(db, cache);
                Post(ctrl, SucceededEvent("evt_ok"));
                Assert.Equal(200, StatusOf(await ctrl.Webhook()));
            }

            await using (var db = Db())
            {
                var (ctrl, _) = Build(db, cache);
                Post(ctrl, SucceededEvent("evt_ok"));
                Assert.Equal(200, StatusOf(await ctrl.Webhook()));
            }

            await using var verify = Db();
            var order = await verify.Orders.AsNoTracking().SingleAsync();
            Assert.True(order.IsPaid);
            Assert.Equal("processing", order.Status);

            Assert.Equal(1, await verify.ProcessedWebhookEvents.CountAsync(e => e.Id == "evt_ok"));
        }

        [Fact]
        public async Task A_partial_refund_retry_applies_the_refund_once()
        {
            await SeedOrderAsync();
            var cache = new FakeRedisCache();

            for (var delivery = 0; delivery < 3; delivery++)
            {
                await using var db = Db();
                var (ctrl, _) = Build(db, cache);
                Post(ctrl, RefundEvent("evt_partial", 100000, 5000, refunded: false));
                Assert.Equal(200, StatusOf(await ctrl.Webhook()));
            }

            await using var verify = Db();
            var order = await verify.Orders.AsNoTracking().SingleAsync();

            Assert.Equal("partially_refunded", order.Status);
            Assert.Equal(5000, order.RefundedMinorUnits);
            Assert.True(order.IsPaid);              // 95 JOD is still captured
        }

        // ═══ Active claims ════════════════════════════════════════════════

        [Fact]
        public async Task An_unexpired_claim_held_by_another_delivery_asks_for_a_retry()
        {
            await SeedOrderAsync();

            // A delivery claimed this two seconds ago and is still working on it.
            await SeedAbandonedClaimAsync("evt_busy", TimeSpan.FromSeconds(2));

            await using var db = Db();
            var (ctrl, stock) = Build(db, new FakeRedisCache(), leaseSeconds: 300);
            Post(ctrl, RefundEvent("evt_busy", 100000, 5000, refunded: false));

            var result = await ctrl.Webhook();

            // NOT 200. Acknowledging would be a lie with consequences: if the other
            // delivery then fails and releases its claim, nobody retries.
            Assert.Equal(409, StatusOf(result));
            Assert.Empty(stock.Calls);

            var order = await db.Orders.AsNoTracking().SingleAsync();
            Assert.Equal(0, order.RefundedMinorUnits);
        }

        [Fact]
        public async Task A_concurrent_duplicate_delivery_is_admitted_only_once()
        {
            await SeedOrderAsync();

            // Two contexts over the same database race the same event. The unique
            // primary key decides, not application timing.
            await using var db1 = Db();
            await using var db2 = Db();

            var (ctrl1, stock1) = Build(db1, new FakeRedisCache());
            var (ctrl2, stock2) = Build(db2, new FakeRedisCache());

            Post(ctrl1, RefundEvent("evt_race", 100000, 5000, refunded: false));
            Post(ctrl2, RefundEvent("evt_race", 100000, 5000, refunded: false));

            var results = await Task.WhenAll(ctrl1.Webhook(), ctrl2.Webhook());
            var statuses = results.Select(StatusOf).OrderBy(s => s).ToList();

            // One processes it; the other is refused as an active claim or a
            // completed duplicate — never a second application.
            Assert.Contains(200, statuses);

            await using var verify = Db();
            var order = await verify.Orders.AsNoTracking().SingleAsync();
            Assert.Equal(5000, order.RefundedMinorUnits);
            Assert.Equal(1, await verify.ProcessedWebhookEvents.CountAsync(e => e.Id == "evt_race"));
        }

        // ═══ Abandoned claims ═════════════════════════════════════════════

        [Fact]
        public async Task A_claim_abandoned_before_processing_is_recovered_not_lost_forever()
        {
            await SeedOrderAsync();

            // THE REGRESSION TEST. This is the exact residue of a process that died
            // between claiming an event and processing it. Under the previous code
            // every Stripe retry matched this row and was discarded as a duplicate,
            // so the refund was never applied — permanently.
            await SeedAbandonedClaimAsync("evt_crash", TimeSpan.FromMinutes(30));

            await using var db = Db();
            var (ctrl, _) = Build(db, new FakeRedisCache(), leaseSeconds: 300);
            Post(ctrl, RefundEvent("evt_crash", 100000, 5000, refunded: false));

            Assert.Equal(200, StatusOf(await ctrl.Webhook()));

            var order = await db.Orders.AsNoTracking().SingleAsync();
            Assert.Equal(5000, order.RefundedMinorUnits);
            Assert.Equal("partially_refunded", order.Status);

            var row = await db.ProcessedWebhookEvents.AsNoTracking()
                .SingleAsync(e => e.Id == "evt_crash");
            Assert.NotNull(row.CompletedAt);
        }

        [Fact]
        public async Task A_restarted_process_recovers_its_own_abandoned_claim()
        {
            await SeedOrderAsync(isPaid: false, status: "pending");

            // The claim survives the restart — that is the point of storing it — but
            // it must not survive as a tombstone that suppresses the event.
            await using (var dying = Db())
            {
                dying.ProcessedWebhookEvents.Add(new ProcessedWebhookEvent
                {
                    Id = "evt_restart",
                    EventType = "payment_intent.succeeded",
                    ClaimedAt = DateTime.UtcNow - TimeSpan.FromHours(1)
                });
                await dying.SaveChangesAsync();
            }

            await using var restarted = Db();
            var (ctrl, _) = Build(restarted, new FakeRedisCache(), leaseSeconds: 300);
            Post(ctrl, SucceededEvent("evt_restart"));

            Assert.Equal(200, StatusOf(await ctrl.Webhook()));

            var order = await restarted.Orders.AsNoTracking().SingleAsync();
            Assert.True(order.IsPaid);
        }

        [Fact]
        public async Task Reacquisition_refreshes_the_lease_so_two_recoverers_do_not_both_process()
        {
            await SeedOrderAsync();
            await SeedAbandonedClaimAsync("evt_two_recoverers", TimeSpan.FromMinutes(30));

            await using var db1 = Db();
            await using var db2 = Db();

            var (ctrl1, _) = Build(db1, new FakeRedisCache(), leaseSeconds: 300);
            var (ctrl2, _) = Build(db2, new FakeRedisCache(), leaseSeconds: 300);

            Post(ctrl1, RefundEvent("evt_two_recoverers", 100000, 5000, refunded: false));
            Post(ctrl2, RefundEvent("evt_two_recoverers", 100000, 5000, refunded: false));

            await Task.WhenAll(ctrl1.Webhook(), ctrl2.Webhook());

            await using var verify = Db();
            var order = await verify.Orders.AsNoTracking().SingleAsync();

            // Whoever won, the refund is applied exactly once. The claim token is a
            // concurrency token, so only one conditional UPDATE can match.
            Assert.Equal(5000, order.RefundedMinorUnits);
        }

        // ═══ Handler failure ══════════════════════════════════════════════

        [Fact]
        public async Task A_handler_exception_releases_the_claim_so_the_stripe_retry_succeeds()
        {
            await SeedOrderAsync(isPaid: false, status: "pending");

            var stock = new ExplodingStock();

            await using (var db = Db())
            {
                var ctrl = Controller(db, new FakeRedisCache(), stock);
                Post(ctrl, FailedEvent("evt_boom"));

                Assert.Equal(500, StatusOf(await ctrl.Webhook()));
            }

            // The claim must be gone, or the retry below would be mistaken for a
            // duplicate and the event silently dropped.
            await using (var check = Db())
                Assert.Equal(0, await check.ProcessedWebhookEvents.CountAsync(e => e.Id == "evt_boom"));

            stock.Armed = false;

            await using (var db = Db())
            {
                var ctrl = Controller(db, new FakeRedisCache(), stock);
                Post(ctrl, FailedEvent("evt_boom"));

                Assert.Equal(200, StatusOf(await ctrl.Webhook()));
            }

            await using var verify = Db();
            var order = await verify.Orders.AsNoTracking().SingleAsync();
            Assert.Equal("payment_failed", order.Status);
            Assert.Equal(2, stock.Attempts);
        }

        [Fact]
        public async Task A_failed_delivery_never_marks_the_event_completed()
        {
            await SeedOrderAsync(isPaid: false, status: "pending");

            await using var db = Db();
            var ctrl = Controller(db, new FakeRedisCache(), new ExplodingStock());
            Post(ctrl, FailedEvent("evt_incomplete"));

            await ctrl.Webhook();

            // An unprocessed event must never be recorded as handled.
            var completed = await db.ProcessedWebhookEvents.AsNoTracking()
                .CountAsync(e => e.Id == "evt_incomplete" && e.CompletedAt != null);

            Assert.Equal(0, completed);
        }

        // ═══ Transaction boundaries ═══════════════════════════════════════

        /// <summary>Writes to the database (as the real compensation service does)
        /// and then fails, so a rollback has something to undo.</summary>
        private sealed class WritingThenFailingStock : IStockCompensationService
        {
            private readonly ApplicationDbContext _db;
            public WritingThenFailingStock(ApplicationDbContext db) => _db = db;

            public async Task<StockCompensationOutcome> RestoreAsync(
                string orderId, string reason, CancellationToken ct = default)
            {
                var product = await _db.Products.FirstAsync(p => p.Id == "p1", ct);
                product.Stock += 2;
                await _db.SaveChangesAsync(ct);

                throw new InvalidOperationException("failed after writing");
            }
        }

        [Fact]
        public async Task A_failure_after_the_restock_rolls_back_the_order_change_too()
        {
            await SeedOrderAsync(isPaid: false, status: "pending");

            await using (var db = Db())
            {
                var ctrl = Controller(db, new FakeRedisCache(), new WritingThenFailingStock(db));
                Post(ctrl, FailedEvent("evt_atomic"));

                Assert.Equal(500, StatusOf(await ctrl.Webhook()));
            }

            await using var verify = Db();

            // NEITHER change survives. Separate commits would have left the stock
            // credited back for an order still marked pending, or the order marked
            // failed with its stock still held — a half-applied event that no retry
            // can reason about.
            var order = await verify.Orders.AsNoTracking().SingleAsync();
            var product = await verify.Products.AsNoTracking().SingleAsync();

            Assert.Equal("pending", order.Status);
            Assert.Equal(10, product.Stock);
        }

        [Fact]
        public async Task The_status_change_and_the_restock_commit_together()
        {
            await SeedOrderAsync(isPaid: false, status: "pending");

            await using (var db = Db())
            {
                // The REAL compensation service, so this exercises the ambient
                // transaction it joins rather than a stand-in.
                var stock = new StockCompensationService(
                    db, NullLogger<StockCompensationService>.Instance);

                var ctrl = Controller(db, new FakeRedisCache(), stock);
                Post(ctrl, FailedEvent("evt_both"));

                Assert.Equal(200, StatusOf(await ctrl.Webhook()));
            }

            await using var verify = Db();
            var order = await verify.Orders.AsNoTracking().SingleAsync();
            var product = await verify.Products.AsNoTracking().SingleAsync();

            Assert.Equal("payment_failed", order.Status);
            Assert.NotNull(order.StockRestoredAt);
            Assert.Equal(12, product.Stock);       // the two reserved units are back
        }

        // ═══ Partial refunds on unusual states ════════════════════════════

        [Fact]
        public async Task A_partial_refund_does_not_promote_an_unpaid_order_to_paid()
        {
            // The first version of this handler cleared IsPaid for every refund; the
            // fix for that set it to TRUE, which overshoots. "Some money came back"
            // is not evidence about how much went in — an order whose success event
            // never arrived, or was rejected on an amount mismatch, must not be
            // promoted to paid by a refund event.
            await SeedOrderAsync(isPaid: false, status: "pending");

            await using var db = Db();
            var (ctrl, _) = Build(db, new FakeRedisCache());
            Post(ctrl, RefundEvent("evt_unpaid_partial", 100000, 5000, refunded: false));

            Assert.Equal(200, StatusOf(await ctrl.Webhook()));

            var order = await db.Orders.AsNoTracking().SingleAsync();
            Assert.False(order.IsPaid);
            Assert.Equal("partially_refunded", order.Status);
            Assert.Equal(5000, order.RefundedMinorUnits);   // the fact it does carry
        }

        [Fact]
        public async Task A_partial_refund_keeps_a_genuinely_paid_order_paid()
        {
            // The other half of the same rule: prior payment truth is PRESERVED, not
            // overwritten in either direction.
            await SeedOrderAsync(isPaid: true, status: "processing");

            await using var db = Db();
            var (ctrl, _) = Build(db, new FakeRedisCache());
            Post(ctrl, RefundEvent("evt_paid_partial", 100000, 5000, refunded: false));

            await ctrl.Webhook();

            var order = await db.Orders.AsNoTracking().SingleAsync();
            Assert.True(order.IsPaid);          // 95 JOD is still captured
            Assert.Equal("partially_refunded", order.Status);
        }

        [Fact]
        public async Task A_late_partial_refund_after_a_full_one_does_not_resurrect_payment()
        {
            await SeedOrderAsync(isPaid: true, status: "processing");
            var cache = new FakeRedisCache();

            await using (var db = Db())
            {
                var (ctrl, _) = Build(db, cache);
                Post(ctrl, RefundEvent("evt_full", 100000, 100000, refunded: true));
                await ctrl.Webhook();
            }

            // A smaller, out-of-order event arrives afterwards.
            await using (var db = Db())
            {
                var (ctrl, _) = Build(db, cache);
                Post(ctrl, RefundEvent("evt_late_small", 100000, 5000, refunded: false));
                await ctrl.Webhook();
            }

            await using var verify = Db();
            var order = await verify.Orders.AsNoTracking().SingleAsync();

            Assert.Equal("refunded", order.Status);
            Assert.False(order.IsPaid);
            Assert.Equal(100000, order.RefundedMinorUnits);   // monotonic
        }

        [Fact]
        public async Task A_partial_refund_on_a_cod_order_leaves_it_unpaid()
        {
            await SeedOrderAsync(isPaid: false, status: "pending");

            await using (var db = Db())
            {
                var order = await db.Orders.SingleAsync();
                order.PaymentMethod = "cod";
                await db.SaveChangesAsync();
            }

            await using var work = Db();
            var (ctrl, _) = Build(work, new FakeRedisCache());
            Post(ctrl, RefundEvent("evt_cod", 100000, 5000, refunded: false));

            await ctrl.Webhook();

            var refreshed = await work.Orders.AsNoTracking().SingleAsync();
            Assert.False(refreshed.IsPaid);
        }

        // ═══ The storage guarantee ════════════════════════════════════════

        [Fact]
        public async Task The_event_id_primary_key_is_enforced_by_the_database()
        {
            // The claim protocol is only as good as this. EF's in-memory provider
            // enforces no such constraint, so a suite built on it would pass while
            // the production guarantee was absent.
            await using (var db = Db())
            {
                db.ProcessedWebhookEvents.Add(new ProcessedWebhookEvent
                {
                    Id = "evt_unique", EventType = "charge.refunded"
                });
                await db.SaveChangesAsync();
            }

            await using (var db = Db())
            {
                db.ProcessedWebhookEvents.Add(new ProcessedWebhookEvent
                {
                    Id = "evt_unique", EventType = "charge.refunded"
                });

                await Assert.ThrowsAsync<DbUpdateException>(() => db.SaveChangesAsync());
            }

            await using var verify = Db();
            Assert.Equal(1, await verify.ProcessedWebhookEvents.CountAsync(e => e.Id == "evt_unique"));
        }

        [Fact]
        public async Task Deduplication_survives_a_completely_empty_cache()
        {
            await SeedOrderAsync();

            await using (var db = Db())
            {
                var (ctrl, _) = Build(db, new FakeRedisCache());
                Post(ctrl, RefundEvent("evt_evict", 100000, 5000, refunded: false));
                await ctrl.Webhook();
            }

            // A brand-new, EMPTY cache — exactly what a Redis eviction, flush,
            // restart, or a second instance with its own cache looks like. Under the
            // old Redis-only scheme this re-applied the refund.
            await using (var db = Db())
            {
                var (ctrl, stock) = Build(db, new FakeRedisCache());
                Post(ctrl, RefundEvent("evt_evict", 100000, 5000, refunded: false));

                Assert.Equal(200, StatusOf(await ctrl.Webhook()));
                Assert.Empty(stock.Calls);
            }

            await using var verify = Db();
            var order = await verify.Orders.AsNoTracking().SingleAsync();
            Assert.Equal(5000, order.RefundedMinorUnits);
        }
    }
}
