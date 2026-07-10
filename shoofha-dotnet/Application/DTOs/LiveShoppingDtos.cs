using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class LiveStreamCreateDto
    {
        public string Title { get; set; } = null!;
        public string? Description { get; set; }
    }

    public class LiveStreamResponseDto
    {
        public string Id { get; set; } = null!;
        public string StoreId { get; set; } = null!;
        public string StoreName { get; set; } = null!;
        public string Title { get; set; } = null!;
        public string? Description { get; set; }
        public string? StreamKey { get; set; }
        public string? PlaybackUrl { get; set; }
        public string Status { get; set; } = null!;
        public int ViewerCount { get; set; }
        public DateTime? StartedAt { get; set; }
        public DateTime? EndedAt { get; set; }
    }

    public class LiveStreamListResponseDto
    {
        public List<LiveStreamResponseDto> Streams { get; set; } = new();
        public int Total { get; set; }
        public int Page { get; set; }
        public int PerPage { get; set; }
    }

    public class AuctionCreateDto
    {
        public string ProductId { get; set; } = null!;
        public double StartPrice { get; set; }
        public int DurationSeconds { get; set; } = 60;
    }

    public class AuctionResponseDto
    {
        public string Id { get; set; } = null!;
        public string LiveStreamId { get; set; } = null!;
        public string ProductId { get; set; } = null!;
        public string ProductName { get; set; } = null!;
        public double ProductPrice { get; set; }
        public double StartPrice { get; set; }
        public double CurrentHighestBid { get; set; }
        public string? HighestBidderId { get; set; }
        public string? HighestBidderName { get; set; }
        public string Status { get; set; } = null!;
        public DateTime EndsAt { get; set; }
    }

    public class BidCreateDto
    {
        public double Amount { get; set; }
    }
}
