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
        public string Role { get; set; } = "user"; // user, merchant, admin (back-compat; authz migrating to AccountMember)
        public string? FcmToken { get; set; }

        /// <summary>The user's currently-active Account, persisted for cross-device
        /// continuity. Nullable during multi-account migration/backfill.</summary>
        public string? LastActiveAccountId { get; set; }

        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        // NOTE: a User may own Stores across multiple Business Accounts, so there is no
        // single User.Store navigation. Ownership is via Store.AccountId (+ legacy Store.OwnerId).
        public ICollection<CartItem> CartItems { get; set; } = new List<CartItem>();
        public ICollection<Order> Orders { get; set; } = new List<Order>();
        public ICollection<Notification> Notifications { get; set; } = new List<Notification>();
    }
}
