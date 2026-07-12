using System;

namespace Shoofha.Domain.Entities
{
    /// <summary>
    /// A server-authoritative checkout snapshot. Prevents trusting client totals and
    /// prevents completing account A's checkout under account B. Totals are computed
    /// from the account's cart at creation; completion re-validates everything.
    /// </summary>
    public class CheckoutSession
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>Owning account — another account (even same user) cannot access/complete it.</summary>
        public string AccountId { get; set; } = null!;

        /// <summary>Hash of the cart contents (product ids + quantities + prices) at creation.
        /// A mismatch at completion means the cart changed → must re-create the session.</summary>
        public string CartFingerprint { get; set; } = null!;

        /// <summary>created | validating | ready | completed | expired | cancelled | failed</summary>
        public string Status { get; set; } = "created";

        public string Currency { get; set; } = "JOD";
        public double Subtotal { get; set; }
        public double Discount { get; set; }
        public double Tax { get; set; }
        public double DeliveryFee { get; set; }
        public double Total { get; set; }

        /// <summary>Client-supplied idempotency key: completing twice with it yields one order set.</summary>
        public string? IdempotencyKey { get; set; }

        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
        public DateTime ExpiresAt { get; set; } = DateTime.UtcNow.AddMinutes(30);
        public string? CompletedOrderIds { get; set; } // CSV of created order ids
    }
}
