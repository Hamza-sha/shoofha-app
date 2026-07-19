using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    /// <summary>Canonical feed item types. Wire values are lowercase.</summary>
    public static class FeedItemTypes
    {
        public const string Reel = "reel";
        public const string Product = "product";
        public const string Store = "store";

        public static readonly IReadOnlySet<string> All =
            new HashSet<string> { Reel, Product, Store };
    }

    /// <summary>
    /// The per-request context every candidate source receives. AccountId is the
    /// validated ACTIVE account (from IAccountContext) — sources must scope every
    /// personalization signal (follows, saves, cart, feedback) to it, never to UserId.
    /// SessionSeed keeps a pagination session deterministic (exploration sampling,
    /// tie-breaking) so cursor pages don't reshuffle mid-scroll.
    /// </summary>
    public sealed record FeedQueryContext
    {
        public required string AccountId { get; init; }
        public required string UserId { get; init; }
        public required string Surface { get; init; }
        public long SessionSeed { get; init; }
        public DateTime Now { get; init; } = DateTime.UtcNow;
        public double? Latitude { get; init; }
        public double? Longitude { get; init; }
        public string? Category { get; init; }
        /// <summary>Requested item types (null/empty = all types).</summary>
        public IReadOnlySet<string>? ContentTypes { get; init; }

        public bool WantsType(string itemType) =>
            ContentTypes == null || ContentTypes.Count == 0 || ContentTypes.Contains(itemType);
    }

    /// <summary>
    /// One raw candidate produced by a source, BEFORE eligibility filtering and
    /// ranking. BaseScore is source-local in [0,1] (each source normalizes its own
    /// signal); the scorer combines it with global features later.
    /// </summary>
    public sealed record FeedCandidate
    {
        public required string ItemId { get; init; }
        public required string ItemType { get; init; }
        /// <summary>Stable key of the producing source (e.g. "following").</summary>
        public required string SourceKey { get; init; }
        /// <summary>Transparent reason code surfaced to the client (e.g. FOLLOWING).</summary>
        public required string ReasonCode { get; init; }
        public double BaseScore { get; init; }
        /// <summary>Content timestamp the source ranked by (usually CreatedAt).</summary>
        public DateTime SourceTimestamp { get; init; }
    }

    /// <summary>
    /// An independent feed candidate source. Sources are enabled/disabled and
    /// weighted purely via configuration (Feed:Sources:{Key}) so retrieval stages
    /// can later be swapped (e.g. ANN retrieval) without touching the controller
    /// or the assembly pipeline.
    /// </summary>
    public interface IFeedCandidateSource
    {
        /// <summary>Stable configuration/telemetry key, lowercase snake (e.g. "category_affinity").</summary>
        string Key { get; }

        Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default);
    }
}
