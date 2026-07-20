using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Feed
{
    /// <summary>All trending tuning, bound from configuration section "Trending".</summary>
    public class TrendingOptions
    {
        public const string SectionName = "Trending";

        public bool Enabled { get; set; } = true;

        /// <summary>Max absolute contribution ONE actor can add to ONE item per
        /// 5-minute bucket — repeat-spam from a single account cannot dominate.</summary>
        public double MaxPerActorPerBucket { get; set; } = 3.0;

        /// <summary>video_progress only counts once it crosses this watch time.</summary>
        public long MeaningfulWatchMs { get; set; } = 10_000;

        /// <summary>Signal weights (negative = penalty). Config: Trending:Weights:{event}.</summary>
        public Dictionary<string, double> Weights { get; set; } = new();

        internal static readonly IReadOnlyDictionary<string, double> DefaultWeights =
            new Dictionary<string, double>
            {
                [FeedEventTypes.ItemImpression] = 0.05,
                [FeedEventTypes.ItemVisible2s] = 0.2,
                [FeedEventTypes.VideoProgress] = 1.0,   // gated by MeaningfulWatchMs
                [FeedEventTypes.VideoCompleted] = 2.0,
                [FeedEventTypes.VideoReplayed] = 1.0,
                [FeedEventTypes.ItemOpened] = 1.0,
                [FeedEventTypes.ProductOpened] = 1.5,
                [FeedEventTypes.StoreOpened] = 1.0,
                [FeedEventTypes.ProductSaved] = 2.0,
                [FeedEventTypes.AddToCart] = 3.0,
                [FeedEventTypes.FollowCreated] = 2.0,
                [FeedEventTypes.ShareClicked] = 2.0,
                [FeedEventTypes.CommentsOpened] = 1.0,
                [FeedEventTypes.ContentHidden] = -3.0,
                [FeedEventTypes.ContentReported] = -5.0,
                [FeedEventTypes.NotInterested] = -2.0
            };

        public double WeightFor(string eventType) =>
            Weights.TryGetValue(eventType, out var w) ? w
            : DefaultWeights.TryGetValue(eventType, out var d) ? d : 0;
    }

    /// <summary>
    /// TRENDING_VELOCITY_V1: 5-minute buckets (for the 5m/1h windows, TTL 2h)
    /// plus 1-hour buckets (for the 24h window, TTL 26h). Per-(actor,item,bucket)
    /// contributions are capped so unique actors, not event spam, drive scores;
    /// hides/reports subtract. Actor ids are salted-hashed before touching the
    /// backend — no raw identity in Redis. Content age decay comes from the
    /// windows themselves plus the feed scorer's freshness term. Any backend
    /// failure degrades to empty results (callers fall back to DB ordering).
    /// This is weighted counting, not ML.
    /// </summary>
    public class TrendingVelocityService : ITrendingVelocityService
    {
        private const int FineBucketSeconds = 300;    // 5 min
        private const int CoarseBucketSeconds = 3600; // 1 h
        private static readonly TimeSpan FineTtl = TimeSpan.FromHours(2);
        private static readonly TimeSpan CoarseTtl = TimeSpan.FromHours(26);

        private readonly ITrendingBackend _backend;
        private readonly TrendingOptions _options;
        private readonly ILogger<TrendingVelocityService> _logger;
        private readonly Func<DateTime> _clock;

        public TrendingVelocityService(
            ITrendingBackend backend,
            IOptions<TrendingOptions> options,
            ILogger<TrendingVelocityService> logger,
            Func<DateTime>? clock = null)
        {
            _backend = backend;
            _options = options.Value;
            _logger = logger;
            _clock = clock ?? (() => DateTime.UtcNow);
        }

        public async Task RecordAsync(TrendingSignal signal, CancellationToken ct = default)
        {
            if (!_options.Enabled || !_backend.IsAvailable) return;
            if (string.IsNullOrEmpty(signal.ItemId) || string.IsNullOrEmpty(signal.ItemType)) return;

            var weight = _options.WeightFor(signal.EventType);
            if (signal.EventType == FeedEventTypes.VideoProgress
                && (signal.WatchTimeMs ?? 0) < _options.MeaningfulWatchMs)
            {
                return; // not meaningful watch time yet
            }
            if (weight == 0) return;

            try
            {
                var now = _clock();
                var fineBucket = ToBucket(now, FineBucketSeconds);
                var coarseBucket = ToBucket(now, CoarseBucketSeconds);

                // Per-actor cap within the fine bucket: the backend returns the
                // actor's NEW total, from which the allowed (applied) delta falls out.
                var actorKey = $"trend:a:{signal.ItemType}:{fineBucket}";
                var actorField = $"{signal.ItemId}|{HashActor(signal.ActorAccountId)}";
                var newTotal = await _backend.IncrementActorAsync(actorKey, actorField, weight, FineTtl);
                var before = newTotal - weight;

                double applied;
                var cap = _options.MaxPerActorPerBucket;
                if (weight > 0)
                    applied = Math.Max(0, Math.Min(weight, cap - Math.Max(before, 0)));
                else
                    applied = Math.Min(0, Math.Max(weight, -cap - Math.Min(before, 0)));
                if (applied == 0) return;

                await _backend.IncrementScoreAsync(
                    $"trend:z:{signal.ItemType}:{fineBucket}", signal.ItemId, applied, FineTtl);
                await _backend.IncrementScoreAsync(
                    $"trend:zh:{signal.ItemType}:{coarseBucket}", signal.ItemId, applied, CoarseTtl);
            }
            catch (Exception ex)
            {
                // Velocity is an enhancement — losing a sample must never break ingest.
                _logger.LogWarning(ex, "Trending record failed for {ItemType}:{ItemId}",
                    signal.ItemType, signal.ItemId);
            }
        }

        public async Task<IReadOnlyList<TrendingScore>> TopAsync(
            string itemType, string window, int take, CancellationToken ct = default)
        {
            if (!_options.Enabled || !_backend.IsAvailable) return Array.Empty<TrendingScore>();

            try
            {
                var now = _clock();
                var keys = window switch
                {
                    "5m" => FineKeys(itemType, now, buckets: 2),
                    "1h" => FineKeys(itemType, now, buckets: 13),
                    "24h" => CoarseKeys(itemType, now, buckets: 25),
                    _ => throw new ArgumentException($"Unknown trending window '{window}'")
                };
                var top = await _backend.TopUnionAsync(keys, take);
                // Negative-only items (pure hide/report targets) never trend.
                return top.Where(t => t.Score > 0).ToList();
            }
            catch (Exception ex)
            {
                _logger.LogWarning(ex, "Trending top query failed for {ItemType}/{Window}", itemType, window);
                return Array.Empty<TrendingScore>();
            }
        }

        private static long ToBucket(DateTime utc, int seconds) =>
            new DateTimeOffset(utc).ToUnixTimeSeconds() / seconds;

        private static List<string> FineKeys(string itemType, DateTime now, int buckets)
        {
            var current = ToBucket(now, FineBucketSeconds);
            return Enumerable.Range(0, buckets)
                .Select(i => $"trend:z:{itemType}:{current - i}")
                .ToList();
        }

        private static List<string> CoarseKeys(string itemType, DateTime now, int buckets)
        {
            var current = ToBucket(now, CoarseBucketSeconds);
            return Enumerable.Range(0, buckets)
                .Select(i => $"trend:zh:{itemType}:{current - i}")
                .ToList();
        }

        /// <summary>Actors are pseudonymized before storage (no raw ids in Redis).</summary>
        private static string HashActor(string accountId)
        {
            var hash = SHA256.HashData(Encoding.UTF8.GetBytes("trend-actor:" + accountId));
            return Convert.ToHexString(hash, 0, 8).ToLowerInvariant();
        }
    }
}
