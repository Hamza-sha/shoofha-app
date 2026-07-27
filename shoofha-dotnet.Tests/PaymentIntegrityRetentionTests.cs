using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Jobs;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Expiry for IdempotencyRecords and ProcessedWebhookEvents.
    ///
    /// WHY THIS MATTERS BEYOND DISK. An idempotency record stores the exact response
    /// an order-creation request produced: buyer display name, phone snapshot,
    /// delivery address, order contents. The REQUEST body was deliberately reduced
    /// to a hash so this table would not become a second copy of that data — and
    /// then the response was kept verbatim and forever, which put it back by another
    /// route. "We only store a hash" was true of one column and false of the row.
    ///
    /// The interesting cases are the ones where deleting is WRONG: an in-progress
    /// claim, and a webhook event still inside Stripe's retry window. Expiring
    /// either early is not a privacy improvement, it is a duplicate order or a
    /// double-applied refund.
    /// </summary>
    public class PaymentIntegrityRetentionTests
    {
        private static PaymentIntegrityRetentionJob Job(
            ApplicationDbContext db, Dictionary<string, string?>? settings = null)
        {
            var config = new ConfigurationBuilder()
                .AddInMemoryCollection(settings ?? new Dictionary<string, string?>())
                .Build();

            return new PaymentIntegrityRetentionJob(
                db, config, NullLogger<PaymentIntegrityRetentionJob>.Instance);
        }

        private static IdempotencyRecord Completed(
            string key, DateTime completedAt, string? body = """{"id":"o1"}""") => new()
            {
                AccountId = "acc1",
                Key = key,
                Endpoint = "POST api/v1/orders",
                RequestHash = new string('a', 64),
                Status = IdempotencyStatus.Completed,
                StatusCode = 201,
                ResponseBody = body,
                CreatedAt = completedAt,
                ClaimedAt = completedAt,
                CompletedAt = completedAt
            };

        private static IdempotencyRecord InProgress(string key, DateTime claimedAt) => new()
        {
            AccountId = "acc1",
            Key = key,
            Endpoint = "POST api/v1/orders",
            RequestHash = new string('b', 64),
            Status = IdempotencyStatus.InProgress,
            CreatedAt = claimedAt,
            ClaimedAt = claimedAt
        };

        // ── Response bodies expire first, and separately ──────────────────

        [Fact]
        public async Task An_old_response_body_is_dropped_but_the_record_survives()
        {
            await using var db = TestDb.New();
            db.IdempotencyRecords.Add(Completed("k1", DateTime.UtcNow.AddHours(-48)));
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.Equal(1, report.ResponseBodiesDropped);

            var record = await db.IdempotencyRecords.AsNoTracking().SingleAsync();

            // The row REMAINS: deleting it would let a late retry create a second
            // order. Only the personal data goes.
            Assert.Null(record.ResponseBody);
            Assert.True(record.ResponseTruncated);
            Assert.Equal(IdempotencyStatus.Completed, record.Status);
        }

        [Fact]
        public async Task A_dropped_body_does_not_leave_the_buyers_address_behind()
        {
            await using var db = TestDb.New();
            db.IdempotencyRecords.Add(Completed("k1", DateTime.UtcNow.AddHours(-48),
                body: """{"id":"o1","delivery_address":"Flat 4, 12 Rainbow St, Amman"}"""));
            await db.SaveChangesAsync();

            await Job(db).RunAsync();

            var record = await db.IdempotencyRecords.AsNoTracking().SingleAsync();

            Assert.Null(record.ResponseBody);
            Assert.DoesNotContain("Rainbow", record.RequestHash);
        }

        [Fact]
        public async Task A_recent_response_body_is_kept_so_a_retry_can_still_replay()
        {
            await using var db = TestDb.New();
            db.IdempotencyRecords.Add(Completed("k1", DateTime.UtcNow.AddMinutes(-5)));
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.Equal(0, report.ResponseBodiesDropped);
            Assert.NotNull((await db.IdempotencyRecords.AsNoTracking().SingleAsync()).ResponseBody);
        }

        // ── Records ───────────────────────────────────────────────────────

        [Fact]
        public async Task A_completed_record_past_the_window_is_deleted()
        {
            await using var db = TestDb.New();
            db.IdempotencyRecords.Add(Completed("k1", DateTime.UtcNow.AddDays(-30)));
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.Equal(1, report.IdempotencyRecordsDeleted);
            Assert.Equal(0, await db.IdempotencyRecords.CountAsync());
        }

        [Fact]
        public async Task An_in_progress_claim_is_never_deleted_by_age()
        {
            // A claim whose outcome nobody established. Deleting it would let a
            // retry run the action again — a second order, a second stock
            // decrement. That is the lease's business, not retention's.
            await using var db = TestDb.New();
            db.IdempotencyRecords.Add(InProgress("k1", DateTime.UtcNow.AddDays(-90)));
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.Equal(0, report.IdempotencyRecordsDeleted);
            Assert.Equal(1, await db.IdempotencyRecords.CountAsync());
        }

        // ── Webhook events ────────────────────────────────────────────────

        [Fact]
        public async Task A_completed_webhook_event_past_the_retry_window_is_deleted()
        {
            await using var db = TestDb.New();
            db.ProcessedWebhookEvents.Add(new ProcessedWebhookEvent
            {
                Id = "evt_old",
                EventType = "charge.refunded",
                ClaimedAt = DateTime.UtcNow.AddDays(-60),
                CompletedAt = DateTime.UtcNow.AddDays(-60)
            });
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.Equal(1, report.WebhookEventsDeleted);
            Assert.Equal(0, await db.ProcessedWebhookEvents.CountAsync());
        }

        [Fact]
        public async Task A_webhook_event_inside_the_retry_window_is_kept()
        {
            // Forgetting one of these early is not a privacy improvement, it is a
            // double-applied refund: the redelivery would look new.
            await using var db = TestDb.New();
            db.ProcessedWebhookEvents.Add(new ProcessedWebhookEvent
            {
                Id = "evt_recent",
                EventType = "charge.refunded",
                ClaimedAt = DateTime.UtcNow.AddDays(-2),
                CompletedAt = DateTime.UtcNow.AddDays(-2)
            });
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.Equal(0, report.WebhookEventsDeleted);
            Assert.Equal(1, await db.ProcessedWebhookEvents.CountAsync());
        }

        [Fact]
        public async Task An_incomplete_webhook_claim_is_never_deleted_by_age()
        {
            // This row is the record of an event that was never processed. Deleting
            // it by age would silently discard the only evidence that something was
            // lost.
            await using var db = TestDb.New();
            db.ProcessedWebhookEvents.Add(new ProcessedWebhookEvent
            {
                Id = "evt_stuck",
                EventType = "payment_intent.succeeded",
                ClaimedAt = DateTime.UtcNow.AddDays(-90),
                CompletedAt = null
            });
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.Equal(0, report.WebhookEventsDeleted);
            Assert.Equal(1, await db.ProcessedWebhookEvents.CountAsync());
        }

        // ── Operational properties ────────────────────────────────────────

        [Fact]
        public async Task A_dry_run_reports_without_mutating()
        {
            await using var db = TestDb.New();
            db.IdempotencyRecords.Add(Completed("k1", DateTime.UtcNow.AddDays(-30)));
            db.ProcessedWebhookEvents.Add(new ProcessedWebhookEvent
            {
                Id = "evt_old", EventType = "charge.refunded",
                ClaimedAt = DateTime.UtcNow.AddDays(-60),
                CompletedAt = DateTime.UtcNow.AddDays(-60)
            });
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync(dryRunOverride: true);

            Assert.True(report.DryRun);
            Assert.True(report.TotalMutations > 0);

            Assert.Equal(1, await db.IdempotencyRecords.CountAsync());
            Assert.Equal(1, await db.ProcessedWebhookEvents.CountAsync());
        }

        [Fact]
        public async Task A_second_run_mutates_nothing()
        {
            await using var db = TestDb.New();
            db.IdempotencyRecords.Add(Completed("k1", DateTime.UtcNow.AddDays(-30)));
            await db.SaveChangesAsync();

            await Job(db).RunAsync();
            var second = await Job(db).RunAsync();

            Assert.Equal(0, second.TotalMutations);
        }

        [Fact]
        public async Task The_windows_are_configurable()
        {
            await using var db = TestDb.New();
            db.IdempotencyRecords.Add(Completed("k1", DateTime.UtcNow.AddHours(-2)));
            await db.SaveChangesAsync();

            // Not expired under the default 24h body window.
            Assert.Equal(0, (await Job(db).RunAsync()).ResponseBodiesDropped);

            var aggressive = Job(db, new Dictionary<string, string?>
            {
                ["Retention:Payments:ResponseBodyHours"] = "1"
            });

            Assert.Equal(1, (await aggressive.RunAsync()).ResponseBodiesDropped);
        }

        [Fact]
        public async Task Large_backlogs_are_processed_in_batches()
        {
            await using var db = TestDb.New();

            for (var i = 0; i < 25; i++)
                db.IdempotencyRecords.Add(Completed($"k{i}", DateTime.UtcNow.AddDays(-30)));
            await db.SaveChangesAsync();

            var report = await Job(db, new Dictionary<string, string?>
            {
                ["Retention:Payments:BatchSize"] = "10"
            }).RunAsync();

            // Batching is an operational property — no long transactions — not a
            // limit on how much a run may clear.
            Assert.Equal(25, report.IdempotencyRecordsDeleted);
            Assert.Equal(0, await db.IdempotencyRecords.CountAsync());
        }
    }
}
