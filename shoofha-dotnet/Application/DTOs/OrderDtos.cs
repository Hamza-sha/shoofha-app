using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class OrderItemCreateDto
    {
        public string ProductId { get; set; } = null!;
        public int Quantity { get; set; }
        public string? SelectedSize { get; set; }
        public string? SelectedColor { get; set; }
    }

    public class OrderCreateDto
    {
        public string StoreId { get; set; } = null!;
        public List<OrderItemCreateDto> Items { get; set; } = new();
        public string? DeliveryAddress { get; set; }
        public string? Notes { get; set; }
        public string PaymentMethod { get; set; } = "cash_on_delivery"; // cash_on_delivery, card
    }

    public class OrderItemResponseDto
    {
        public string Id { get; set; } = null!;
        public string ProductId { get; set; } = null!;
        public string ProductName { get; set; } = null!;
        public string? ProductImageUrl { get; set; }
        public double Price { get; set; }
        public int Quantity { get; set; }
        public double LineTotal { get; set; }
        public string? SelectedSize { get; set; }
        public string? SelectedColor { get; set; }
    }

    /// <summary>Buyer-facing order view (full financial breakdown + snapshots).</summary>
    public class OrderResponseDto
    {
        public string Id { get; set; } = null!;
        public string UserId { get; set; } = null!;
        public string StoreId { get; set; } = null!;
        public string StoreName { get; set; } = null!;
        public string Currency { get; set; } = "JOD";
        public double Subtotal { get; set; }
        public double Discount { get; set; }
        public double Tax { get; set; }
        public double DeliveryFee { get; set; }
        public double Total { get; set; }
        public string Status { get; set; } = "pending";
        public string? DeliveryAddress { get; set; }
        public string? Notes { get; set; }
        public string PaymentMethod { get; set; } = null!;
        public bool IsPaid { get; set; }
        public string? ClientSecret { get; set; } // Stripe client secret
        public DateTime CreatedAt { get; set; }
        public List<OrderItemResponseDto> Items { get; set; } = new();
    }

    /// <summary>Merchant-facing order view. Includes what a seller needs to fulfil
    /// (delivery address, buyer display name + phone snapshot, items) but NOT the
    /// buyer's account id or any cross-account linkage.</summary>
    public class OrderMerchantResponseDto
    {
        public string Id { get; set; } = null!;
        public string? BuyerDisplayName { get; set; }
        public string? BuyerPhone { get; set; }
        public string Currency { get; set; } = "JOD";
        public double Subtotal { get; set; }
        public double DeliveryFee { get; set; }
        public double Total { get; set; }
        public string Status { get; set; } = "pending";
        public string? DeliveryAddress { get; set; }
        public string PaymentMethod { get; set; } = null!;
        public bool IsPaid { get; set; }
        public DateTime CreatedAt { get; set; }
        public List<OrderItemResponseDto> Items { get; set; } = new();
    }

    public class OrderListResponseDto
    {
        public List<OrderResponseDto> Orders { get; set; } = new();
        public int Total { get; set; }
        public int Page { get; set; }
        public int PerPage { get; set; }
    }
}
