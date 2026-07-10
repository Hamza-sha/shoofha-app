using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class CategoryResponseDto
    {
        public string Id { get; set; } = null!;
        public string Name { get; set; } = null!;
        public string NameAr { get; set; } = null!;
        public string Slug { get; set; } = null!;
        public string? Icon { get; set; }
        public string? Color { get; set; }
        public List<string> Subcategories { get; set; } = new();
    }
}
