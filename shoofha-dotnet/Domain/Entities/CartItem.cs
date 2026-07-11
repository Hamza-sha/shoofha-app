using System;

namespace Shoofha.Domain.Entities
{
    public class CartItem
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>Legacy compatibility/audit owner. Authoritative cart ownership is
        /// <see cref="AccountId"/> (the active shopping Account).</summary>
        public string UserId { get; set; } = null!;

        /// <summary>Owning Account (one active cart per Account). Nullable during backfill.</summary>
        public string? AccountId { get; set; }

        public string ProductId { get; set; } = null!;
        public int Quantity { get; set; } = 1;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public User User { get; set; } = null!;
        public Product Product { get; set; } = null!;
    }
}
