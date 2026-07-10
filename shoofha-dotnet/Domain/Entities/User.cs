using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    public class User
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string? Phone { get; set; }
        public string Name { get; set; } = null!;
        public string? Email { get; set; }
        public string PasswordHash { get; set; } = null!;
        public string? AvatarUrl { get; set; }
        public string? Bio { get; set; }
        public string? Interests { get; set; } // JSON list: '["cat1", "cat2"]'
        public bool IsActive { get; set; } = true;
        public bool IsVerified { get; set; } = false;
        public string Role { get; set; } = "user"; // user, merchant, admin
        public string? FcmToken { get; set; }
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public Store? Store { get; set; }
        public ICollection<CartItem> CartItems { get; set; } = new List<CartItem>();
        public ICollection<Order> Orders { get; set; } = new List<Order>();
        public ICollection<Notification> Notifications { get; set; } = new List<Notification>();
    }
}
