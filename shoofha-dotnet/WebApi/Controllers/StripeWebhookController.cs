using System;
using System.IO;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Stripe;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/payments")]
    public class StripeWebhookController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IConfiguration _config;

        public StripeWebhookController(ApplicationDbContext db, IConfiguration config)
        {
            _db = db;
            _config = config;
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
                Console.WriteLine("[STRIPE] Webhook rejected: signing secret is not configured.");
                return StatusCode(503);
            }

            try
            {
                var stripeEvent = EventUtility.ConstructEvent(json, signatureHeader, webhookSecret, throwOnApiVersionMismatch: false);

                if (stripeEvent.Type == Events.PaymentIntentSucceeded)
                {
                    var paymentIntent = stripeEvent.Data.Object as PaymentIntent;
                    if (paymentIntent != null && paymentIntent.Metadata.TryGetValue("order_id", out var orderId))
                    {
                        var order = await _db.Orders.FirstOrDefaultAsync(o => o.Id == orderId);
                        if (order != null)
                        {
                            order.IsPaid = true;
                            order.Status = "processing";
                            order.UpdatedAt = DateTime.UtcNow;
                            await _db.SaveChangesAsync();
                            Console.WriteLine($"[PAYMENT SUCCESS] Order {orderId} marked as paid successfully.");
                        }
                    }
                }

                return Ok();
            }
            catch (StripeException e)
            {
                Console.WriteLine($"[STRIPE ERROR] Webhook signature verification failed: {e.Message}");
                return BadRequest();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[WEBHOOK ERROR] Internal processing failed: {ex.Message}");
                return StatusCode(500);
            }
        }
    }
}
