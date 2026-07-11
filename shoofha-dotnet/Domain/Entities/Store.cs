using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    public class Store
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>Legacy created-by / owner (kept for back-compat + migration safety).
        /// Authorization is migrating to the owning Business Account's membership.</summary>
        public string OwnerId { get; set; } = null!;

        /// <summary>The owning Business <see cref="Account"/>. Nullable during the
        /// multi-account backfill; becomes required + unique in a later step once every
        /// Store is linked (see docs/platform/DATA_MIGRATION_PLAN).</summary>
        public string? AccountId { get; set; }
        public string Name { get; set; } = null!;
        public string Slug { get; set; } = null!;
        public string? Description { get; set; }
        public string Category { get; set; } = null!; // fashion, food, tech, beauty...
        public string? Phone { get; set; }
        public string? LogoUrl { get; set; }
        public string? CoverUrl { get; set; }
        public double Rating { get; set; } = 0.0;
        public int RatingCount { get; set; } = 0;
        public double? Latitude { get; set; }
        public double? Longitude { get; set; }
        public bool IsActive { get; set; } = true;
        public bool IsFeatured { get; set; } = false;

        // Verification metadata
        public string VerificationStatus { get; set; } = "draft"; // draft, pending, approved, rejected
        public string? CommercialRegisterUrl { get; set; }
        public string? NationalIdUrl { get; set; }
        public string? Iban { get; set; }
        public string? IbanHolderName { get; set; }

        public DateTime? SubmittedAt { get; set; }
        public DateTime? VerifiedAt { get; set; }
        public string? VerifiedBy { get; set; } // admin user id
        public string? RejectionReason { get; set; }
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public User Owner { get; set; } = null!;
        public ICollection<Product> Products { get; set; } = new List<Product>();
        public ICollection<Reel> Reels { get; set; } = new List<Reel>();
        public ICollection<StoreFollow> Followers { get; set; } = new List<StoreFollow>();
    }

    public class StoreFollow
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>Legacy compatibility/audit follower. Authoritative follower is
        /// <see cref="FollowerAccountId"/>.</summary>
        public string UserId { get; set; } = null!;

        /// <summary>The Account that follows the store. Nullable during backfill.</summary>
        public string? FollowerAccountId { get; set; }

        public string StoreId { get; set; } = null!;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        public Store Store { get; set; } = null!;
    }
}
