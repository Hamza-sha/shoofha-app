using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class NotificationDto
    {
        public string Id { get; set; } = null!;
        public string Type { get; set; } = null!;
        public string Title { get; set; } = null!;
        public string Body { get; set; } = null!;
        public string? EntityType { get; set; }
        public string? EntityId { get; set; }
        public string? DeepLinkRoute { get; set; }
        public string Priority { get; set; } = "normal";
        public bool IsRead { get; set; }
        public DateTime CreatedAt { get; set; }
        public DateTime? ReadAt { get; set; }
    }

    public class NotificationListResponseDto
    {
        public List<NotificationDto> Items { get; set; } = new();
        public int Total { get; set; }
        public int UnreadCount { get; set; }
        public int Page { get; set; }
        public int PerPage { get; set; }
    }
}
