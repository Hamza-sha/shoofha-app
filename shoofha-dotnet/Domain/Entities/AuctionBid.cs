using System;

namespace Shoofha.Domain.Entities
{
    public class AuctionBid
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string AuctionId { get; set; } = null!;
        public string UserId { get; set; } = null!;
        public double Amount { get; set; }
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public Auction Auction { get; set; } = null!;
        public User User { get; set; } = null!;
    }
}
