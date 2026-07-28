using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Stripe;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Domain.Payments;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/payments")]
    public class StripeWebhookController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IConfiguration _config;
        private readonly IRedisCacheService _cache;
        private readonly IStockCompensationService _stock;
        private readonly ILogger<StripeWebhookController> _logger;

        public StripeWebhookController(
            ApplicationDbContext db,
            IConfiguration config,
            IRedisCacheService cache,
            IStockCompensationService stock,
            ILogger<StripeWebhookController> logger)
        {
            _db = db;
            _config = config;
            _cache = cache;
            _stock = stock;
            _logger = logger;
        }

        [HttpPost("webhook")]
        public async Task<IActionResult> Webhook()
        {
            var json = await new StreamReader(HttpContext.Request.Body).ReadToEndAsync();
            var signatureHeader = Request.Headers["Stripe-Signature"];

            // P0-PAY-CONTAINMENT: refuse to process webhooks when no real
            // signing secret is configured. The previous "whsec_placeholder"
            // fallback meant signature verification ran against a known,
            // attacker-guessable constant — a forged payment_intent.succeeded
            // could mark arbitrary orders as paid. Reject outright instead.
            var webhookSecret = _config["Stripe:WebhookSecret"];
            if (string.IsNullOrWhiteSpace(webhookSecret) ||
                webhookSecret.Contains("placeholder"))
            {
                _logger.LogError("[STRIPE] Webhook rejected: signing secret is not configured.");
                return StatusCode(503);
            }

            // An absent header must be rejected HERE. EventUtility.ConstructEvent
            // does not raise StripeException for a missing Stripe-Signature — it
            // dereferences null and throws NullReferenceException, which the catch
            // below did not cover. An unauthenticated caller posting a body with no
            // signature header therefore produced an unhandled 500 and an error-level
            // stack trace instead of a clean 400: a free way to generate noise in the
            // logs, and a misleading signal during an incident.
            if (string.IsNullOrWhiteSpace(signatureHeader))
            {
                _logger.LogWarning("[STRIPE] Webhook rejected: no signature header.");
                return BadRequest();
            }

            Event stripeEvent;
            try
            {
                stripeEvent = EventUtility.ConstructEvent(
                    json, signatureHeader, webhookSecret, throwOnApiVersionMismatch: false);
            }
            catch (Exception e) when (e is StripeException or FormatException or ArgumentException or NullReferenceException)
            {
                // Signature or parse failure. Log the fact, not the payload — a
                // rejected body is attacker-controlled and may be large or hostile.
                // The catch is broad by intent: every malformed-input outcome must
                // be a 400, never a 500, so a hostile body cannot be distinguished
                // from a well-formed one by the status it provokes.
                _logger.LogWarning("[STRIPE] Webhook signature verification failed: {Reason}", e.GetType().Name);
                return BadRequest();
            }

            // ── Replay / duplicate delivery ───────────────────────────────
            // Stripe retries deliveries and can deliver the same event more than
            // once, concurrently, and across instances. The claim below is made in
            // PostgreSQL under a unique key, so exactly one caller can win it —
            // that is a storage guarantee, not an application-timing assumption.
            var claim = await ClaimEventAsync(stripeEvent, HttpContext.RequestAborted);

            switch (claim.Kind)
            {
                case ClaimKind.AlreadyCompleted:
                    // Duplicate-safe success. The effect was applied; saying so is
                    // what stops Stripe retrying forever.
                    _logger.LogInformation(
                        "[STRIPE] Duplicate delivery of completed event {EventId} acknowledged.",
                        stripeEvent.Id);
                    return Ok();

                case ClaimKind.HeldByAnother:
                    // Another delivery holds an UNEXPIRED claim and is working on it
                    // right now. Acknowledging here would be a lie with consequences:
                    // if that other delivery then fails, it releases its claim and
                    // nobody retries, because we already told Stripe the event was
                    // handled. Asking for a retry costs one redelivery and cannot
                    // lose the event.
                    _logger.LogInformation(
                        "[STRIPE] Event {EventId} is being processed by another delivery; asking for a retry.",
                        stripeEvent.Id);
                    return StatusCode(409);

                case ClaimKind.Unavailable:
                    // Could not establish who owns the event. Never guess.
                    _logger.LogError(
                        "[STRIPE] Could not claim event {EventId}; asking for a retry.", stripeEvent.Id);
                    return StatusCode(500);
            }

            var record = claim.Record!;

            try
            {
                // The business change and the completion marker commit TOGETHER
                // where the provider supports it. Committing them separately leaves
                // a window in which the order is updated but the event is not
                // recorded as processed (a retry re-applies it), or the event is
                // recorded but the order change was rolled back (the effect is lost
                // and every retry is discarded as a duplicate).
                await using var tx = await BeginTransactionOrNullAsync(HttpContext.RequestAborted);

                switch (stripeEvent.Type)
                {
                    case Events.PaymentIntentSucceeded:
                        await HandleSucceededAsync(stripeEvent);
                        break;

                    case Events.PaymentIntentPaymentFailed:
                    case Events.PaymentIntentCanceled:
                        await HandleFailedAsync(stripeEvent);
                        break;

                    case Events.ChargeRefunded:
                        await HandleRefundedAsync(stripeEvent);
                        break;

                    default:
                        // Unhandled types are acknowledged, not errored: returning a
                        // failure would make Stripe retry an event we will never act
                        // on, eventually disabling the endpoint.
                        _logger.LogDebug("[STRIPE] Unhandled event type {Type}.", stripeEvent.Type);
                        break;
                }

                await MarkCompletedAsync(record);

                if (tx != null) await tx.CommitAsync(HttpContext.RequestAborted);

                // Cache AFTER the durable record, never instead of it.
                await CacheCompletionAsync(stripeEvent.Id);

                return Ok();
            }
            catch (Exception ex)
            {
                // The claim is released so Stripe's retry can succeed once the
                // transient cause clears. Leaving a claimed-but-incomplete row in
                // place used to swallow the event permanently: every retry looked
                // like a duplicate and the effect was never applied. The lease is
                // the backstop if even this fails.
                await ReleaseClaimAsync(record.Id);

                _logger.LogError(ex,
                    "[STRIPE] Processing failed for event {EventId} ({Type}).",
                    stripeEvent.Id, stripeEvent.Type);
                return StatusCode(500);
            }
        }

        // ─────────────────────────────────────────────────────────────
        //  Handlers
        // ─────────────────────────────────────────────────────────────

        private async Task HandleSucceededAsync(Event stripeEvent)
        {
            if (stripeEvent.Data.Object is not PaymentIntent intent) return;

            var order = await FindOrderAsync(intent);
            if (order == null) return;

            // ── Amount verification ───────────────────────────────────────
            // Never mark an order paid on the strength of an event alone: confirm
            // the processor charged what this order actually costs. Without this a
            // succeeded event for a 1-fils intent could settle a 100-dinar order.
            if (!AmountMatches(order, intent, out var mismatch))
            {
                _logger.LogError(
                    "[STRIPE] Amount mismatch for order {OrderId}: {Mismatch}. Not marking as paid.",
                    order.Id, mismatch);
                return;
            }

            // ── Out-of-order / late delivery ──────────────────────────────
            // A refund or cancellation may already have been processed. A
            // late-arriving success must not resurrect it.
            if (order.Status is "cancelled" or "refunded")
            {
                _logger.LogWarning(
                    "[STRIPE] Late success for order {OrderId} in status {Status}; ignored.",
                    order.Id, order.Status);
                return;
            }

            if (order.IsPaid) return; // already settled — idempotent no-op

            order.IsPaid = true;
            order.Status = "processing";
            order.StripePaymentIntentId ??= intent.Id;
            order.UpdatedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync(HttpContext.RequestAborted);

            // No amounts, no customer data, no payment details — just the fact.
            _logger.LogInformation("[STRIPE] Order {OrderId} marked paid.", order.Id);
        }

        private async Task HandleFailedAsync(Event stripeEvent)
        {
            if (stripeEvent.Data.Object is not PaymentIntent intent) return;

            var order = await FindOrderAsync(intent);
            if (order == null) return;

            // A failure must never un-pay an order that genuinely settled — that
            // could arrive out of order relative to a success.
            if (order.IsPaid)
            {
                _logger.LogWarning(
                    "[STRIPE] Failure event for already-paid order {OrderId}; ignored.", order.Id);
                return;
            }

            var isCancellation = stripeEvent.Type == Events.PaymentIntentCanceled;
            var targetStatus = isCancellation ? "cancelled" : "payment_failed";

            if (order.Status == targetStatus)
            {
                // Idempotent, but still ensure compensation ran — an earlier attempt
                // may have set the status and then failed before restoring stock.
                await _stock.RestoreAsync(order.Id, targetStatus, HttpContext.RequestAborted);
                return;
            }

            order.Status = targetStatus;
            order.UpdatedAt = DateTime.UtcNow;

            // The order will not be fulfilled, so the stock it reserved at creation
            // goes back to the catalogue. Without this the decrement made by
            // OrdersController.CreateOrder was permanent, and the catalogue slowly
            // under-reported availability until items looked sold out while sitting
            // on the shelf.
            //
            // ORDERING AND ATOMICITY. The status change is NOT flushed on its own
            // first. Both changes are made against the same DbContext inside the
            // transaction Webhook() opened, and the trailing SaveChanges below
            // covers whatever the compensation did not already write. One COMMIT
            // therefore decides both: there is no interval in which the order is
            // marked failed while its stock is still held, or the reverse.
            await _stock.RestoreAsync(order.Id, targetStatus, HttpContext.RequestAborted);

            await _db.SaveChangesAsync(HttpContext.RequestAborted);

            _logger.LogInformation("[STRIPE] Order {OrderId} marked {Status}.", order.Id, targetStatus);
        }

        /// <summary>
        /// Applies a refund, distinguishing PARTIAL from FULL.
        ///
        /// WHAT WAS WRONG: this handler set `Status = "refunded"` and
        /// `IsPaid = false` for every `charge.refunded` event, without ever reading
        /// how much was refunded. Stripe emits `charge.refunded` for a PARTIAL
        /// refund too. A 5 JOD goodwill refund on a 100 JOD order therefore marked
        /// the entire order refunded and unpaid, while 95 JOD remained genuinely
        /// captured at the processor. Every downstream consumer — merchant payouts,
        /// order history, reconciliation — then disagreed with the money.
        ///
        /// The three fields Stripe provides are read explicitly:
        ///   * `Amount`          — what was charged, in minor units.
        ///   * `AmountRefunded`  — CUMULATIVE refunded so far, in minor units.
        ///   * `Refunded`        — Stripe's own "is this fully refunded" flag.
        ///
        /// `AmountRefunded` being cumulative is what makes repeated and out-of-order
        /// delivery tractable: the stored value is raised to the highest figure
        /// seen and never lowered, so a late-arriving smaller event cannot undo a
        /// larger refund already recorded.
        /// </summary>
        private async Task HandleRefundedAsync(Event stripeEvent)
        {
            if (stripeEvent.Data.Object is not Charge charge) return;

            var intentId = charge.PaymentIntentId;
            if (string.IsNullOrEmpty(intentId)) return;

            var order = await _db.Orders
                .FirstOrDefaultAsync(o => o.StripePaymentIntentId == intentId);
            if (order == null)
            {
                _logger.LogWarning(
                    "[STRIPE] Refund event for intent with no matching order; ignored.");
                return;
            }

            // Currency sanity: a refund reported in a currency the order was not
            // placed in means the charge has been mapped to the wrong order. Refuse
            // rather than apply an amount whose units we cannot trust.
            if (!string.IsNullOrEmpty(charge.Currency) &&
                !string.Equals(charge.Currency, order.Currency, StringComparison.OrdinalIgnoreCase))
            {
                _logger.LogError(
                    "[STRIPE] Refund currency does not match order {OrderId}; not applied.",
                    order.Id);
                return;
            }

            var refunded = charge.AmountRefunded;

            if (refunded <= 0)
            {
                // A refund event carrying no refunded amount changes nothing.
                _logger.LogInformation(
                    "[STRIPE] Refund event for order {OrderId} with zero amount; no change.",
                    order.Id);
                return;
            }

            // Monotonic. Out-of-order delivery must never reduce what we recorded.
            if (refunded <= order.RefundedMinorUnits && order.Status is "refunded" or "partially_refunded")
            {
                _logger.LogInformation(
                    "[STRIPE] Refund event for order {OrderId} is not newer than recorded state; ignored.",
                    order.Id);
                return;
            }

            order.RefundedMinorUnits = Math.Max(order.RefundedMinorUnits, refunded);

            // Full when Stripe says so, or when the cumulative refund has reached
            // the charged amount. Both are checked: `Refunded` is authoritative,
            // and the amount comparison catches the case where the flag has not yet
            // caught up on an event we received early.
            var isFull = charge.Refunded || (charge.Amount > 0 && refunded >= charge.Amount);

            if (isFull)
            {
                order.Status = "refunded";
                // Nothing remains captured.
                order.IsPaid = false;

                // A fully refunded order will not be fulfilled, so its reserved
                // stock goes back. Idempotent — see StockCompensationService, which
                // joins the transaction Webhook() opened rather than committing
                // separately, so the refund state and the restock land together.
                await _stock.RestoreAsync(order.Id, "full_refund", HttpContext.RequestAborted);
            }
            else
            {
                order.Status = "partially_refunded";

                // IsPaid IS DELIBERATELY LEFT ALONE.
                //
                // The first version of this handler cleared it for every refund,
                // including partial ones, so a 5 JOD goodwill refund on a 100 JOD
                // order reported the whole order unpaid. The fix for that set it to
                // TRUE — which overshot in the other direction: a partial refund
                // does not establish that an order was ever paid. A COD order, or
                // one whose success event has not arrived (or was rejected on an
                // amount mismatch), would be promoted to paid by a refund event.
                // "Some money came back" is not evidence about how much went in.
                //
                // A partial refund changes how much is refunded — recorded above in
                // RefundedMinorUnits — and nothing else. Whatever the payment state
                // was, it stays.
                //
                // Stock is deliberately NOT restored on a partial refund: the event
                // does not say which line items came back, and inferring that from
                // an amount would corrupt inventory. Owner policy decision — see
                // docs/release/RELEASE_GATES.md.
            }

            order.UpdatedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync(HttpContext.RequestAborted);

            _logger.LogInformation(
                "[STRIPE] Order {OrderId} refund applied: status {Status}.",
                order.Id, order.Status);
        }

        // ─────────────────────────────────────────────────────────────
        //  Helpers
        // ─────────────────────────────────────────────────────────────

        /// <summary>
        /// Resolves the order from intent metadata, falling back to the stored
        /// intent id. The metadata lookup alone is not enough: metadata is set at
        /// creation time and an intent created by an older build may not carry it.
        /// </summary>
        private async Task<Domain.Entities.Order?> FindOrderAsync(PaymentIntent intent)
        {
            if (intent.Metadata != null &&
                intent.Metadata.TryGetValue("order_id", out var orderId) &&
                !string.IsNullOrEmpty(orderId))
            {
                var byMetadata = await _db.Orders.FirstOrDefaultAsync(o => o.Id == orderId);
                if (byMetadata != null) return byMetadata;
            }

            return await _db.Orders.FirstOrDefaultAsync(o => o.StripePaymentIntentId == intent.Id);
        }

        /// <summary>
        /// Confirms the intent's amount and currency match the order.
        ///
        /// Compares in MINOR UNITS, which is the only representation both sides
        /// agree on exactly. Converting the order total to minor units also picks up
        /// the JOD three-decimal handling from PaymentCurrency rather than assuming
        /// hundredths.
        /// </summary>
        private static bool AmountMatches(
            Domain.Entities.Order order, PaymentIntent intent, out string mismatch)
        {
            mismatch = "";

            var intentCurrency = intent.Currency ?? "";
            if (!string.Equals(intentCurrency, order.Currency, StringComparison.OrdinalIgnoreCase))
            {
                mismatch = $"currency {intentCurrency} != {order.Currency}";
                return false;
            }

            long expected;
            try
            {
                expected = PaymentCurrency.ToMinorUnits((decimal)order.Total, order.Currency);
            }
            catch (Exception ex)
            {
                mismatch = $"order total not convertible ({ex.GetType().Name})";
                return false;
            }

            if (intent.Amount != expected)
            {
                // Values are order-scoped, not cardholder data, so logging the
                // comparison is safe and is what makes a mismatch diagnosable.
                mismatch = $"amount {intent.Amount} != expected {expected} minor units";
                return false;
            }

            return true;
        }

        // ─────────────────────────────────────────────────────────────
        //  Deduplication
        // ─────────────────────────────────────────────────────────────

        internal enum ClaimKind
        {
            /// <summary>This delivery owns the event and must process it.</summary>
            Owned,

            /// <summary>Already processed to completion. Acknowledge.</summary>
            AlreadyCompleted,

            /// <summary>Another delivery holds an unexpired claim. Ask for a retry.</summary>
            HeldByAnother,

            /// <summary>Ownership could not be established. Ask for a retry.</summary>
            Unavailable
        }

        internal readonly record struct EventClaim(ClaimKind Kind, ProcessedWebhookEvent? Record);

        /// <summary>
        /// How long a claim is honoured before the claiming process is presumed dead.
        ///
        /// A webhook handler is a single short transaction, so anything still
        /// unfinished after this has not merely been slow. The value is well under
        /// Stripe's retry schedule, so a crashed delivery is recovered by an ordinary
        /// retry rather than needing manual intervention.
        /// </summary>
        private TimeSpan ClaimLease
        {
            get
            {
                var configured = _config.GetValue<double?>("Stripe:WebhookClaimLeaseSeconds");
                return TimeSpan.FromSeconds(configured is > 0 ? configured.Value : 300);
            }
        }

        /// <summary>
        /// Establishes who processes an event.
        ///
        /// WHY THIS IS NOT IN REDIS: deduplication used to be a Redis GET/SET, which
        /// made a CACHE the source of truth for whether money had already been
        /// applied to an order. Redis here is configured as a cache — it can be
        /// evicted under memory pressure, flushed, or restarted empty, and the
        /// compose file does not guarantee a shared instance across replicas. Every
        /// one of those turns "already processed" into "never seen", and Stripe
        /// retries aggressively. A re-delivered `charge.refunded` would refund the
        /// order twice. The INSERT below is the guarantee: the event id is the
        /// primary key, so two concurrent deliveries both attempt it and the database
        /// admits exactly one.
        ///
        /// WHY THE ROW'S EXISTENCE IS NOT ENOUGH. The previous version treated any
        /// existing row as "already processed". A row is written BEFORE processing,
        /// so a process that died after claiming and before finishing left a row that
        /// said "handled" about work that had never happened. Every Stripe retry then
        /// matched it and was discarded as a duplicate — the event was lost forever,
        /// silently, and the more reliably Stripe retried the more thoroughly it was
        /// suppressed.
        ///
        /// Completion is now what marks an event handled, and an incomplete claim is
        /// bounded by a lease. Past the lease the claim is reacquired under a
        /// concurrency token, so exactly one of several instances that all judge it
        /// stale takes it.
        /// </summary>
        private async Task<EventClaim> ClaimEventAsync(
            Event stripeEvent, CancellationToken cancellationToken)
        {
            // Optional cache fast path. It is written only AFTER completion, so a hit
            // means "definitely completed". It is never used to say "definitely new".
            var cached = await _cache.GetAsync<string>(EventKey(stripeEvent.Id));
            if (!string.IsNullOrEmpty(cached))
                return new EventClaim(ClaimKind.AlreadyCompleted, null);

            for (var attempt = 0; attempt < 3; attempt++)
            {
                var existing = await _db.ProcessedWebhookEvents
                    .FirstOrDefaultAsync(e => e.Id == stripeEvent.Id, cancellationToken);

                if (existing == null)
                {
                    var inserted = await TryInsertClaimAsync(stripeEvent, cancellationToken);
                    if (inserted != null) return new EventClaim(ClaimKind.Owned, inserted);

                    continue;   // lost the insert race — re-read and re-decide
                }

                if (existing.CompletedAt != null)
                    return new EventClaim(ClaimKind.AlreadyCompleted, existing);

                if (DateTime.UtcNow - existing.ClaimedAt < ClaimLease)
                    return new EventClaim(ClaimKind.HeldByAnother, existing);

                var reacquired = await TryReacquireAsync(existing, cancellationToken);
                if (reacquired != null)
                {
                    _logger.LogWarning(
                        "[STRIPE] Reacquired an abandoned claim on event {EventId}; reprocessing.",
                        stripeEvent.Id);
                    return new EventClaim(ClaimKind.Owned, reacquired);
                }

                _db.ChangeTracker.Clear();
            }

            return new EventClaim(ClaimKind.Unavailable, null);
        }

        private async Task<ProcessedWebhookEvent?> TryInsertClaimAsync(
            Event stripeEvent, CancellationToken cancellationToken)
        {
            var record = new ProcessedWebhookEvent
            {
                Id = stripeEvent.Id,
                EventType = stripeEvent.Type ?? "unknown",
                ClaimedAt = DateTime.UtcNow
            };

            try
            {
                _db.ProcessedWebhookEvents.Add(record);
                await _db.SaveChangesAsync(cancellationToken);
                return record;
            }
            catch (Exception ex) when (ex is DbUpdateException or InvalidOperationException)
            {
                // Lost the race: another delivery (or another instance) claimed this
                // event between the read and the insert. The database rejected the
                // duplicate key — that rejection, not our timing, is the guarantee.
                Detach();
                return null;
            }
        }

        /// <summary>
        /// Takes over an abandoned claim with one conditional UPDATE.
        ///
        /// <c>ClaimToken</c> is a concurrency token, so EF puts the value that was
        /// read into the WHERE clause. Several instances may all decide the claim is
        /// stale; exactly one UPDATE matches a row and the rest stand down. Without
        /// this, "recover stale claims" would itself become a way to process one
        /// event twice.
        /// </summary>
        private async Task<ProcessedWebhookEvent?> TryReacquireAsync(
            ProcessedWebhookEvent existing, CancellationToken cancellationToken)
        {
            existing.ClaimToken = Guid.NewGuid().ToString("N");
            existing.ClaimedAt = DateTime.UtcNow;
            existing.CompletedAt = null;

            try
            {
                await _db.SaveChangesAsync(cancellationToken);
                return existing;
            }
            catch (Exception ex) when (ex is DbUpdateConcurrencyException or DbUpdateException)
            {
                return null;
            }
        }

        /// <summary>Marks the event handled. Called INSIDE the business transaction,
        /// so "the order changed" and "the event was processed" become true at the
        /// same instant or not at all.</summary>
        private async Task MarkCompletedAsync(ProcessedWebhookEvent record)
        {
            record.CompletedAt = DateTime.UtcNow;
            record.ClaimToken = Guid.NewGuid().ToString("N");
            await _db.SaveChangesAsync(HttpContext.RequestAborted);
        }

        /// <summary>Records completion in the cache AFTER the durable write has
        /// committed. 30 days comfortably exceeds Stripe's retry window.</summary>
        private async Task CacheCompletionAsync(string eventId)
        {
            try
            {
                await _cache.SetAsync(EventKey(eventId), "1", TimeSpan.FromDays(30));
            }
            catch (Exception ex)
            {
                // The cache is an optimisation, not the record. A failure here must
                // never turn a processed event into a failed delivery.
                _logger.LogWarning(ex,
                    "[STRIPE] Could not cache completion for event {EventId}.", eventId);
            }
        }

        /// <summary>Drops the claim after a failed handler so a Stripe retry is not
        /// mistaken for a duplicate and silently discarded.</summary>
        private async Task ReleaseClaimAsync(string eventId)
        {
            try
            {
                // The failed handler may have left modified entities tracked; the
                // transaction that would have written them has rolled back. Clearing
                // first stops the release from re-attempting that half-finished work.
                _db.ChangeTracker.Clear();

                var row = await _db.ProcessedWebhookEvents
                    .FirstOrDefaultAsync(e => e.Id == eventId);

                if (row != null && row.CompletedAt == null)
                {
                    _db.ProcessedWebhookEvents.Remove(row);
                    await _db.SaveChangesAsync();
                }
            }
            catch (Exception ex)
            {
                // Best effort, and no longer permanent: the lease expires an
                // unreleased claim, so the worst case is a delayed retry rather than
                // a lost event. Recorded rather than hidden.
                _logger.LogError(ex,
                    "[STRIPE] Could not release claim for event {EventId}; the lease will expire it.",
                    eventId);
            }
        }

        private void Detach()
        {
            foreach (var entry in _db.ChangeTracker.Entries<ProcessedWebhookEvent>().ToList())
                entry.State = EntityState.Detached;
        }

        /// <summary>
        /// Starts a transaction where the provider supports one.
        ///
        /// Returns null under the in-memory provider rather than failing: the unit
        /// tests exercise the decision logic and are single-threaded, while
        /// PostgreSQL — where this actually runs — always yields a real transaction.
        /// Swallowing the difference here keeps the production path honest instead of
        /// weakening it to match a test double.
        /// </summary>
        private async Task<Microsoft.EntityFrameworkCore.Storage.IDbContextTransaction?>
            BeginTransactionOrNullAsync(CancellationToken cancellationToken)
        {
            try
            {
                return await _db.Database.BeginTransactionAsync(cancellationToken);
            }
            catch (InvalidOperationException)
            {
                return null;
            }
        }

        private static string EventKey(string eventId) => $"stripe:event:{eventId}";
    }
}
