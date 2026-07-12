using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    public class Conversation
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();

        /// <summary>direct_account | buyer_store | support</summary>
        public string ConversationType { get; set; } = "buyer_store";
        public string Status { get; set; } = "active"; // active | archived | closed

        // Legacy fields (kept for compat/backfill). Ownership is now via ConversationParticipant.
        public string StoreId { get; set; } = null!;
        public string UserId { get; set; } = null!;
        public string StoreName { get; set; } = null!;
        public string CustomerName { get; set; } = null!;

        public string? LastMessage { get; set; }
        public DateTime? LastMessageAt { get; set; }
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public ICollection<Message> Messages { get; set; } = new List<Message>();
        public ICollection<ConversationParticipant> Participants { get; set; } = new List<ConversationParticipant>();
    }

    /// <summary>Account-scoped membership in a conversation. The active Account is the
    /// public/commercial messaging identity; a User participates only through an Account.</summary>
    public class ConversationParticipant
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string ConversationId { get; set; } = null!;
        public string AccountId { get; set; } = null!;
        public string ParticipantRole { get; set; } = "buyer"; // buyer | seller | support
        public DateTime JoinedAt { get; set; } = DateTime.UtcNow;
        public DateTime? LeftAt { get; set; }
        public string? LastReadMessageId { get; set; }
        public DateTime? LastReadAt { get; set; }
        public bool IsMuted { get; set; }
        public string Status { get; set; } = "active"; // active | left

        public Conversation Conversation { get; set; } = null!;
    }

    public class Message
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string ConversationId { get; set; } = null!;

        /// <summary>Public sender identity = the Account. Server-set, never from the client.</summary>
        public string? SenderAccountId { get; set; }
        /// <summary>Audit only — never the public sender identity.</summary>
        public string SenderId { get; set; } = null!; // legacy SenderUserId

        public string MessageType { get; set; } = "text"; // text | image | ...
        public string Text { get; set; } = null!;
        public string? ReplyToMessageId { get; set; }
        public bool IsMe { get; set; } = false; // legacy; ignored (client-derived)
        public bool IsRead { get; set; } = false; // legacy coarse flag
        public string Status { get; set; } = "sent"; // sent | edited | deleted
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
        public DateTime? EditedAt { get; set; }
        public DateTime? DeletedAt { get; set; }

        public Conversation Conversation { get; set; } = null!;
    }
}
