using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    /// <summary>
    /// Server-authoritative checkout. A session snapshots the active account's cart totals;
    /// completion re-validates account ownership, the cart fingerprint, stock and prices,
    /// then creates orders. Idempotent completion never creates duplicate orders. Client
    /// totals are never trusted. (Production card payment is intentionally NOT implemented here.)
    /// </summary>
    [Authorize]
    [RequireAccountContext]
    [ApiController]
    [Route("api/v1/checkout")]
    public class CheckoutController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IAccountContext _ctx;
        private readonly IConfiguration _config;

        public CheckoutController(ApplicationDbContext db, IAccountContext ctx, IConfiguration config)
        {
            _db = db;
            _ctx = ctx;
            _config = config;
        }

        [HttpPost("sessions")]
        public async Task<IActionResult> CreateSession()
        {
            if (!_ctx.HasPermission(Permissions.CheckoutCreate)) return Denied();

            var cart = await LoadCartAsync();
            if (cart.Count == 0) return Error(400, "EMPTY_CART", "السلة فارغة");

            var (subtotal, deliveryFee, fingerprint) = Price(cart);
            var session = new CheckoutSession
            {
                AccountId = _ctx.AccountId,
                CartFingerprint = fingerprint,
                Status = "ready",
                Currency = "JOD",
                Subtotal = Math.Round(subtotal, 2),
                DeliveryFee = deliveryFee,
                Total = Math.Round(subtotal + deliveryFee, 2)
            };
            _db.CheckoutSessions.Add(session);
            await _db.SaveChangesAsync();
            return StatusCode(201, ToDto(session));
        }

        [HttpGet("sessions/{id}")]
        public async Task<IActionResult> GetSession(string id)
        {
            var s = await _db.CheckoutSessions.AsNoTracking().FirstOrDefaultAsync(x => x.Id == id);
            if (s == null) return Error(404, "CHECKOUT_NOT_FOUND", "جلسة الدفع غير موجودة");
            if (s.AccountId != _ctx.AccountId) return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية الوصول");
            return Ok(ToDto(s));
        }

        [HttpPost("sessions/{id}/complete")]
        public async Task<IActionResult> Complete(string id, [FromBody] CompleteCheckoutRequestDto req)
        {
            if (!_ctx.HasPermission(Permissions.PurchasesCreate)) return Denied();
            if (string.IsNullOrWhiteSpace(req.IdempotencyKey))
                return Error(400, "IDEMPOTENCY_KEY_REQUIRED", "مطلوب مفتاح إتمام فريد");

            var session = await _db.CheckoutSessions.FirstOrDefaultAsync(x => x.Id == id);
            if (session == null) return Error(404, "CHECKOUT_NOT_FOUND", "جلسة الدفع غير موجودة");
            // Ownership: another account (even same user) cannot complete it.
            if (session.AccountId != _ctx.AccountId) return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية الوصول");

            // Idempotency: if already completed with this key, return the same result.
            if (session.Status == "completed")
            {
                if (session.IdempotencyKey == req.IdempotencyKey) return Ok(ToDto(session));
                return Error(409, "CHECKOUT_ALREADY_COMPLETED", "تم إتمام هذه الجلسة مسبقاً");
            }
            if (session.ExpiresAt < DateTime.UtcNow)
            {
                session.Status = "expired";
                await _db.SaveChangesAsync();
                return Error(410, "CHECKOUT_EXPIRED", "انتهت صلاحية جلسة الدفع");
            }

            // Re-validate the cart hasn't changed since the session snapshot.
            var cart = await LoadCartAsync();
            if (cart.Count == 0) return Error(400, "EMPTY_CART", "السلة فارغة");
            var (_, _, fingerprint) = Price(cart);
            if (fingerprint != session.CartFingerprint)
            {
                session.Status = "failed";
                await _db.SaveChangesAsync();
                return Error(409, "CART_CHANGED", "تغيّرت السلة، أعد إنشاء جلسة الدفع");
            }

            var buyerAccount = await _db.Accounts.AsNoTracking().FirstOrDefaultAsync(a => a.Id == _ctx.AccountId);
            var buyerUser = await _db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == _ctx.UserId);
            var deliveryFee = _config.GetValue<double?>("Checkout:DeliveryFeePerStore") ?? 1.5;

            await using var tx = await _db.Database.BeginTransactionAsync();
            try
            {
                var createdIds = new List<string>();
                foreach (var storeGroup in cart.GroupBy(ci => ci.Product.StoreId))
                {
                    var store = await _db.Stores.FindAsync(storeGroup.Key);
                    if (store == null) throw new InvalidOperationException("store missing");

                    double subtotal = 0;
                    var order = new Order
                    {
                        UserId = _ctx.UserId,
                        BuyerAccountId = _ctx.AccountId,
                        BuyerDisplayName = buyerAccount?.DisplayName,
                        BuyerPhone = buyerUser?.Phone,
                        StoreId = store.Id,
                        StoreName = store.Name,
                        Currency = "JOD",
                        DeliveryAddress = req.DeliveryAddress,
                        Notes = req.Notes,
                        PaymentMethod = req.PaymentMethod,
                        Status = "pending",
                        IsPaid = false
                    };
                    _db.Orders.Add(order);
                    await _db.SaveChangesAsync();

                    foreach (var ci in storeGroup)
                    {
                        var product = await _db.Products.FindAsync(ci.ProductId);
                        if (product == null) throw new InvalidOperationException("product missing");
                        if (product.Stock < ci.Quantity)
                            return Error(409, "INSUFFICIENT_STOCK", $"المخزون غير كافٍ للمنتج {product.Name}");

                        product.Stock -= ci.Quantity;
                        var price = product.DiscountPrice ?? product.Price; // authoritative price
                        var line = price * ci.Quantity;
                        subtotal += line;
                        _db.OrderItems.Add(new OrderItem
                        {
                            OrderId = order.Id, ProductId = product.Id, ProductName = product.Name,
                            ProductImageUrl = product.ImageUrl, Quantity = ci.Quantity, Price = price,
                            LineTotal = Math.Round(line, 2)
                        });
                    }
                    order.Subtotal = Math.Round(subtotal, 2);
                    order.DeliveryFee = deliveryFee;
                    order.Total = Math.Round(subtotal + deliveryFee, 2);
                    createdIds.Add(order.Id);
                }

                // Clear the account's cart for the purchased products.
                _db.CartItems.RemoveRange(_db.CartItems.Where(x => x.AccountId == _ctx.AccountId));

                session.Status = "completed";
                session.IdempotencyKey = req.IdempotencyKey;
                session.CompletedOrderIds = string.Join(",", createdIds);
                await _db.SaveChangesAsync();
                await tx.CommitAsync();

                return Ok(ToDto(session));
            }
            catch (Exception)
            {
                await tx.RollbackAsync();
                return Error(500, "CHECKOUT_FAILED", "تعذّر إتمام الدفع");
            }
        }

        // ---- helpers ----
        private async Task<List<CartItem>> LoadCartAsync() =>
            await _db.CartItems.Include(ci => ci.Product)
                .Where(ci => ci.AccountId == _ctx.AccountId).ToListAsync();

        private (double subtotal, double deliveryFee, string fingerprint) Price(List<CartItem> cart)
        {
            double subtotal = 0;
            var parts = new List<string>();
            foreach (var ci in cart.OrderBy(c => c.ProductId))
            {
                var price = ci.Product.DiscountPrice ?? ci.Product.Price;
                subtotal += price * ci.Quantity;
                parts.Add($"{ci.ProductId}:{ci.Quantity}:{price}");
            }
            var storeCount = cart.Select(c => c.Product.StoreId).Distinct().Count();
            var deliveryFee = storeCount * (_config.GetValue<double?>("Checkout:DeliveryFeePerStore") ?? 1.5);
            var hash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(string.Join("|", parts))));
            return (subtotal, deliveryFee, hash);
        }

        private static CheckoutSessionResponseDto ToDto(CheckoutSession s) => new()
        {
            Id = s.Id, Status = s.Status, Currency = s.Currency,
            Subtotal = s.Subtotal, Discount = s.Discount, Tax = s.Tax, DeliveryFee = s.DeliveryFee, Total = s.Total,
            CreatedAt = s.CreatedAt, ExpiresAt = s.ExpiresAt,
            OrderIds = string.IsNullOrEmpty(s.CompletedOrderIds) ? new() : s.CompletedOrderIds.Split(',').ToList()
        };

        private IActionResult Denied() => Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");
        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
