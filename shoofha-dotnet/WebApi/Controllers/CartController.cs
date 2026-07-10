using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [Authorize]
    [ApiController]
    [Route("api/v1/cart")]
    public class CartController : ControllerBase
    {
        private readonly ApplicationDbContext _db;

        public CartController(ApplicationDbContext db)
        {
            _db = db;
        }

        [HttpGet]
        public async Task<IActionResult> GetCart()
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var items = await _db.CartItems
                .AsNoTracking()
                .Include(ci => ci.Product)
                .ThenInclude(p => p.Store)
                .Where(ci => ci.UserId == userId)
                .ToListAsync();

            double total = 0.0;
            var itemDtos = new List<CartItemResponseDto>();

            foreach (var item in items)
            {
                var price = item.Product.DiscountPrice ?? item.Product.Price;
                total += price * item.Quantity;

                itemDtos.Add(new CartItemResponseDto
                {
                    Id = item.Id,
                    ProductId = item.ProductId,
                    ProductName = item.Product.Name,
                    ProductPrice = price,
                    ProductImage = item.Product.ImageUrl,
                    StoreId = item.Product.StoreId,
                    StoreName = item.Product.Store.Name,
                    Quantity = item.Quantity
                });
            }

            return Ok(new CartResponseDto
            {
                Items = itemDtos,
                Total = Math.Round(total, 2),
                ItemsCount = itemDtos.Count
            });
        }

        [HttpPost]
        public async Task<IActionResult> AddToCart([FromBody] CartItemAddDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var product = await _db.Products.FindAsync(req.ProductId);
            if (product == null)
            {
                return NotFound(new { detail = "المنتج غير موجود" });
            }

            var existing = await _db.CartItems
                .FirstOrDefaultAsync(ci => ci.UserId == userId && ci.ProductId == req.ProductId);

            int requestedQty = req.Quantity;
            if (existing != null)
            {
                requestedQty += existing.Quantity;
            }

            if (requestedQty > product.Stock)
            {
                return BadRequest(new { detail = $"الكمية المطلوبة تتجاوز المخزون المتوفر ({product.Stock})" });
            }

            if (existing != null)
            {
                existing.Quantity += req.Quantity;
            }
            else
            {
                var newItem = new CartItem
                {
                    UserId = userId,
                    ProductId = req.ProductId,
                    Quantity = req.Quantity
                };
                _db.CartItems.Add(newItem);
            }

            await _db.SaveChangesAsync();

            var store = await _db.Stores.FindAsync(product.StoreId);

            // Fetch the updated cart item to return response
            var updatedItem = await _db.CartItems
                .Include(ci => ci.Product)
                .FirstAsync(ci => ci.UserId == userId && ci.ProductId == req.ProductId);

            return StatusCode(201, new CartItemResponseDto
            {
                Id = updatedItem.Id,
                ProductId = updatedItem.ProductId,
                ProductName = product.Name,
                ProductPrice = product.DiscountPrice ?? product.Price,
                ProductImage = product.ImageUrl,
                StoreId = product.StoreId,
                StoreName = store?.Name,
                Quantity = updatedItem.Quantity
            });
        }

        [HttpPut("{itemId}")]
        public async Task<IActionResult> UpdateCartItem(string itemId, [FromBody] CartItemUpdateDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var item = await _db.CartItems.FirstOrDefaultAsync(ci => ci.Id == itemId && ci.UserId == userId);

            if (item == null)
            {
                return NotFound(new { detail = "العنصر غير موجود بالسلة" });
            }

            if (req.Quantity <= 0)
            {
                _db.CartItems.Remove(item);
                await _db.SaveChangesAsync();
                return Ok(new CartItemResponseDto { Id = itemId, ProductId = item.ProductId, Quantity = 0 });
            }

            var product = await _db.Products.FindAsync(item.ProductId);
            if (product == null)
            {
                return NotFound(new { detail = "المنتج المرتبط بالعنصر غير موجود" });
            }

            if (req.Quantity > product.Stock)
            {
                return BadRequest(new { detail = $"الكمية المطلوبة تتجاوز المخزون المتوفر ({product.Stock})" });
            }

            item.Quantity = req.Quantity;
            await _db.SaveChangesAsync();

            var store = await _db.Stores.FindAsync(product.StoreId);

            return Ok(new CartItemResponseDto
            {
                Id = item.Id,
                ProductId = item.ProductId,
                ProductName = product.Name,
                ProductPrice = product.DiscountPrice ?? product.Price,
                ProductImage = product.ImageUrl,
                StoreId = product.StoreId,
                StoreName = store?.Name,
                Quantity = item.Quantity
            });
        }

        [HttpDelete("{itemId}")]
        public async Task<IActionResult> RemoveCartItem(string itemId)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var item = await _db.CartItems.FirstOrDefaultAsync(ci => ci.Id == itemId && ci.UserId == userId);

            if (item == null)
            {
                return NotFound(new { detail = "العنصر غير موجود بالسلة" });
            }

            _db.CartItems.Remove(item);
            await _db.SaveChangesAsync();

            return NoContent();
        }

        [HttpDelete]
        public async Task<IActionResult> ClearCart()
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var items = _db.CartItems.Where(ci => ci.UserId == userId);
            _db.CartItems.RemoveRange(items);
            await _db.SaveChangesAsync();

            return NoContent();
        }
    }
}
