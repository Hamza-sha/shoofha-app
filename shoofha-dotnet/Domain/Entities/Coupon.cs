using System;

namespace Shoofha.Domain.Entities
{
    public class Coupon
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string Code { get; set; } = null!;
        public string DiscountType { get; set; } = "percentage"; // percentage, fixed
        public double DiscountValue { get; set; }
        public int MaxUses { get; set; } = 100;
        public int UsesCount { get; set; } = 0;
        public DateTime ExpiryDate { get; set; }
        public bool IsActive { get; set; } = true;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    }
}
