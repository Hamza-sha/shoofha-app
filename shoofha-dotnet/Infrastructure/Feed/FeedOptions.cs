using System;
using System.Collections.Generic;
using System.Linq;

namespace Shoofha.Infrastructure.Feed
{
    /// <summary>
    /// All feed tuning in ONE place, bound from configuration section "Feed"
    /// (env: Feed__Weights__Freshness etc.). Code defaults below are the safe
    /// fallbacks; production overrides come from configuration — never scatter
    /// magic numbers through the pipeline. Every source has a kill switch
    /// (Feed:Sources:{key}:Enabled) and the assembly cache has its own.
    /// </summary>
    public class FeedOptions
    {
        public const string SectionName = "Feed";

        public int DefaultPageSize { get; set; } = 20;
        public int MaxPageSize { get; set; } = 50;

        /// <summary>How many raw candidates each source may contribute per assembly.</summary>
        public int CandidateTakePerSource { get; set; } = 80;

        /// <summary>Hard cap on the ranked list length per assembly session.</summary>
        public int MaxRankedItems { get; set; } = 400;

        /// <summary>Client-facing cache hint (response field cache_hint_seconds).</summary>
        public int CacheHintSeconds { get; set; } = 30;

        /// <summary>
        /// Lifetime of one pagination session, measured from its FIRST page.
        /// After this the cursor returns FEED_CURSOR_EXPIRED and the client
        /// refreshes. The assembly cache is held at least this long so pages
        /// within a live session slice one pinned ordering.
        /// </summary>
        public int CursorTtlSeconds { get; set; } = 900;

        /// <summary>Per-(account,surface,seed) assembled-list cache. Effective TTL
        /// is max(this, CursorTtlSeconds) — never shorter than a live session.</summary>
        public bool AssemblyCacheEnabled { get; set; } = true;
        public int AssemblyCacheTtlSeconds { get; set; } = 900;

        /// <summary>Freshness decay half-life for the scorer, in hours.</summary>
        public double FreshnessHalfLifeHours { get; set; } = 48;

        /// <summary>Radius considered "nearby" for the nearby source, in km.</summary>
        public double NearbyRadiusKm { get; set; } = 25;

        /// <summary>Days back the fresh source looks for new content.</summary>
        public int FreshWindowDays { get; set; } = 14;

        public FeedWeights Weights { get; set; } = new();
        public FeedDiversityOptions Diversity { get; set; } = new();

        /// <summary>Per-source toggles/weights keyed by IFeedCandidateSource.Key.</summary>
        public Dictionary<string, FeedSourceOptions> Sources { get; set; } = new();

        public FeedSourceOptions SourceOptions(string key) =>
            Sources.TryGetValue(key, out var o) ? o : FeedSourceOptions.Default;

        /// <summary>
        /// Which candidate sources each surface may use (config override:
        /// Feed:SurfaceSources:{surface}). null = every enabled source.
        /// home_following is a STRICT surface: followed-store content only.
        /// </summary>
        public Dictionary<string, List<string>> SurfaceSources { get; set; } = new();

        private static readonly Dictionary<string, string[]> DefaultSurfaceSources = new()
        {
            ["home_for_you"] = Array.Empty<string>(), // empty = all sources
            ["home_following"] = new[] { "following" },
            ["explore"] = new[] { "trending", "fresh", "category_affinity", "nearby", "exploration" },
            ["nearby"] = new[] { "nearby" },
            ["products"] = new[] { "commerce_intent", "category_affinity", "store_affinity", "fresh" },
            ["stores"] = new[] { "exploration", "nearby", "store_affinity" }
        };

        /// <summary>null ⇒ all enabled sources; otherwise the allowlist for the surface.</summary>
        public IReadOnlySet<string>? SourcesForSurface(string surface)
        {
            if (SurfaceSources.TryGetValue(surface, out var configured) && configured.Count > 0)
                return configured.ToHashSet();
            if (DefaultSurfaceSources.TryGetValue(surface, out var defaults) && defaults.Length > 0)
                return defaults.ToHashSet();
            return null;
        }
    }

    /// <summary>Rule-based scorer weights (Ranking V1 — transparent, NOT ML).</summary>
    public class FeedWeights
    {
        public double Base { get; set; } = 1.0;
        public double Freshness { get; set; } = 1.2;
        public double Engagement { get; set; } = 0.8;
        public double StoreAffinity { get; set; } = 1.5;
        public double CategoryAffinity { get; set; } = 1.0;
        public double Location { get; set; } = 0.6;
        public double CommerceIntent { get; set; } = 0.9;
        /// <summary>Subtracted when the account said not_interested on the same store/category.</summary>
        public double NegativeFeedbackPenalty { get; set; } = 2.0;
        /// <summary>Deterministic per-(session,item) jitter to avoid rigid ordering ties.</summary>
        public double ExplorationJitter { get; set; } = 0.05;
    }

    /// <summary>Deterministic diversity reranker limits (documented in RANKING_V1.md).</summary>
    public class FeedDiversityOptions
    {
        /// <summary>Rolling window (in positions) the caps below apply to.</summary>
        public int WindowSize { get; set; } = 10;
        public int MaxPerStoreInWindow { get; set; } = 2;
        public int MaxPerCreatorInWindow { get; set; } = 3;
        public int MaxPerCategoryInWindow { get; set; } = 4;
        public int MaxConsecutiveSameType { get; set; } = 3;
        /// <summary>Guaranteed share of exploration-source items per page (0..1).</summary>
        public double ExplorationPercent { get; set; } = 0.10;
    }

    public class FeedSourceOptions
    {
        public static readonly FeedSourceOptions Default = new();
        public bool Enabled { get; set; } = true;
        /// <summary>Multiplier applied to the source's BaseScore before merging.</summary>
        public double Weight { get; set; } = 1.0;
    }
}
