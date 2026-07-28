using System;

namespace Shoofha.Domain.Entities
{
    /// <summary>
    /// A Stripe webhook event this deployment has claimed.
    ///
    /// WHY THIS IS IN POSTGRESQL AND NOT REDIS: deduplication was previously backed
    /// by the Redis cache alone. That made a cache the source of truth for whether
    /// money had already been applied to an order. Redis is configured here as a
    /// cache — it may be evicted under memory pressure, flushed, restarted empty,
    /// or (in the current compose file) simply not be shared across instances. Any
    /// of those turns "already processed" into "never seen", and Stripe retries
    /// aggressively. A re-delivered `charge.refunded` would then refund the order
    /// a second time.
    ///
    /// The unique index on <see cref="Id"/> is what actually provides the
    /// guarantee: two concurrent deliveries of the same event both try to INSERT,
    /// the database admits exactly one, and the loser is a duplicate by definition.
    /// That is a property of the storage engine, not of application timing, so it
    /// holds across instances and across restarts.
    ///
    /// Redis may still front this as a fast path, but it is now only an
    /// optimisation: a miss costs one indexed lookup, never a double-apply.
    /// </summary>
    public class ProcessedWebhookEvent
    {
        /// <summary>The Stripe event id (`evt_...`). Primary key — uniqueness is
        /// the whole point of the row.</summary>
        public string Id { get; set; } = null!;

        /// <summary>Event type, for operational triage only. Never branched on.</summary>
        public string EventType { get; set; } = null!;

        /// <summary>When this deployment claimed the event, or last reacquired it.
        /// The lease is measured from here.</summary>
        public DateTime ClaimedAt { get; set; } = DateTime.UtcNow;

        /// <summary>
        /// Set once the handler finished successfully.
        ///
        /// A NULL VALUE HERE IS NOT "PROCESSED". That conflation was the defect: a
        /// row existing at all was treated as proof the event had been handled, so
        /// if the process died between claiming an event and finishing it, every
        /// subsequent Stripe retry matched the orphaned row and was discarded as a
        /// duplicate. The event was then lost permanently — a paid order never
        /// marked paid, or a refund never applied — with nothing in the logs saying
        /// so, because each retry looked like an ordinary duplicate.
        ///
        /// Three states are now distinguished, and only the first is terminal:
        ///   • CompletedAt set                      → processed; acknowledge.
        ///   • CompletedAt null, lease unexpired    → another delivery is working on
        ///                                            it; ask Stripe to retry.
        ///   • CompletedAt null, lease expired      → abandoned; reacquire and process.
        /// </summary>
        public DateTime? CompletedAt { get; set; }

        /// <summary>
        /// Changes on every claim and reacquisition, and is configured as a
        /// concurrency token. Reacquiring an abandoned claim is therefore one
        /// conditional UPDATE: two instances that both judge the same claim stale
        /// cannot both win it, because the loser's WHERE clause no longer matches.
        /// </summary>
        public string ClaimToken { get; set; } = Guid.NewGuid().ToString("N");
    }

    /// <summary>
    /// A persisted result for an `Idempotency-Key` request.
    ///
    /// WHY THE PREVIOUS APPROACH WAS NOT IDEMPOTENCY: the order path passed
    /// `IdempotencyKey = $"order_intent_{order.Id}"` to Stripe. That key is derived
    /// from a row created EARLIER IN THE SAME REQUEST, so a client retry — the
    /// exact case idempotency exists for — creates a second Order with a second id
    /// and therefore a second, different key. Stripe dutifully creates a second
    /// PaymentIntent. It deduplicated our own internal retries against one order
    /// and did nothing about the client-visible failure mode.
    ///
    /// Real request-level idempotency has to be keyed on something the CLIENT
    /// controls and can repeat, checked BEFORE any state is created, and persisted
    /// so it survives a restart.
    ///
    /// The key is scoped to the authenticated account: two accounts using the same
    /// key string must not collide, and one account must never be able to read
    /// another's stored response by guessing a key.
    /// </summary>
    public class IdempotencyRecord
    {
        /// <summary>Surrogate key. The real uniqueness constraint is
        /// (AccountId, Key, Endpoint) — see the model configuration.</summary>
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>The account the key belongs to. Part of the unique constraint,
        /// so keys are namespaced per account rather than globally.</summary>
        public string AccountId { get; set; } = null!;

        /// <summary>The client-supplied `Idempotency-Key` header value.</summary>
        public string Key { get; set; } = null!;

        /// <summary>Endpoint the key was used against, so the same key on a
        /// different operation is not silently treated as a replay.</summary>
        public string Endpoint { get; set; } = null!;

        /// <summary>
        /// SHA-256 of the canonical request payload.
        ///
        /// Stored as a HASH, not the payload: the body carries delivery addresses
        /// and order contents, and this table would otherwise become a second,
        /// longer-lived copy of that personal data. A hash answers the only
        /// question asked of it — "is this the same request?" — without retaining
        /// what the request said.
        /// </summary>
        public string RequestHash { get; set; } = null!;

        /// <summary>
        /// Lifecycle of the claim.
        ///
        /// A record is created BEFORE the action runs, not after it. Recording only
        /// completed work left a window in which two concurrent requests carrying
        /// the same key both found "no record", both executed, and both created an
        /// order and decremented stock — the exact double-submit the mechanism
        /// exists to prevent. The claim closes that window: the unique index admits
        /// exactly one <see cref="InProgress"/> row, and the loser never reaches the
        /// action.
        /// </summary>
        public string Status { get; set; } = IdempotencyStatus.InProgress;

        /// <summary>
        /// Changes on every claim and takeover, and is configured as a concurrency
        /// token. Reacquiring a stale claim is therefore a single conditional UPDATE
        /// — two instances that both decide a claim is stale cannot both win it,
        /// because the second one's WHERE clause no longer matches.
        /// </summary>
        public string ClaimToken { get; set; } = Guid.NewGuid().ToString("N");

        /// <summary>HTTP status of the original response, replayed verbatim. Null
        /// while the claim is still in progress.</summary>
        public int? StatusCode { get; set; }

        /// <summary>
        /// Serialized original response body, replayed verbatim so a retry is
        /// indistinguishable from the first call.
        ///
        /// Null while in progress, and null once retention has expired the body —
        /// see <c>PaymentIntegrityRetentionJob</c>. A record whose body has been
        /// dropped still prevents re-execution; it just cannot pretend to be the
        /// original response, and says so.
        /// </summary>
        public string? ResponseBody { get; set; }

        /// <summary>True when the original response exceeded the retention ceiling
        /// and was deliberately not stored. Replay refuses rather than inventing a
        /// body.</summary>
        public bool ResponseTruncated { get; set; }

        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        /// <summary>When the current claim was taken (or last reacquired). The lease
        /// is measured from here.</summary>
        public DateTime ClaimedAt { get; set; } = DateTime.UtcNow;

        /// <summary>Set once the action finished and its response was recorded.</summary>
        public DateTime? CompletedAt { get; set; }
    }

    /// <summary>Values for <see cref="IdempotencyRecord.Status"/>.</summary>
    public static class IdempotencyStatus
    {
        /// <summary>Claimed; the action is running (or the process that claimed it
        /// died, which the lease in <see cref="IdempotencyRecord.ClaimedAt"/>
        /// eventually reveals).</summary>
        public const string InProgress = "in_progress";

        /// <summary>The action finished successfully and its response is stored.</summary>
        public const string Completed = "completed";
    }
}
