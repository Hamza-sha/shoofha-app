using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class StoreCreateDto
    {
        public string Name { get; set; } = null!;
        public string? Description { get; set; }
        public string Category { get; set; } = null!;
        public string? Phone { get; set; }
        public double? Latitude { get; set; }
        public double? Longitude { get; set; }
    }

    public class StoreUpdateDto
    {
        public string? Description { get; set; }
        public string? Phone { get; set; }
        public string? LogoUrl { get; set; }
        public string? CoverUrl { get; set; }
        public double? Latitude { get; set; }
        public double? Longitude { get; set; }
    }

    public class StoreResponseDto
    {
        public string Id { get; set; } = null!;
        public string Name { get; set; } = null!;
        public string Slug { get; set; } = null!;
        public string? Description { get; set; }
        public string Category { get; set; } = null!;
        public string? Phone { get; set; }
        public string? LogoUrl { get; set; }
        public string? CoverUrl { get; set; }
        public double Rating { get; set; }
        public int RatingCount { get; set; }
        public double? Latitude { get; set; }
        public double? Longitude { get; set; }
        public bool IsFeatured { get; set; }
        public string VerificationStatus { get; set; } = null!;
        public bool IsVerified { get; set; }
        public double DistanceKm { get; set; }
        public int FollowersCount { get; set; }
        public int ProductsCount { get; set; }
        public DateTime CreatedAt { get; set; }
    }

    public class StoreListResponseDto
    {
        public List<StoreResponseDto> Stores { get; set; } = new();
        public int Total { get; set; }
        public int Page { get; set; }
        public int PerPage { get; set; }
    }

    public class VerificationSubmitDto
    {
        public string CommercialRegisterUrl { get; set; } = null!;
        public string NationalIdUrl { get; set; } = null!;
        public string Iban { get; set; } = null!;
        public string IbanHolderName { get; set; } = null!;
    }

    /// <summary>
    /// Lightweight KYC status for the merchant dashboard banner. Field names
    /// match what the Flutter store_verification / dashboard screens read.
    /// </summary>
    public class VerificationStatusResponseDto
    {
        public string VerificationStatus { get; set; } = "draft";
        public DateTime? SubmittedAt { get; set; }
        public DateTime? VerifiedAt { get; set; }
        public string? RejectionReason { get; set; }
        public bool HasCommercialRegister { get; set; }
        public bool HasNationalId { get; set; }
        public bool HasIban { get; set; }
    }

    /// <summary>
    /// Merchant analytics. Fully-computed fields (orders/revenue/followers/…)
    /// carry real values. Per-reel engagement counters that the .NET model
    /// does not yet instrument (clicks/saves/sales/completions/revenue) are
    /// returned as 0 — these events are genuinely not recorded server-side
    /// yet; see docs/migration for the tracking gap. They are NOT fabricated.
    /// </summary>
    public class StoreAnalyticsResponseDto
    {
        public string StoreId { get; set; } = null!;
        public string StoreName { get; set; } = null!;
        public double Rating { get; set; }
        public int RatingCount { get; set; }
        public int ProductsCount { get; set; }
        public int FollowersCount { get; set; }
        public int ReelsCount { get; set; }
        public int TotalOrders { get; set; }
        public double TotalRevenue { get; set; }
        public int PendingOrders { get; set; }
        public int DeliveredOrders { get; set; }
        public int ReviewsCount { get; set; }
        public int TotalViews { get; set; }
        public List<ReelAnalyticsDto> ReelsDetails { get; set; } = new();
    }

    public class ReelAnalyticsDto
    {
        public string Id { get; set; } = null!;
        public string? Title { get; set; }
        public string? ThumbnailUrl { get; set; }
        public int ViewsCount { get; set; }
        public int LikesCount { get; set; }
        public int SavesCount { get; set; }
        public int ClicksCount { get; set; }
        public int CompletionsCount { get; set; }
        public int SalesCount { get; set; }
        public double Revenue { get; set; }
    }
}
