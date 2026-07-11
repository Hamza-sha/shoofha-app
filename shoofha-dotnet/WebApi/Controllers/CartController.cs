using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    [Authorize]
    [RequireAccountContext]
    [ApiController]
    [Route("api/v1/cart")]
    public class CartController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IAccountContext _ctx;

        public CartController(ApplicationDbContext db, IAccountContext ctx)
        {
            _db = db;
            _ctx = ctx;
        }

        [HttpGet]
        public async Task<IActionResult> GetCart()
        {
            if (!_ctx.HasPermission(Permissions.CartView)) return Denied();

            var items = await _db.CartItems
                .AsNoTracking()
                .Include(ci => ci.Product).ThenInclude(p => p.Store)
                .Where(ci => ci.AccountId == _ctx.AccountId)
                .ToListAsync();

            double total = 0.0;
            var dtos = new List<CartItemResponseDto>();
            foreach (var item in items)
            {
                var price = item.Product.DiscountPrice ?? item.Product.Price;
                total += price * item.Quantity;
                dtos.Add(Map(item, item.Product, item.Product.Store?.Name));
            }

            return Ok(new CartResponseDto { Items = dtos, Total = Math.Round(total, 2), ItemsCount = dtos.Count });
        }

        [HttpPost]
        public async Task<IActionResult> AddToCart([FromBody] CartItemAddDto req)
        {
            if (!_ctx.HasPermission(Permissions.CartEdit)) return Denied();

            var product = await _db.Products.FindAsync(req.ProductId);
            if (product == null) return Error(404, "PRODUCT_NOT_FOUND", "المنتج غير موجود");

            var existing = await _db.CartItems
                .FirstOrDefaultAsync(ci => ci.AccountId == _ctx.AccountId && ci.ProductId == req.ProductId);

            var requestedQty = req.Quantity + (existing?.Quantity ?? 0);
            if (requestedQty > product.Stock)
                return Error(400, "INSUFFICIENT_STOCK", $"الكمية المطلوبة تتجاوز المخزون المتوفر ({product.Stock})");

            if (existing != null)
            {
                existing.Quantity += req.Quantity;
            }
            else
            {
                existing = new CartItem
                {
                    AccountId = _ctx.AccountId,
                    UserId = _ctx.UserId, // compat/audit
                    ProductId = req.ProductId,
                    Quantity = req.Quantity
                };
                _db.CartItems.Add(existing);
            }
            await _db.SaveChangesAsync();

            var store = await _db.Stores.FindAsync(product.StoreId);
            return StatusCode(201, Map(existing, product, store?.Name));
        }

        [HttpPut("{itemId}")]
        public async Task<IActionResult> UpdateCartItem(string itemId, [FromBody] CartItemUpdateDto req)
        {
            if (!_ctx.HasPermission(Permissions.CartEdit)) return Denied();

            var item = await _db.CartItems.FirstOrDefaultAsync(ci => ci.Id == itemId && ci.AccountId == _ctx.AccountId);
            if (item == null) return Error(404, "CART_ITEM_NOT_FOUND", "العنصر غير موجود بالسلة");

            if (req.Quantity <= 0)
            {
                _db.CartItems.Remove(item);
                await _db.SaveChangesAsync();
                return Ok(new CartItemResponseDto { Id = itemId, ProductId = item.ProductId, Quantity = 0 });
            }

            var product = await _db.Products.FindAsync(item.ProductId);
            if (product == null) return Error(404, "PRODUCT_NOT_FOUND", "المنتج المرتبط بالعنصر غير موجود");
            if (req.Quantity > product.Stock)
                return Error(400, "INSUFFICIENT_STOCK", $"الكمية المطلوبة تتجاوز المخزون المتوفر ({product.Stock})");

            item.Quantity = req.Quantity;
            await _db.SaveChangesAsync();
            var store = await _db.Stores.FindAsync(product.StoreId);
            return Ok(Map(item, product, store?.Name));
        }

        [HttpDelete("{itemId}")]
        public async Task<IActionResult> RemoveCartItem(string itemId)
        {
            if (!_ctx.HasPermission(Permissions.CartEdit)) return Denied();

            var item = await _db.CartItems.FirstOrDefaultAsync(ci => ci.Id == itemId && ci.AccountId == _ctx.AccountId);
            if (item == null) return Error(404, "CART_ITEM_NOT_FOUND", "العنصر غير موجود بالسلة");

            _db.CartItems.Remove(item);
            await _db.SaveChangesAsync();
            return NoContent();
        }

        [HttpDelete]
        public async Task<IActionResult> ClearCart()
        {
            if (!_ctx.HasPermission(Permissions.CartEdit)) return Denied();

            _db.CartItems.RemoveRange(_db.CartItems.Where(ci => ci.AccountId == _ctx.AccountId));
            await _db.SaveChangesAsync();
            return NoContent();
        }

        // ---- helpers ----
        private static CartItemResponseDto Map(CartItem item, Product product, string? storeName) => new()
        {
            Id = item.Id,
            ProductId = item.ProductId,
            ProductName = product.Name,
            ProductPrice = product.DiscountPrice ?? product.Price,
            ProductImage = product.ImageUrl,
            StoreId = product.StoreId,
            StoreName = storeName,
            Quantity = item.Quantity
        };

        private IActionResult Denied() => Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");
        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
