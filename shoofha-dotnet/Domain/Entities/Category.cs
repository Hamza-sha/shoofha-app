using System;

namespace Shoofha.Domain.Entities
{
    public class Category
    {
        public string Id { get; set; } = Guid.NewGuid().ToString();
        public string Name { get; set; } = null!;
        public string NameAr { get; set; } = null!;
        public string Slug { get; set; } = null!;
        public string? Icon { get; set; }
        public string? Color { get; set; }
        public int SortOrder { get; set; } = 0;
        public string? Subcategories { get; set; } // JSON string: '["كنب", "طاولات"]'
        public bool IsActive { get; set; } = true;
    }
}
