using System;

namespace Shoofha.Domain.Entities
{
    public class AnalyticsEvent
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string? UserId { get; set; }
        public string? StoreId { get; set; }
        public string? ProductId { get; set; }
        public string EventType { get; set; } = null!; // product_viewed, added_to_cart, checkout_completed, etc.
        public string? Payload { get; set; } // JSON metadata
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public User? User { get; set; }
        public Store? Store { get; set; }
        public Product? Product { get; set; }
    }
}
