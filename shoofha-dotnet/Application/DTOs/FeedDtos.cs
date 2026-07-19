using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    // ============================ GET /api/v1/feed ============================
    // Typed, safe DTOs only. Never EF entities, never raw feature values, never
    // private User identity, never internal scores beyond the transparent
    // reason_code. Serialized snake_case by the global JSON policy.

    public class FeedResponseDto
    {
        public List<FeedItemDto> Items { get; set; } = new();
        public string? NextCursor { get; set; }
        public bool HasMore { get; set; }
        public string FeedRequestId { get; set; } = null!;
        public string? ExperimentId { get; set; }
        public DateTime GeneratedAt { get; set; }
        public int CacheHintSeconds { get; set; }
    }

    public class FeedItemDto
    {
        public string Id { get; set; } = null!;
        /// <summary>reel | product | store</summary>
        public string ItemType { get; set; } = null!;
        /// <summary>Absolute position in the assembled session (0-based).</summary>
        public int Position { get; set; }
        public string CandidateSource { get; set; } = null!;
        /// <summary>Transparent ranking reason (e.g. FOLLOWING, TRENDING).</summary>
        public string ReasonCode { get; set; } = null!;
        /// <summary>Opaque token the client echoes back on interaction events.</summary>
        public string TrackingToken { get; set; } = null!;

        // Exactly one of the following is set, matching ItemType.
        public FeedReelDto? Reel { get; set; }
        public FeedProductDto? Product { get; set; }
        public FeedStoreDto? Store { get; set; }
    }

    public class FeedReelDto
    {
        public string Id { get; set; } = null!;
        public string StoreId { get; set; } = null!;
        public string StoreName { get; set; } = null!;
        public string StoreCategory { get; set; } = null!;
        public string? StoreLogoUrl { get; set; }
        public string VideoUrl { get; set; } = null!;
        public string? Caption { get; set; }
        public int LikesCount { get; set; }
        public int ViewsCount { get; set; }
        public DateTime CreatedAt { get; set; }
        /// <summary>Interaction state of the ACTIVE account.</summary>
        public bool IsSaved { get; set; }
        public bool IsStoreFollowed { get; set; }
    }

    public class FeedProductDto
    {
        public string Id { get; set; } = null!;
        public string StoreId { get; set; } = null!;
        public string StoreName { get; set; } = null!;
        public string Name { get; set; } = null!;
        public decimal Price { get; set; }
        public decimal? DiscountPrice { get; set; }
        public string Category { get; set; } = null!;
        public string? ImageUrl { get; set; }
        public bool InStock { get; set; }
        public DateTime CreatedAt { get; set; }
        public bool IsSaved { get; set; }
    }

    public class FeedStoreDto
    {
        public string Id { get; set; } = null!;
        public string Name { get; set; } = null!;
        public string Slug { get; set; } = null!;
        public string Category { get; set; } = null!;
        public string? LogoUrl { get; set; }
        public string? CoverUrl { get; set; }
        public double Rating { get; set; }
        public int RatingCount { get; set; }
        public double? DistanceKm { get; set; }
        public bool IsFollowed { get; set; }
    }

    // ============================ POST /api/v1/events ============================
    // Client telemetry batch (EVENT_TAXONOMY_V1). user_id / account_id are NEVER
    // accepted from the client — the server stamps them from the validated
    // account context. Unknown JSON fields are ignored by binding.

    public class EventsBatchDto
    {
        public List<ClientEventDto> Events { get; set; } = new();
    }

    public class ClientEventDto
    {
        /// <summary>Client-generated UUID — idempotency key per account.</summary>
        public string EventId { get; set; } = null!;
        public string EventType { get; set; } = null!;
        public int EventVersion { get; set; } = 1;
        public string? SessionId { get; set; }
        public string? Surface { get; set; }
        public string? ItemId { get; set; }
        public string? ItemType { get; set; }
        public string? StoreId { get; set; }
        public string? CreatorAccountId { get; set; }
        public int? Position { get; set; }
        public string? CandidateSource { get; set; }
        public string? ReasonCode { get; set; }
        public string? ExperimentId { get; set; }
        public string? FeedRequestId { get; set; }
        public long? WatchTimeMs { get; set; }
        /// <summary>For event_type=perf_metric: metric name (e.g. feed_request_latency).</summary>
        public string? MetricName { get; set; }
        public double? MetricValue { get; set; }
        /// <summary>Client clock — informational only, never trusted for metrics.</summary>
        public DateTime? OccurredAt { get; set; }
    }

    public class EventsIngestResponseDto
    {
        public int Accepted { get; set; }
        public int Duplicates { get; set; }
        public int Rejected { get; set; }
    }
}
