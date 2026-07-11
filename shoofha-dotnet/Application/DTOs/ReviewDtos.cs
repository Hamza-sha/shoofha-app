using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class ReviewCreateDto
    {
        public string OrderId { get; set; } = null!;
        public string StoreId { get; set; } = null!;
        public string? ProductId { get; set; }
        public double Rating { get; set; }
        public string Comment { get; set; } = null!;
        public string? VideoUrl { get; set; }
    }

    public class ReviewResponseDto
    {
        public string Id { get; set; } = null!;
        // Safe public AUTHOR identity = the Account's (never the User's email/phone).
        public string? AuthorAccountId { get; set; }
        public string? AuthorUsername { get; set; }
        public string? AuthorType { get; set; }
        public bool AuthorVerified { get; set; }
        // Back-compat display fields (map to the account's display name / avatar).
        public string UserId { get; set; } = null!;
        public string UserName { get; set; } = null!;
        public string? UserAvatar { get; set; }
        public double Rating { get; set; }
        public string Comment { get; set; } = null!;
        public string? VideoUrl { get; set; }
        public DateTime CreatedAt { get; set; }
    }

    public class ReviewUpdateDto
    {
        public double Rating { get; set; }
        public string Comment { get; set; } = null!;
        public string? VideoUrl { get; set; }
    }

    public class ReviewListResponseDto
    {
        public List<ReviewResponseDto> Reviews { get; set; } = new();
        public int Total { get; set; }
        public int Page { get; set; }
        public int PerPage { get; set; }
    }
}
