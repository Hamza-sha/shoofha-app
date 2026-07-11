using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    /// <summary>An account the user can access, with their effective role + permissions.</summary>
    public class AccountListItemDto
    {
        public string Id { get; set; } = null!;
        public string Username { get; set; } = null!;
        public string DisplayName { get; set; } = null!;
        public string? AvatarUrl { get; set; }
        public string AccountType { get; set; } = null!;
        public string Status { get; set; } = null!;
        public bool IsVerified { get; set; }
        public string MembershipRole { get; set; } = null!;
        public List<string> Permissions { get; set; } = new();
        public bool IsActive { get; set; } // is this the user's current active account
        // Unread counts intentionally nullable — omitted until truthfully implemented.
        public int? UnreadMessagesCount { get; set; }
        public int? UnreadNotificationsCount { get; set; }
    }

    /// <summary>Safe single-account view (no member list, no private identity).</summary>
    public class AccountDto
    {
        public string Id { get; set; } = null!;
        public string Username { get; set; } = null!;
        public string DisplayName { get; set; } = null!;
        public string? AvatarUrl { get; set; }
        public string? Bio { get; set; }
        public string AccountType { get; set; } = null!;
        public string Status { get; set; } = null!;
        public bool IsVerified { get; set; }
        public DateTime CreatedAt { get; set; }
    }

    /// <summary>The validated active-account context returned to the client.</summary>
    public class AccountContextDto
    {
        public string AccountId { get; set; } = null!;
        public string Username { get; set; } = null!;
        public string DisplayName { get; set; } = null!;
        public string? AvatarUrl { get; set; }
        public string AccountType { get; set; } = null!;
        public string Status { get; set; } = null!;
        public bool IsVerified { get; set; }
        public string MembershipRole { get; set; } = null!;
        public bool IsOwner { get; set; }
        public List<string> Permissions { get; set; } = new();
    }

    public class CreateAccountRequestDto
    {
        public string AccountType { get; set; } = "personal"; // personal | business | creator
        public string? Username { get; set; }                 // optional; auto-generated if absent
        public string? DisplayName { get; set; }
        public string? Bio { get; set; }
        public string? AvatarUrl { get; set; }
        public bool SetActive { get; set; }                   // make this the active account on create
    }

    public class SetActiveAccountRequestDto
    {
        public string AccountId { get; set; } = null!;
    }
}
