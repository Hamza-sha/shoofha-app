using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    /// <summary>Safe public identity of an account (never User email/phone).</summary>
    public class SafeAccountIdentityDto
    {
        public string AccountId { get; set; } = null!;
        public string Username { get; set; } = null!;
        public string DisplayName { get; set; } = null!;
        public string? AvatarUrl { get; set; }
        public string AccountType { get; set; } = null!;
        public bool IsVerified { get; set; }
    }

    public class ConversationDto
    {
        public string Id { get; set; } = null!;
        public string Type { get; set; } = null!;
        public string Status { get; set; } = null!;
        public SafeAccountIdentityDto? Counterpart { get; set; }
        public string? LastMessage { get; set; }
        public DateTime? LastMessageAt { get; set; }
        public int UnreadCount { get; set; }
        public bool Muted { get; set; }
    }

    public class MessageDto
    {
        public string Id { get; set; } = null!;
        public string ConversationId { get; set; } = null!;
        public string? SenderAccountId { get; set; }
        public SafeAccountIdentityDto? Sender { get; set; }
        public string MessageType { get; set; } = "text";
        public string Text { get; set; } = null!;
        public string? ReplyToMessageId { get; set; }
        public string Status { get; set; } = "sent";
        public bool IsMine { get; set; }
        public DateTime CreatedAt { get; set; }
    }

    public class CreateConversationRequestDto
    {
        public string StoreId { get; set; } = null!;
    }

    public class SendMessageRequestDto
    {
        public string Text { get; set; } = null!;
        public string? MessageType { get; set; }
        public string? ReplyToMessageId { get; set; }
    }
}
