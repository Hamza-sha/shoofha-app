using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    public class Reel
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string StoreId { get; set; } = null!;
        public string VideoUrl { get; set; } = null!;
        public string? Caption { get; set; }
        public string? AssociatedProductIds { get; set; } // Comma-separated or JSON list
        public int LikesCount { get; set; } = 0;
        public int ViewsCount { get; set; } = 0;
        public string? ThumbColor { get; set; } // Custom style
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public Store Store { get; set; } = null!;
        public ICollection<ReelLike> Likes { get; set; } = new List<ReelLike>();
    }

    public class ReelLike
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string ReelId { get; set; } = null!;
        public string UserId { get; set; } = null!;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        public Reel Reel { get; set; } = null!;
    }
}
