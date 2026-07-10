using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Entities
{
    public class Conversation
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string StoreId { get; set; } = null!;
        public string UserId { get; set; } = null!;
        public string StoreName { get; set; } = null!;
        public string CustomerName { get; set; } = null!;
        public string? LastMessage { get; set; }
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public ICollection<Message> Messages { get; set; } = new List<Message>();
    }

    public class Message
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string ConversationId { get; set; } = null!;
        public string SenderId { get; set; } = null!;
        public string Text { get; set; } = null!;
        public bool IsMe { get; set; } = false; // Note: client sets this dynamically, but we keep in model if current DB does
        public bool IsRead { get; set; } = false;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public Conversation Conversation { get; set; } = null!;
    }
}
