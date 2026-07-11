using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    /// <summary>
    /// A switchable Shoofha identity/workspace. Distinct from <see cref="User"/>
    /// (the authenticated human). One User owns/accesses many Accounts through
    /// <see cref="AccountMember"/>. Business Accounts attach a <see cref="Store"/>.
    /// </summary>
    public class Account
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>Display handle as chosen (URL-safe). Uniqueness is enforced on
        /// <see cref="NormalizedUsername"/> for case-insensitive collision safety.</summary>
        public string Username { get; set; } = null!;

        /// <summary>Lowercased/trimmed form of <see cref="Username"/>. The unique key —
        /// prevents "Hamza" and "hamza" from coexisting.</summary>
        public string NormalizedUsername { get; set; } = null!;

        public string DisplayName { get; set; } = null!;
        public string? AvatarUrl { get; set; }
        public string? Bio { get; set; }

        /// <summary>personal | business | creator</summary>
        public string AccountType { get; set; } = "personal";

        /// <summary>active | suspended | deleted</summary>
        public string Status { get; set; } = "active";

        public bool IsVerified { get; set; }
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public ICollection<AccountMember> Members { get; set; } = new List<AccountMember>();
    }

    /// <summary>
    /// Membership edge: which User belongs to which Account and with what role.
    /// The future authoritative authorization source (replacing global User.Role
    /// and Store.OwnerId once every path uses AccountContext).
    /// </summary>
    public class AccountMember
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string AccountId { get; set; } = null!;
        public string UserId { get; set; } = null!;

        /// <summary>owner | admin | manager | staff | viewer</summary>
        public string MembershipRole { get; set; } = "owner";

        /// <summary>active | invited | revoked</summary>
        public string Status { get; set; } = "active";

        public string? InvitedByUserId { get; set; }
        public DateTime JoinedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public Account Account { get; set; } = null!;
        public User User { get; set; } = null!;
    }
}
