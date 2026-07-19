using System;

namespace Shoofha.Domain.Entities
{
    /// <summary>
    /// One interaction/telemetry event from the client (EVENT_TAXONOMY_V1).
    /// Account-scoped: AccountId is the active acting identity, UserId the
    /// security/audit identity. Both are resolved server-side from the
    /// validated account context — never trusted from the payload.
    /// Idempotency: (AccountId, EventId) unique — replays are dropped.
    /// No raw payload blob: only the typed columns below may be stored.
    /// </summary>
    public class FeedInteractionEvent
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>Client-generated UUID used for idempotent ingestion.</summary>
        public string EventId { get; set; } = null!;
        public int EventVersion { get; set; } = 1;
        public string EventType { get; set; } = null!;

        public string UserId { get; set; } = null!;
        public string AccountId { get; set; } = null!;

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

        /// <summary>For event_type=perf_metric only: metric name + value (ms or count).</summary>
        public string? MetricName { get; set; }
        public double? MetricValue { get; set; }

        /// <summary>Client clock (informational only — never used alone for metrics).</summary>
        public DateTime? OccurredAtClient { get; set; }
        /// <summary>Authoritative server receive time.</summary>
        public DateTime ServerReceivedAt { get; set; } = DateTime.UtcNow;
    }

    /// <summary>
    /// Negative/positive feedback the active Account gave on a piece of content
    /// (hidden, reported, not_interested). A mandatory eligibility gate reads
    /// this — hidden/reported content never re-enters that Account's feed.
    /// </summary>
    public class AccountContentFeedback
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string AccountId { get; set; } = null!;
        public string ItemType { get; set; } = null!;   // reel | product | store
        public string ItemId { get; set; } = null!;
        public string FeedbackType { get; set; } = null!; // hidden | reported | not_interested
        public string? ReasonCode { get; set; }           // optional report category
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    }

    /// <summary>
    /// Deterministic experiment assignment for an Account. Written on first
    /// exposure so analysis can join events to variants. Assignment is a pure
    /// function of (AccountId, ExperimentKey) — the row is a record, not the
    /// source of truth, and the client can never assign itself.
    /// </summary>
    public class ExperimentAssignment
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string AccountId { get; set; } = null!;
        public string ExperimentKey { get; set; } = null!;
        public string Variant { get; set; } = null!;      // control | treatment | ...
        public int BucketValue { get; set; }              // 0..99 deterministic bucket
        public DateTime AssignedAt { get; set; } = DateTime.UtcNow;
    }

    /// <summary>
    /// One assembled feed page request — the measurement backbone
    /// (latency, candidate volume, what was actually served).
    /// </summary>
    public class FeedRequestLog
    {
        public string Id { get; set; } = Guid.NewGuid().ToString(); // feed_request_id
        public string AccountId { get; set; } = null!;
        public string UserId { get; set; } = null!;
        public string Surface { get; set; } = null!;
        public long SessionSeed { get; set; }
        public int Offset { get; set; }
        public int Limit { get; set; }
        public int CandidateCount { get; set; }
        public int EligibleCount { get; set; }
        public int ReturnedCount { get; set; }
        public bool ServedFromCache { get; set; }
        public long DurationMs { get; set; }
        public string? ExperimentId { get; set; }
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    }
}
