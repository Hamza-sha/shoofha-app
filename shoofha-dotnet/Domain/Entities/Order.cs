using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    public class Order
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>Legacy compatibility/audit buyer. Authoritative buyer identity is
        /// <see cref="BuyerAccountId"/>.</summary>
        public string UserId { get; set; } = null!;

        /// <summary>The buyer Account that placed this order. Nullable during backfill.</summary>
        public string? BuyerAccountId { get; set; }

        /// <summary>Immutable snapshots so order history survives account/store/product rename or
        /// deletion, and price/fee/currency changes. Never recomputed after creation.</summary>
        public string? BuyerDisplayName { get; set; }
        public string? BuyerPhone { get; set; }
        public string? StoreName { get; set; }

        public string StoreId { get; set; } = null!;
        public string Currency { get; set; } = "JOD";
        public double Subtotal { get; set; }
        public double Discount { get; set; }
        public double Tax { get; set; }
        public double DeliveryFee { get; set; }
        public double Total { get; set; }
        /// <summary>
        /// pending, processing, shipped, delivered, cancelled,
        /// payment_failed, partially_refunded, refunded.
        ///
        /// `partially_refunded` exists because the previous refund handler collapsed
        /// every refund into `refunded` + `IsPaid = false`. A 5 JOD refund on a
        /// 100 JOD order therefore recorded the whole order as unpaid and fully
        /// refunded, while 95 JOD remained genuinely captured at the processor.
        /// </summary>
        public string Status { get; set; } = "pending";
        public string? DeliveryAddress { get; set; }
        public string? Notes { get; set; }
        public string? PaymentMethod { get; set; } // cash_on_delivery, card

        /// <summary>
        /// True while ANY part of the payment remains captured.
        ///
        /// A partial refund therefore leaves this TRUE — money is still held
        /// against this order. Only a full refund clears it.
        /// </summary>
        public bool IsPaid { get; set; } = false;

        public string? StripePaymentIntentId { get; set; }

        /// <summary>
        /// Total refunded so far, in MINOR UNITS of <see cref="Currency"/>
        /// (fils for JOD — a three-decimal currency, so 1 JOD = 1000).
        ///
        /// Integer minor units, not <c>double</c>: this is the amount an accountant
        /// would reconcile against the processor, and it must be exact. The rest of
        /// the money surface is still `double` and is tracked separately as a
        /// migration blocker; this field deliberately does not add to that debt.
        ///
        /// Monotonic. Refund webhooks may arrive repeatedly and out of order, and
        /// Stripe reports the CUMULATIVE `AmountRefunded` on the charge, so this is
        /// only ever raised to the highest value seen — never lowered by a
        /// late-arriving earlier event.
        /// </summary>
        public long RefundedMinorUnits { get; set; } = 0;

        /// <summary>
        /// When stock reserved by this order was returned to the catalogue.
        ///
        /// Null means "not yet restored". This is the idempotency token for stock
        /// compensation: several events can independently conclude an order will
        /// not be fulfilled (payment failure, cancellation, full refund), and
        /// without a marker each one would increment stock again, inventing
        /// inventory that does not exist.
        /// </summary>
        public DateTime? StockRestoredAt { get; set; }

        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public User User { get; set; } = null!;
        public Store Store { get; set; } = null!;
        public ICollection<OrderItem> Items { get; set; } = new List<OrderItem>();
    }

    public class OrderItem
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string OrderId { get; set; } = null!;
        public string ProductId { get; set; } = null!;
        /// <summary>Snapshots at purchase (survive product deletion/rename/price change).</summary>
        public string? ProductName { get; set; }
        public string? ProductImageUrl { get; set; }
        public int Quantity { get; set; }
        public double Price { get; set; }            // unit price snapshot
        public double LineTotal { get; set; }        // Price * Quantity snapshot
        public string? SelectedSize { get; set; }
        public string? SelectedColor { get; set; }

        // Relationships
        public Order Order { get; set; } = null!;
        public Product Product { get; set; } = null!;
    }
}
