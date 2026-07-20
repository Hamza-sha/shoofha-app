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
    /// <summary>PRIVACY_AND_RETENTION enforcement: cutoffs, dry-run, deleted-account
    /// anonymization, idempotency.</summary>
    public class RetentionJobTests
    {
        private static IConfiguration Config(Dictionary<string, string?>? extra = null)
        {
            var values = new Dictionary<string, string?>
            {
                ["Retention:Feed:EventsDays"] = "180",
                ["Retention:Feed:RequestLogsDays"] = "90",
                ["Retention:Feed:AssignmentsDays"] = "90",
                ["Retention:Feed:BatchSize"] = "10"
            };
            if (extra != null)
                foreach (var kv in extra) values[kv.Key] = kv.Value;
            return new ConfigurationBuilder().AddInMemoryCollection(values).Build();
        }

        private static FeedDataRetentionJob Job(ApplicationDbContext db, IConfiguration? config = null)
            => new(db, config ?? Config(), NullLogger<FeedDataRetentionJob>.Instance);

        private static FeedInteractionEvent Event(string id, string account, DateTime received)
            => new()
            {
                Id = id, EventId = "ev_" + id, EventType = "item_impression",
                UserId = "u1", AccountId = account, ServerReceivedAt = received
            };

        [Fact]
        public async Task Cutoff_boundaries_delete_old_keep_new()
        {
            using var db = TestDb.New();
            var now = DateTime.UtcNow;
            db.FeedInteractionEvents.Add(Event("old", "P1", now.AddDays(-181)));
            db.FeedInteractionEvents.Add(Event("edge_keep", "P1", now.AddDays(-179)));
            db.FeedInteractionEvents.Add(Event("new", "P1", now.AddHours(-1)));
            db.FeedRequestLogs.Add(new FeedRequestLog
            { Id = "l_old", AccountId = "P1", UserId = "u1", Surface = "home", CreatedAt = now.AddDays(-91) });
            db.FeedRequestLogs.Add(new FeedRequestLog
            { Id = "l_new", AccountId = "P1", UserId = "u1", Surface = "home", CreatedAt = now.AddDays(-89) });
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.False(report.DryRun);
            Assert.Equal(1, report.EventsDeleted);
            Assert.Equal(1, report.RequestLogsDeleted);
            Assert.Equal(new[] { "edge_keep", "new" },
                (await db.FeedInteractionEvents.Select(e => e.Id).ToListAsync()).OrderBy(x => x));
            Assert.Equal("l_new", (await db.FeedRequestLogs.SingleAsync()).Id);

            // Idempotent: a second run finds nothing to do.
            var second = await Job(db).RunAsync();
            Assert.Equal(0, second.TotalMutations);
        }

        [Fact]
        public async Task Dry_run_reports_counts_without_mutating()
        {
            using var db = TestDb.New();
            var now = DateTime.UtcNow;
            db.FeedInteractionEvents.Add(Event("old1", "P1", now.AddDays(-200)));
            db.FeedInteractionEvents.Add(Event("old2", "P1", now.AddDays(-200)));
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync(dryRunOverride: true);

            Assert.True(report.DryRun);
            Assert.Equal(2, report.EventsDeleted); // reported…
            Assert.Equal(2, await db.FeedInteractionEvents.CountAsync()); // …not executed
        }

        [Fact]
        public async Task Disabled_experiment_assignments_expire_enabled_ones_stay()
        {
            using var db = TestDb.New();
            var now = DateTime.UtcNow;
            db.ExperimentAssignments.Add(new ExperimentAssignment
            { AccountId = "P1", ExperimentKey = "dead_experiment", Variant = "control", AssignedAt = now.AddDays(-120) });
            db.ExperimentAssignments.Add(new ExperimentAssignment
            { AccountId = "P2", ExperimentKey = "dead_experiment", Variant = "control", AssignedAt = now.AddDays(-10) });
            db.ExperimentAssignments.Add(new ExperimentAssignment
            { AccountId = "P3", ExperimentKey = "live_experiment", Variant = "treatment", AssignedAt = now.AddDays(-120) });
            await db.SaveChangesAsync();

            var config = Config(new() { ["Experiments:live_experiment:Enabled"] = "true" });
            var report = await Job(db, config).RunAsync();

            Assert.Equal(1, report.AssignmentsDeleted); // only dead + old
            var remaining = await db.ExperimentAssignments.Select(a => a.AccountId).ToListAsync();
            Assert.Equal(new[] { "P2", "P3" }, remaining.OrderBy(x => x));
        }

        [Fact]
        public async Task Deleted_account_is_purged_and_events_tombstoned()
        {
            using var db = TestDb.New();
            var now = DateTime.UtcNow;
            db.Accounts.Add(new Account
            {
                Id = "gone", Username = "gone", NormalizedUsername = "GONE",
                DisplayName = "Gone", AccountType = "personal", Status = "deleted"
            });
            db.AccountContentFeedbacks.Add(new AccountContentFeedback
            { AccountId = "gone", ItemType = "reel", ItemId = "r1", FeedbackType = "hidden" });
            db.ExperimentAssignments.Add(new ExperimentAssignment
            { AccountId = "gone", ExperimentKey = "feed_ranking_v1", Variant = "control" });
            db.FeedRequestLogs.Add(new FeedRequestLog
            { Id = "lg", AccountId = "gone", UserId = "u9", Surface = "home", CreatedAt = now });
            db.FeedInteractionEvents.Add(Event("e_gone", "gone", now));
            db.FeedInteractionEvents.Add(Event("e_live", "P1", now));
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.Equal(1, report.DeletedAccountsProcessed);
            Assert.Equal(1, report.DeletedAccountEventsAnonymized);
            Assert.Empty(await db.AccountContentFeedbacks.ToListAsync());
            Assert.Empty(await db.ExperimentAssignments.ToListAsync());
            Assert.Empty(await db.FeedRequestLogs.ToListAsync());

            var tombstoned = await db.FeedInteractionEvents.SingleAsync(e => e.Id == "e_gone");
            Assert.Equal(FeedDataRetentionJob.TombstoneId, tombstoned.AccountId);
            Assert.Equal(FeedDataRetentionJob.TombstoneId, tombstoned.UserId);
            Assert.Null(tombstoned.SessionId);
            // Untouched account unaffected.
            Assert.Equal("P1", (await db.FeedInteractionEvents.SingleAsync(e => e.Id == "e_live")).AccountId);
        }

        [Fact]
        public async Task Batching_handles_more_rows_than_batch_size()
        {
            using var db = TestDb.New();
            var now = DateTime.UtcNow;
            for (var i = 0; i < 35; i++) // batch size 10 ⇒ 4 batches
                db.FeedInteractionEvents.Add(Event($"old{i}", "P1", now.AddDays(-200)));
            await db.SaveChangesAsync();

            var report = await Job(db).RunAsync();

            Assert.Equal(35, report.EventsDeleted);
            Assert.Equal(0, await db.FeedInteractionEvents.CountAsync());
        }
    }
}
