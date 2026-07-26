using System;
using System.IO;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Stripe;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Payments;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/payments")]
    public class StripeWebhookController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IConfiguration _config;
        private readonly IRedisCacheService _cache;
        private readonly ILogger<StripeWebhookController> _logger;

        public StripeWebhookController(
            ApplicationDbContext db,
            IConfiguration config,
            IRedisCacheService cache,
            ILogger<StripeWebhookController> logger)
        {
            _db = db;
            _config = config;
            _cache = cache;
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

            Event stripeEvent;
            try
            {
                stripeEvent = EventUtility.ConstructEvent(
                    json, signatureHeader, webhookSecret, throwOnApiVersionMismatch: false);
            }
            catch (StripeException e)
            {
                // Signature failure. Log the fact, not the payload — a rejected body
                // is attacker-controlled and may be large or hostile.
                _logger.LogWarning("[STRIPE] Webhook signature verification failed: {Message}", e.Message);
                return BadRequest();
            }

            // ── Replay / duplicate delivery ───────────────────────────────
            // Stripe retries deliveries and can deliver the same event more than
            // once. Every handler below is written to be idempotent anyway, but
            // short-circuiting on the event id also keeps the logs honest and
            // avoids repeat work.
            if (await AlreadyProcessedAsync(stripeEvent.Id))
            {
                _logger.LogInformation(
                    "[STRIPE] Duplicate delivery of event {EventId} ignored.", stripeEvent.Id);
                return Ok();
            }

            try
            {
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

                await MarkProcessedAsync(stripeEvent.Id);
                return Ok();
            }
            catch (Exception ex)
            {
                // Deliberately NOT marked processed, so Stripe's retry can succeed
                // once the transient cause clears. Internal detail stays in the log.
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
            await _db.SaveChangesAsync();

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

            if (order.Status == "payment_failed") return; // idempotent

            order.Status = "payment_failed";
            order.UpdatedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();

            _logger.LogInformation("[STRIPE] Order {OrderId} marked payment_failed.", order.Id);
        }

        private async Task HandleRefundedAsync(Event stripeEvent)
        {
            if (stripeEvent.Data.Object is not Charge charge) return;

            var intentId = charge.PaymentIntentId;
            if (string.IsNullOrEmpty(intentId)) return;

            var order = await _db.Orders
                .FirstOrDefaultAsync(o => o.StripePaymentIntentId == intentId);
            if (order == null) return;

            if (order.Status == "refunded") return; // idempotent

            order.Status = "refunded";
            order.IsPaid = false;
            order.UpdatedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();

            _logger.LogInformation("[STRIPE] Order {OrderId} marked refunded.", order.Id);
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

        private async Task<bool> AlreadyProcessedAsync(string eventId)
        {
            var seen = await _cache.GetAsync<string>(EventKey(eventId));
            return !string.IsNullOrEmpty(seen);
        }

        private Task MarkProcessedAsync(string eventId) =>
            // 30 days comfortably exceeds Stripe's retry window, after which a
            // redelivery of the same event is not a realistic concern.
            _cache.SetAsync(EventKey(eventId), "1", TimeSpan.FromDays(30));

        private static string EventKey(string eventId) => $"stripe:event:{eventId}";
    }
}
