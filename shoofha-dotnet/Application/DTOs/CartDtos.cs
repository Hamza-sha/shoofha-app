using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class CartItemAddDto
    {
        public string ProductId { get; set; } = null!;
        public int Quantity { get; set; } = 1;
    }

    public class CartItemUpdateDto
    {
        public int Quantity { get; set; }
    }

    public class CartItemResponseDto
    {
        public string Id { get; set; } = null!;
        public string ProductId { get; set; } = null!;
        public string ProductName { get; set; } = null!;
        public double ProductPrice { get; set; }
        public string? ProductImage { get; set; }
        public string StoreId { get; set; } = null!;
        public string? StoreName { get; set; }
        public int Quantity { get; set; }
    }

    public class CartResponseDto
    {
        public List<CartItemResponseDto> Items { get; set; } = new();
        public double Total { get; set; }
        public int ItemsCount { get; set; }
    }
}
