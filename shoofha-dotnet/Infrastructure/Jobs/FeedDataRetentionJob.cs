using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Jobs
{
    public sealed record RetentionReport(
        bool DryRun,
        int EventsDeleted,
        int RequestLogsDeleted,
        int AssignmentsDeleted,
        int DeletedAccountFeedbackRemoved,
        int DeletedAccountEventsAnonymized,
        int DeletedAccountsProcessed)
    {
        public int TotalMutations =>
            EventsDeleted + RequestLogsDeleted + AssignmentsDeleted
            + DeletedAccountFeedbackRemoved + DeletedAccountEventsAnonymized;
    }

    /// <summary>
    /// PRIVACY_AND_RETENTION enforcement (SD2A — implementation, not policy):
    ///  • FeedInteractionEvents older than Retention:Feed:EventsDays (180) → deleted
    ///  • FeedRequestLogs older than Retention:Feed:RequestLogsDays (90) → deleted
    ///  • ExperimentAssignments of DISABLED experiments older than
    ///    Retention:Feed:AssignmentsDays (90) → deleted
    ///  • deleted Accounts → their feedback/assignments/request-logs removed and
    ///    their events tombstoned (AccountId/UserId → "deleted") so aggregates
    ///    survive but re-attribution is impossible.
    /// Small batches (Retention:Feed:BatchSize, default 500), one SaveChanges per
    /// batch — no long transactions, safe to retry, idempotent (second run
    /// mutates nothing). Retention:Feed:DryRun=true (or RunAsync(true)) reports
    /// counts without mutating. Reports carry COUNTS only, never event bodies.
    /// </summary>
    public class FeedDataRetentionJob
    {
        public const string TombstoneId = "deleted";

        private readonly ApplicationDbContext _db;
        private readonly IConfiguration _config;
        private readonly ILogger<FeedDataRetentionJob> _logger;

        public FeedDataRetentionJob(
            ApplicationDbContext db, IConfiguration config, ILogger<FeedDataRetentionJob> logger)
        {
            _db = db;
            _config = config;
            _logger = logger;
        }

        /// <summary>Hangfire entry point (daily). Uses configured dry-run mode.</summary>
        public async Task RunScheduledAsync()
        {
            var report = await RunAsync();
            _logger.LogInformation(
                "feed_retention dry_run={DryRun} events_deleted={Events} request_logs_deleted={Logs} " +
                "assignments_deleted={Assignments} deleted_account_feedback={Feedback} " +
                "deleted_account_events_anonymized={Anonymized} deleted_accounts={Accounts}",
                report.DryRun, report.EventsDeleted, report.RequestLogsDeleted, report.AssignmentsDeleted,
                report.DeletedAccountFeedbackRemoved, report.DeletedAccountEventsAnonymized,
                report.DeletedAccountsProcessed);
        }

        public async Task<RetentionReport> RunAsync(bool? dryRunOverride = null, CancellationToken ct = default)
        {
            var dryRun = dryRunOverride ?? _config.GetValue("Retention:Feed:DryRun", false);
            var batchSize = Math.Clamp(_config.GetValue("Retention:Feed:BatchSize", 500), 10, 5000);
            var now = DateTime.UtcNow;

            var eventsCutoff = now.AddDays(-_config.GetValue("Retention:Feed:EventsDays", 180));
            var logsCutoff = now.AddDays(-_config.GetValue("Retention:Feed:RequestLogsDays", 90));
            var assignmentsCutoff = now.AddDays(-_config.GetValue("Retention:Feed:AssignmentsDays", 90));

            var eventsDeleted = await DeleteBatchedAsync(
                () => _db.FeedInteractionEvents.Where(e => e.ServerReceivedAt < eventsCutoff),
                e => _db.FeedInteractionEvents.RemoveRange(e),
                batchSize, dryRun, ct);

            var logsDeleted = await DeleteBatchedAsync(
                () => _db.FeedRequestLogs.Where(l => l.CreatedAt < logsCutoff),
                l => _db.FeedRequestLogs.RemoveRange(l),
                batchSize, dryRun, ct);

            // "Expired" assignment = experiment no longer enabled in config AND old.
            var enabledKeys = await _db.ExperimentAssignments.AsNoTracking()
                .Select(a => a.ExperimentKey).Distinct().ToListAsync(ct);
            var disabledKeys = enabledKeys
                .Where(k => !_config.GetValue($"Experiments:{k}:Enabled", false))
                .ToList();
            var assignmentsDeleted = await DeleteBatchedAsync(
                () => _db.ExperimentAssignments.Where(a =>
                    disabledKeys.Contains(a.ExperimentKey) && a.AssignedAt < assignmentsCutoff),
                a => _db.ExperimentAssignments.RemoveRange(a),
                batchSize, dryRun, ct);

            // Deleted accounts: purge preference/experiment data, tombstone events.
            var deletedAccountIds = await _db.Accounts.AsNoTracking()
                .Where(a => a.Status == "deleted")
                .Select(a => a.Id)
                .ToListAsync(ct);

            var feedbackRemoved = 0;
            var eventsAnonymized = 0;
            if (deletedAccountIds.Count > 0)
            {
                feedbackRemoved += await DeleteBatchedAsync(
                    () => _db.AccountContentFeedbacks.Where(f => deletedAccountIds.Contains(f.AccountId)),
                    f => _db.AccountContentFeedbacks.RemoveRange(f),
                    batchSize, dryRun, ct);
                feedbackRemoved += await DeleteBatchedAsync(
                    () => _db.ExperimentAssignments.Where(a => deletedAccountIds.Contains(a.AccountId)),
                    a => _db.ExperimentAssignments.RemoveRange(a),
                    batchSize, dryRun, ct);
                feedbackRemoved += await DeleteBatchedAsync(
                    () => _db.FeedRequestLogs.Where(l => deletedAccountIds.Contains(l.AccountId)),
                    l => _db.FeedRequestLogs.RemoveRange(l),
                    batchSize, dryRun, ct);

                while (!ct.IsCancellationRequested)
                {
                    var batch = await _db.FeedInteractionEvents
                        .Where(e => deletedAccountIds.Contains(e.AccountId))
                        .OrderBy(e => e.Id)
                        .Take(batchSize)
                        .ToListAsync(ct);
                    if (batch.Count == 0) break;
                    eventsAnonymized += batch.Count;
                    if (dryRun) break; // count one batch's worth of evidence, mutate nothing
                    foreach (var e in batch)
                    {
                        e.AccountId = TombstoneId;
                        e.UserId = TombstoneId;
                        e.SessionId = null;
                    }
                    await _db.SaveChangesAsync(ct);
                }
            }

            return new RetentionReport(
                dryRun, eventsDeleted, logsDeleted, assignmentsDeleted,
                feedbackRemoved, eventsAnonymized, deletedAccountIds.Count);
        }

        /// <summary>Counts (dry-run) or deletes in bounded batches — one short
        /// SaveChanges per batch, never a long-running transaction.</summary>
        private async Task<int> DeleteBatchedAsync<T>(
            Func<IQueryable<T>> query,
            Action<IEnumerable<T>> remove,
            int batchSize, bool dryRun, CancellationToken ct) where T : class
        {
            if (dryRun) return await query().CountAsync(ct);

            var total = 0;
            while (!ct.IsCancellationRequested)
            {
                var batch = await query().Take(batchSize).ToListAsync(ct);
                if (batch.Count == 0) break;
                remove(batch);
                await _db.SaveChangesAsync(ct);
                total += batch.Count;
            }
            return total;
        }
    }
}
