using System;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Feed.Sources
{
    /// <summary>Transparent ranking reason codes (surfaced to the client as-is).</summary>
    public static class FeedReasonCodes
    {
        public const string Following = "FOLLOWING";
        public const string NewFromFollowedStore = "NEW_FROM_FOLLOWED_STORE";
        public const string Fresh = "FRESH";
        public const string Trending = "TRENDING";
        public const string TrendingNearby = "TRENDING_NEARBY";
        public const string NearbyStore = "NEARBY_STORE";
        public const string BasedOnSavedCategory = "BASED_ON_SAVED_CATEGORY";
        public const string PopularInCategory = "POPULAR_IN_CATEGORY";
        public const string RecentlyActiveStore = "RECENTLY_ACTIVE_STORE";
        public const string BasedOnCart = "BASED_ON_CART";
        public const string ExploreNewStore = "EXPLORE_NEW_STORE";
    }

    public abstract class FeedCandidateSourceBase : IFeedCandidateSource
    {
        protected readonly ApplicationDbContext Db;
        protected FeedCandidateSourceBase(ApplicationDbContext db) => Db = db;

        public abstract string Key { get; }

        public abstract System.Threading.Tasks.Task<System.Collections.Generic.IReadOnlyList<FeedCandidate>>
            GetCandidatesAsync(FeedQueryContext context, int take, System.Threading.CancellationToken ct = default);

        /// <summary>Positional base score in (0.5, 1.0] — index 0 is the source's best.</summary>
        protected static double RankScore(int index, int count) =>
            count <= 1 ? 1.0 : 1.0 - 0.5 * index / (count - 1);

        /// <summary>Deterministic 0..1 hash of (seed, id) — used for seeded sampling.</summary>
        protected static double StableUnit(long seed, string id)
        {
            unchecked
            {
                ulong h = 1469598103934665603UL ^ (ulong)seed;
                foreach (var c in id)
                {
                    h ^= c;
                    h *= 1099511628211UL;
                }
                return (h % 100_000UL) / 100_000.0;
            }
        }
    }
}
