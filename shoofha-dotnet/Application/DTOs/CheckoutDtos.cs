using System;
using System.Collections.Generic;

namespace Shoofha.Application.DTOs
{
    public class CheckoutSessionResponseDto
    {
        public string Id { get; set; } = null!;
        public string Status { get; set; } = null!;
        public string Currency { get; set; } = "JOD";
        public double Subtotal { get; set; }
        public double Discount { get; set; }
        public double Tax { get; set; }
        public double DeliveryFee { get; set; }
        public double Total { get; set; }
        public DateTime CreatedAt { get; set; }
        public DateTime ExpiresAt { get; set; }
        public List<string> OrderIds { get; set; } = new();
    }

    public class CompleteCheckoutRequestDto
    {
        public string IdempotencyKey { get; set; } = null!;
        public string? DeliveryAddress { get; set; }
        public string? Notes { get; set; }
        public string PaymentMethod { get; set; } = "cod";
    }
}
