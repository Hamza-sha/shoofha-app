using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Jobs
{
    public sealed record PaymentIntegrityRetentionReport(
        bool DryRun,
        int ResponseBodiesDropped,
        int IdempotencyRecordsDeleted,
        int WebhookEventsDeleted)
    {
        public int TotalMutations =>
            ResponseBodiesDropped + IdempotencyRecordsDeleted + WebhookEventsDeleted;
    }

    /// <summary>
    /// Expiry for the two tables the payment-integrity mechanisms write to.
    ///
    /// WHY THESE NEED A POLICY AT ALL. Both grow without bound, and one of them
    /// grows with COPIES OF RESPONSE BODIES. An idempotency record stores the exact
    /// response an order-creation request produced, which contains the buyer's
    /// display name, phone snapshot, delivery address and the contents of their
    /// order. The request body was deliberately reduced to a hash for exactly that
    /// reason — keeping the response verbatim, forever, put the same personal data
    /// back in the same table by another route. "We only store a hash" was true of
    /// one column and false of the row.
    ///
    /// Three windows, because the data stops being useful at three different times:
    ///
    ///  * RESPONSE BODY — useful only while a client might still retry. Dropped
    ///    first, and separately, because it is the sensitive part. The record
    ///    SURVIVES the drop and still prevents re-execution; it simply can no
    ///    longer pretend to be the original response, and the replay path says so
    ///    rather than inventing one.
    ///  * IDEMPOTENCY RECORD — the whole row, once no client could plausibly retry.
    ///  * WEBHOOK EVENT — only after Stripe's retry window has closed. Deleting one
    ///    of these early is not a privacy improvement, it is a correctness
    ///    regression: a redelivery would look new and the effect would be applied
    ///    twice.
    ///
    /// INCOMPLETE CLAIMS ARE NEVER DELETED BY AGE ALONE. An idempotency claim still
    /// in progress, or a webhook event claimed but not completed, represents work
    /// whose outcome nobody has established. Removing it would make a retry execute
    /// again. Those rows are left for the lease logic to resolve and are reported so
    /// they are visible rather than silently accumulating.
    ///
    /// Small batches, one SaveChanges per batch: no long transactions, safe to
    /// retry, and a second run mutates nothing. Reports carry COUNTS only, never
    /// bodies.
    /// </summary>
    public class PaymentIntegrityRetentionJob
    {
        private readonly ApplicationDbContext _db;
        private readonly IConfiguration _config;
        private readonly ILogger<PaymentIntegrityRetentionJob> _logger;

        public PaymentIntegrityRetentionJob(
            ApplicationDbContext db,
            IConfiguration config,
            ILogger<PaymentIntegrityRetentionJob> logger)
        {
            _db = db;
            _config = config;
            _logger = logger;
        }

        /// <summary>
        /// How long a stored response stays replayable. A client that has not
        /// retried within a day has moved on; the order is visible through the
        /// ordinary order endpoints either way.
        /// </summary>
        public const int DefaultResponseBodyHours = 24;

        /// <summary>How long the record itself is kept. Comfortably beyond any
        /// client retry, short enough that the table does not become an archive.</summary>
        public const int DefaultRecordDays = 7;

        /// <summary>
        /// How long a processed Stripe event is remembered. Stripe retries a failed
        /// delivery for up to three days; 30 gives a wide margin, because the cost
        /// of forgetting too early is a double-applied refund and the cost of
        /// forgetting too late is a few kilobytes.
        /// </summary>
        public const int DefaultWebhookEventDays = 30;

        /// <summary>Hangfire entry point (daily).</summary>
        public async Task RunScheduledAsync()
        {
            var report = await RunAsync();

            _logger.LogInformation(
                "payment_integrity_retention dry_run={DryRun} response_bodies_dropped={Bodies} " +
                "idempotency_records_deleted={Records} webhook_events_deleted={Events}",
                report.DryRun, report.ResponseBodiesDropped,
                report.IdempotencyRecordsDeleted, report.WebhookEventsDeleted);
        }

        public async Task<PaymentIntegrityRetentionReport> RunAsync(
            bool? dryRunOverride = null, CancellationToken ct = default)
        {
            var dryRun = dryRunOverride ?? _config.GetValue("Retention:Payments:DryRun", false);
            var batchSize = Math.Clamp(_config.GetValue("Retention:Payments:BatchSize", 500), 10, 5000);
            var now = DateTime.UtcNow;

            var bodyCutoff = now.AddHours(-_config.GetValue(
                "Retention:Payments:ResponseBodyHours", DefaultResponseBodyHours));

            var recordCutoff = now.AddDays(-_config.GetValue(
                "Retention:Payments:IdempotencyRecordDays", DefaultRecordDays));

            var eventCutoff = now.AddDays(-_config.GetValue(
                "Retention:Payments:WebhookEventDays", DefaultWebhookEventDays));

            var bodiesDropped = await DropResponseBodiesAsync(bodyCutoff, batchSize, dryRun, ct);
            var recordsDeleted = await DeleteIdempotencyRecordsAsync(recordCutoff, batchSize, dryRun, ct);
            var eventsDeleted = await DeleteWebhookEventsAsync(eventCutoff, batchSize, dryRun, ct);

            return new PaymentIntegrityRetentionReport(
                dryRun, bodiesDropped, recordsDeleted, eventsDeleted);
        }

        /// <summary>
        /// Drops the stored response while KEEPING the record.
        ///
        /// This is the important distinction. Deleting the row would let a late
        /// retry re-execute the action and create a second order; keeping the body
        /// forever retains the buyer's address and order contents indefinitely.
        /// Emptying the body does neither: the key stays claimed, and the replay
        /// path answers IDEMPOTENCY_RESPONSE_UNAVAILABLE instead of fabricating a
        /// response it no longer has.
        /// </summary>
        private async Task<int> DropResponseBodiesAsync(
            DateTime cutoff, int batchSize, bool dryRun, CancellationToken ct)
        {
            var total = 0;

            while (true)
            {
                var batch = await _db.IdempotencyRecords
                    .Where(r => r.CompletedAt != null &&
                                r.CompletedAt < cutoff &&
                                r.ResponseBody != null)
                    .Take(batchSize)
                    .ToListAsync(ct);

                if (batch.Count == 0) return total;

                total += batch.Count;
                if (dryRun) return total;

                foreach (var record in batch)
                {
                    record.ResponseBody = null;

                    // Truncated is the honest flag for "there is no body to replay",
                    // whatever the reason. The replay path already refuses on it.
                    record.ResponseTruncated = true;
                }

                await _db.SaveChangesAsync(ct);

                if (batch.Count < batchSize) return total;
            }
        }

        /// <summary>
        /// Deletes completed records past the record window.
        ///
        /// Only COMPLETED ones. An in-progress claim describes work whose outcome
        /// nobody has established; deleting it would let a retry run the action
        /// again. Those are the lease's business, not retention's.
        /// </summary>
        private async Task<int> DeleteIdempotencyRecordsAsync(
            DateTime cutoff, int batchSize, bool dryRun, CancellationToken ct)
        {
            var total = 0;

            while (true)
            {
                var batch = await _db.IdempotencyRecords
                    .Where(r => r.Status == IdempotencyStatus.Completed &&
                                r.CompletedAt != null &&
                                r.CompletedAt < cutoff)
                    .Take(batchSize)
                    .ToListAsync(ct);

                if (batch.Count == 0) return total;

                total += batch.Count;
                if (dryRun) return total;

                _db.IdempotencyRecords.RemoveRange(batch);
                await _db.SaveChangesAsync(ct);

                if (batch.Count < batchSize) return total;
            }
        }

        /// <summary>
        /// Deletes completed webhook events past Stripe's retry window.
        ///
        /// Only COMPLETED ones, and for a sharper reason than above: an incomplete
        /// claim is the record of an event that was never processed. Deleting it by
        /// age would silently discard the only evidence that something was lost.
        /// </summary>
        private async Task<int> DeleteWebhookEventsAsync(
            DateTime cutoff, int batchSize, bool dryRun, CancellationToken ct)
        {
            var total = 0;

            while (true)
            {
                var batch = await _db.ProcessedWebhookEvents
                    .Where(e => e.CompletedAt != null && e.CompletedAt < cutoff)
                    .Take(batchSize)
                    .ToListAsync(ct);

                if (batch.Count == 0) return total;

                total += batch.Count;
                if (dryRun) return total;

                _db.ProcessedWebhookEvents.RemoveRange(batch);
                await _db.SaveChangesAsync(ct);

                if (batch.Count < batchSize) return total;
            }
        }
    }
}
