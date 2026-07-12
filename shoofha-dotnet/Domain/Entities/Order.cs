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
        public string Status { get; set; } = "pending"; // pending, processing, shipped, delivered, cancelled
        public string? DeliveryAddress { get; set; }
        public string? Notes { get; set; }
        public string? PaymentMethod { get; set; } // cash_on_delivery, card
        public bool IsPaid { get; set; } = false;
        public string? StripePaymentIntentId { get; set; }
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
