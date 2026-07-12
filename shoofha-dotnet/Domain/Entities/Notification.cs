using System;

namespace Shoofha.Domain.Entities
{
    public class Notification
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>The Account this notification targets. One record per Account event;
        /// delivery fans out to that account's members' devices. Nullable during backfill.</summary>
        public string? RecipientAccountId { get; set; }
        /// <summary>Account that triggered it (e.g. the buyer/store), when applicable.</summary>
        public string? TriggeringAccountId { get; set; }

        /// <summary>Legacy compat/audit recipient user.</summary>
        public string UserId { get; set; } = null!;

        public string Type { get; set; } = "general"; // order | message | social | store_op | verification | general
        public string Title { get; set; } = null!;
        public string Body { get; set; } = null!;
        public string? EntityType { get; set; }
        public string? EntityId { get; set; }
        public string? DeepLinkRoute { get; set; }
        public string Priority { get; set; } = "normal"; // low | normal | high
        public string? Payload { get; set; } // JSON metadata (strict allowed schema; never secrets/message text)
        public bool IsRead { get; set; } = false;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
        public DateTime? ReadAt { get; set; }

        // Relationships
        public User User { get; set; } = null!;
    }
}
