using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    public class Auction
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string LiveStreamId { get; set; } = null!;
        public string ProductId { get; set; } = null!;
        public double StartPrice { get; set; }
        public double CurrentHighestBid { get; set; }
        public string? HighestBidderId { get; set; }
        public string Status { get; set; } = "active"; // active, completed, expired
        public DateTime EndsAt { get; set; }
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public LiveStream LiveStream { get; set; } = null!;
        public Product Product { get; set; } = null!;
        public User? HighestBidder { get; set; }
        public ICollection<AuctionBid> Bids { get; set; } = new List<AuctionBid>();
    }
}
