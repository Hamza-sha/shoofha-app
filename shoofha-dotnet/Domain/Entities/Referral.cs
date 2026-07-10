using System;

namespace Shoofha.Domain.Entities
{
    public class Referral
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string ReferrerId { get; set; } = null!;
        public string ReferredId { get; set; } = null!;
        public string Code { get; set; } = null!;
        public string Status { get; set; } = "pending"; // pending, completed
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public User Referrer { get; set; } = null!;
        public User Referred { get; set; } = null!;
    }
}
