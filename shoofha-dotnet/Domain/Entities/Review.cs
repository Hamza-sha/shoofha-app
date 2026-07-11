using System;

namespace Shoofha.Domain.Entities
{
    public class Review
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>Legacy compatibility/audit author. Authoritative author is
        /// <see cref="AuthorAccountId"/> (public identity shown is the Account's).</summary>
        public string UserId { get; set; } = null!;

        /// <summary>The Account that authored the review. Nullable during backfill.</summary>
        public string? AuthorAccountId { get; set; }

        public string StoreId { get; set; } = null!;
        public string? ProductId { get; set; }
        public double Rating { get; set; }
        public string Comment { get; set; } = null!;
        public string? VideoUrl { get; set; }
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public User User { get; set; } = null!;
        public Store Store { get; set; } = null!;
        public Product? Product { get; set; }
    }
}
