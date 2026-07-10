using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    public class Order
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string UserId { get; set; } = null!;
        public string StoreId { get; set; } = null!;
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
        public int Quantity { get; set; }
        public double Price { get; set; }
        public string? SelectedSize { get; set; }
        public string? SelectedColor { get; set; }

        // Relationships
        public Order Order { get; set; } = null!;
        public Product Product { get; set; } = null!;
    }
}
