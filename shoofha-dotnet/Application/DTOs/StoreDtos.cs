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
}
