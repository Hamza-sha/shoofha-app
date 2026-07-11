using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class ProductCreateDto
    {
        // Optional: the server resolves the store from the active business account.
        // If supplied it must match that store, else the request is rejected.
        public string? StoreId { get; set; }
        public string Name { get; set; } = null!;
        public string? Description { get; set; }
        public double Price { get; set; }
        public double? DiscountPrice { get; set; }
        public string Category { get; set; } = null!;
        public string? Subcategory { get; set; }
        public string? ImageUrl { get; set; }
        public int Stock { get; set; }
    }

    public class ProductUpdateDto
    {
        public string Name { get; set; } = null!;
        public string? Description { get; set; }
        public double Price { get; set; }
        public double? DiscountPrice { get; set; }
        public string Category { get; set; } = null!;
        public string? Subcategory { get; set; }
        public string? ImageUrl { get; set; }
        public int Stock { get; set; }
        public bool IsActive { get; set; }
    }

    public class ProductResponseDto
    {
        public string Id { get; set; } = null!;
        public string StoreId { get; set; } = null!;
        public string StoreName { get; set; } = null!;
        public string Name { get; set; } = null!;
        public string? Description { get; set; }
        public double Price { get; set; }
        public double? DiscountPrice { get; set; }
        public string Category { get; set; } = null!;
        public string? Subcategory { get; set; }
        public string? ImageUrl { get; set; }
        public int Stock { get; set; }
        public string? Sizes { get; set; }
        public string? Brand { get; set; }
        public int ViewsCount { get; set; }
        public DateTime CreatedAt { get; set; }
    }

    public class ProductListResponseDto
    {
        public List<ProductResponseDto> Products { get; set; } = new();
        public int Total { get; set; }
        public int Page { get; set; }
        public int PerPage { get; set; }
    }
}
