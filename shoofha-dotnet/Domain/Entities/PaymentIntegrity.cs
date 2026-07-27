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

        /// <summary>When this deployment claimed the event.</summary>
        public DateTime ClaimedAt { get; set; } = DateTime.UtcNow;

        /// <summary>Set once the handler finished successfully. A claimed-but-not-
        /// completed row means processing failed after the claim; the webhook
        /// returned a non-2xx so Stripe will retry, and the retry is allowed to
        /// re-run because the handlers themselves are idempotent.</summary>
        public DateTime? CompletedAt { get; set; }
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
        /// (AccountId, Key) — see the model configuration.</summary>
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

        /// <summary>HTTP status of the original response, replayed verbatim.</summary>
        public int StatusCode { get; set; }

        /// <summary>Serialized original response body, replayed verbatim so a
        /// retry is indistinguishable from the first call.</summary>
        public string ResponseBody { get; set; } = null!;

        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    }
}
