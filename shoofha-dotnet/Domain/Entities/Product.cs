using System;

namespace Shoofha.Domain.Entities
{
    public class Product
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string StoreId { get; set; } = null!;
        public string Name { get; set; } = null!;
        public string? Description { get; set; }
        public double Price { get; set; }
        public double? DiscountPrice { get; set; }
        public string Category { get; set; } = null!;
        public string? Subcategory { get; set; }
        public string? ImageUrl { get; set; }
        public string? Images { get; set; } // JSON array of strings
        public int Stock { get; set; } = 0;
        public string? Sizes { get; set; } = "S,M,L,XL";
        public string? Brand { get; set; } = "Zara";
        public bool IsActive { get; set; } = true;
        public int ViewsCount { get; set; } = 0;
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Relationships
        public Store Store { get; set; } = null!;
    }
}
