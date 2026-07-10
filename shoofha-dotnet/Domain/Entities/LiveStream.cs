using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    public class LiveStream
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string StoreId { get; set; } = null!;
        public string Title { get; set; } = null!;
        public string? Description { get; set; }
        public string? StreamKey { get; set; }
        public string? PlaybackUrl { get; set; }
        public string Status { get; set; } = "scheduled"; // scheduled, live, ended
        public int ViewerCount { get; set; } = 0;
        public DateTime? StartedAt { get; set; }
        public DateTime? EndedAt { get; set; }
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public Store Store { get; set; } = null!;
        public ICollection<Auction> Auctions { get; set; } = new List<Auction>();
    }
}
