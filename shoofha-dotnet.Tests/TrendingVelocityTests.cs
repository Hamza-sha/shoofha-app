using System;
using System.Linq;
using System.Threading.Tasks;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Feed;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// TRENDING_VELOCITY_V1: weighted windowed counters with unique-actor caps
    /// and negative penalties — exercised through the REAL service over the
    /// in-memory backend.
    /// </summary>
    public class TrendingVelocityTests
    {
        private static readonly DateTime T0 = new(2026, 7, 19, 12, 0, 0, DateTimeKind.Utc);

        private static (TrendingVelocityService Svc, InMemoryTrendingBackend Backend) Build(
            Func<DateTime>? clock = null, TrendingOptions? options = null)
        {
            var backend = new InMemoryTrendingBackend();
            return (FeedDiscoveryTests.BuildVelocity(backend, options, clock ?? (() => T0)), backend);
        }

        private static TrendingSignal Signal(string item, string actor, string type, long? watch = null)
            => new("reel", item, actor, type, watch);

        [Fact]
        public async Task Weighted_signals_rank_items_by_engagement()
        {
            var (svc, _) = Build();

            // rHot: completion + save + share from distinct actors.
            await svc.RecordAsync(Signal("rHot", "a1", FeedEventTypes.VideoCompleted));
            await svc.RecordAsync(Signal("rHot", "a2", FeedEventTypes.ProductSaved));
            await svc.RecordAsync(Signal("rHot", "a3", FeedEventTypes.ShareClicked));
            // rMeh: a couple of impressions.
            await svc.RecordAsync(Signal("rMeh", "a1", FeedEventTypes.ItemImpression));
            await svc.RecordAsync(Signal("rMeh", "a2", FeedEventTypes.ItemImpression));

            var top = await svc.TopAsync("reel", "1h", 10);

            Assert.Equal("rHot", top[0].ItemId);
            Assert.Equal(2, top.Count);
            Assert.True(top[0].Score > top[1].Score);
        }

        [Fact]
        public async Task Single_actor_spam_cannot_dominate_unique_actors()
        {
            var (svc, _) = Build();

            // Spammer: 100 add_to_cart events on rSpam (weight 3 each, cap 3/bucket).
            for (var i = 0; i < 100; i++)
                await svc.RecordAsync(Signal("rSpam", "spammer", FeedEventTypes.AddToCart));

            // Organic: 3 unique actors complete rReal (weight 2 each).
            foreach (var actor in new[] { "u1", "u2", "u3" })
                await svc.RecordAsync(Signal("rReal", actor, FeedEventTypes.VideoCompleted));

            var top = await svc.TopAsync("reel", "1h", 10);

            Assert.Equal("rReal", top[0].ItemId); // 6 organic beats capped 3 spam
            var spam = top.Single(t => t.ItemId == "rSpam");
            Assert.True(spam.Score <= 3.0, $"spam contribution must be capped, was {spam.Score}");
        }

        [Fact]
        public async Task Negative_feedback_subtracts_and_pure_negative_items_never_trend()
        {
            var (svc, _) = Build();

            await svc.RecordAsync(Signal("rMixed", "u1", FeedEventTypes.VideoCompleted)); // +2
            await svc.RecordAsync(Signal("rMixed", "u2", FeedEventTypes.ContentHidden));  // -3 → -1 total
            await svc.RecordAsync(Signal("rBad", "u3", FeedEventTypes.ContentReported)); // -5 only
            await svc.RecordAsync(Signal("rGood", "u4", FeedEventTypes.ItemVisible2s));  // +0.2

            var top = await svc.TopAsync("reel", "1h", 10);

            Assert.Contains(top, t => t.ItemId == "rGood");
            Assert.DoesNotContain(top, t => t.ItemId == "rMixed"); // net negative
            Assert.DoesNotContain(top, t => t.ItemId == "rBad");
        }

        [Fact]
        public async Task Short_watch_time_is_not_meaningful()
        {
            var (svc, _) = Build();

            await svc.RecordAsync(Signal("r1", "u1", FeedEventTypes.VideoProgress, watch: 3_000));
            Assert.Empty(await svc.TopAsync("reel", "1h", 10));

            await svc.RecordAsync(Signal("r1", "u1", FeedEventTypes.VideoProgress, watch: 15_000));
            Assert.Single(await svc.TopAsync("reel", "1h", 10));
        }

        [Fact]
        public async Task Windows_separate_old_activity_from_recent()
        {
            var now = T0;
            var (svc, backend) = Build(() => now);

            await svc.RecordAsync(Signal("rOld", "u1", FeedEventTypes.VideoCompleted));

            now = T0.AddMinutes(30); // past the 5m/…13-bucket 1h edge? 30min still in 1h window
            await svc.RecordAsync(Signal("rNew", "u2", FeedEventTypes.VideoCompleted));

            var fiveMin = await svc.TopAsync("reel", "5m", 10);
            Assert.Single(fiveMin);
            Assert.Equal("rNew", fiveMin[0].ItemId); // old activity outside 5m window

            var oneHour = await svc.TopAsync("reel", "1h", 10);
            Assert.Equal(2, oneHour.Count); // both inside the 1h window

            now = T0.AddHours(30); // beyond 24h coarse window
            Assert.Empty(await svc.TopAsync("reel", "24h", 10));
            Assert.NotNull(backend); // silence unused warning-style analyzers
        }

        [Fact]
        public async Task Unavailable_backend_returns_empty_for_db_fallback()
        {
            var backend = new InMemoryTrendingBackend { Available = false };
            var svc = FeedDiscoveryTests.BuildVelocity(backend, clock: () => T0);

            await svc.RecordAsync(Signal("r1", "u1", FeedEventTypes.VideoCompleted));
            Assert.Empty(await svc.TopAsync("reel", "1h", 10));
            Assert.Empty(backend.SortedSets); // nothing written while down
        }

        [Fact]
        public async Task Trending_source_prefers_velocity_and_falls_back_to_db()
        {
            using var db = TestDb.New();
            var now = DateTime.UtcNow;
            db.Stores.Add(new Shoofha.Domain.Entities.Store
            {
                Id = "S", OwnerId = "o", Name = "S", Slug = "s", Category = "tech",
                IsActive = true, VerificationStatus = "approved"
            });
            // rDbHot has the big static counters; rVelocity has live velocity.
            db.Reels.Add(new Shoofha.Domain.Entities.Reel
            { Id = "rDbHot", StoreId = "S", VideoUrl = "https://v/1.mp4", LikesCount = 500, ViewsCount = 9000, CreatedAt = now.AddDays(-1) });
            db.Reels.Add(new Shoofha.Domain.Entities.Reel
            { Id = "rVelocity", StoreId = "S", VideoUrl = "https://v/2.mp4", LikesCount = 1, ViewsCount = 5, CreatedAt = now.AddHours(-2) });
            await db.SaveChangesAsync();

            var velocity = FeedDiscoveryTests.BuildVelocity();
            foreach (var actor in new[] { "u1", "u2", "u3" })
                await velocity.RecordAsync(new TrendingSignal("reel", "rVelocity", actor, FeedEventTypes.VideoCompleted, null));

            var source = new Shoofha.Infrastructure.Feed.Sources.TrendingCandidateSource(
                db, Microsoft.Extensions.Options.Options.Create(new FeedOptions()), velocity);
            var context = new FeedQueryContext { AccountId = "P1", UserId = "u1", Surface = "explore" };

            var withVelocity = await source.GetCandidatesAsync(context, 10);
            Assert.Equal("rVelocity", withVelocity[0].ItemId); // live velocity wins

            var emptyVelocity = FeedDiscoveryTests.BuildVelocity(new InMemoryTrendingBackend { Available = false });
            var fallbackSource = new Shoofha.Infrastructure.Feed.Sources.TrendingCandidateSource(
                db, Microsoft.Extensions.Options.Options.Create(new FeedOptions()), emptyVelocity);
            var fromDb = await fallbackSource.GetCandidatesAsync(context, 10);
            Assert.Equal("rDbHot", fromDb[0].ItemId); // safe DB ordering
        }
    }
}
