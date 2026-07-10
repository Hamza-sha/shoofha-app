using System;

namespace Shoofha.Domain.Entities
{
    public class AffiliateLink
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string InfluencerId { get; set; } = null!;
        public string ProductId { get; set; } = null!;
        public string Code { get; set; } = null!; // Unique slug code
        public int ClicksCount { get; set; } = 0;
        public int SalesCount { get; set; } = 0;
        public double RevenueGenerated { get; set; } = 0.0;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public User Influencer { get; set; } = null!;
        public Product Product { get; set; } = null!;
    }
}
