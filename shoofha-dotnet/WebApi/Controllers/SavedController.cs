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
    /// <summary>Account-scoped saved (wishlisted) products and content.</summary>
    [Authorize]
    [RequireAccountContext]
    [ApiController]
    [Route("api/v1/saved")]
    public class SavedController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IAccountContext _ctx;

        public SavedController(ApplicationDbContext db, IAccountContext ctx)
        {
            _db = db;
            _ctx = ctx;
        }

        [HttpGet("products")]
        public async Task<IActionResult> ListSavedProducts([FromQuery] int page = 1, [FromQuery(Name = "per_page")] int perPage = 20)
        {
            if (!_ctx.HasPermission(Permissions.SavedView)) return Denied();

            var query = _db.AccountSavedProducts.AsNoTracking()
                .Include(sp => sp.Product).ThenInclude(p => p.Store)
                .Where(sp => sp.AccountId == _ctx.AccountId)
                // Only surface products that still exist and are active.
                .Where(sp => sp.Product.IsActive)
                .OrderByDescending(sp => sp.CreatedAt);

            var total = await query.CountAsync();
            var rows = await query.Skip((page - 1) * perPage).Take(perPage).ToListAsync();

            var items = rows.Select(sp => new ProductResponseDto
            {
                Id = sp.Product.Id,
                StoreId = sp.Product.StoreId,
                StoreName = sp.Product.Store.Name,
                Name = sp.Product.Name,
                Description = sp.Product.Description,
                Price = sp.Product.Price,
                DiscountPrice = sp.Product.DiscountPrice,
                Category = sp.Product.Category,
                Subcategory = sp.Product.Subcategory,
                ImageUrl = sp.Product.ImageUrl,
                Stock = sp.Product.Stock,
                Sizes = sp.Product.Sizes,
                Brand = sp.Product.Brand,
                ViewsCount = sp.Product.ViewsCount,
                CreatedAt = sp.Product.CreatedAt
            }).ToList();

            return Ok(new ProductListResponseDto { Products = items, Total = total, Page = page, PerPage = perPage });
        }

        [HttpPost("products/{productId}")]
        public async Task<IActionResult> SaveProduct(string productId)
        {
            if (!_ctx.HasPermission(Permissions.SavedManage)) return Denied();

            var product = await _db.Products.FindAsync(productId);
            if (product == null || !product.IsActive) return Error(404, "PRODUCT_NOT_FOUND", "المنتج غير موجود");

            var exists = await _db.AccountSavedProducts
                .AnyAsync(sp => sp.AccountId == _ctx.AccountId && sp.ProductId == productId);
            if (!exists)
            {
                _db.AccountSavedProducts.Add(new AccountSavedProduct { AccountId = _ctx.AccountId, ProductId = productId });
                await _db.SaveChangesAsync();
            }
            return Ok(new { status = "success", saved = true });
        }

        [HttpDelete("products/{productId}")]
        public async Task<IActionResult> UnsaveProduct(string productId)
        {
            if (!_ctx.HasPermission(Permissions.SavedManage)) return Denied();

            var row = await _db.AccountSavedProducts
                .FirstOrDefaultAsync(sp => sp.AccountId == _ctx.AccountId && sp.ProductId == productId);
            if (row != null)
            {
                _db.AccountSavedProducts.Remove(row);
                await _db.SaveChangesAsync();
            }
            return Ok(new { status = "success", saved = false });
        }

        [HttpGet("content")]
        public async Task<IActionResult> ListSavedContent([FromQuery] string? type = null)
        {
            if (!_ctx.HasPermission(Permissions.SavedView)) return Denied();

            var query = _db.AccountSavedContents.AsNoTracking().Where(sc => sc.AccountId == _ctx.AccountId);
            if (!string.IsNullOrEmpty(type)) query = query.Where(sc => sc.ContentType == type);

            var items = await query.OrderByDescending(sc => sc.CreatedAt)
                .Select(sc => new { content_type = sc.ContentType, content_id = sc.ContentId, created_at = sc.CreatedAt })
                .ToListAsync();
            return Ok(new { items, total = items.Count });
        }

        [HttpPost("content/{contentType}/{contentId}")]
        public async Task<IActionResult> SaveContent(string contentType, string contentId)
        {
            if (!_ctx.HasPermission(Permissions.SavedManage)) return Denied();
            var allowed = new HashSet<string> { "reel", "store" };
            if (!allowed.Contains(contentType)) return Error(400, "CONTENT_TYPE_INVALID", "نوع المحتوى غير صالح");

            var exists = await _db.AccountSavedContents.AnyAsync(sc =>
                sc.AccountId == _ctx.AccountId && sc.ContentType == contentType && sc.ContentId == contentId);
            if (!exists)
            {
                _db.AccountSavedContents.Add(new AccountSavedContent
                { AccountId = _ctx.AccountId, ContentType = contentType, ContentId = contentId });
                await _db.SaveChangesAsync();
            }
            return Ok(new { status = "success", saved = true });
        }

        [HttpDelete("content/{contentType}/{contentId}")]
        public async Task<IActionResult> UnsaveContent(string contentType, string contentId)
        {
            if (!_ctx.HasPermission(Permissions.SavedManage)) return Denied();
            var row = await _db.AccountSavedContents.FirstOrDefaultAsync(sc =>
                sc.AccountId == _ctx.AccountId && sc.ContentType == contentType && sc.ContentId == contentId);
            if (row != null)
            {
                _db.AccountSavedContents.Remove(row);
                await _db.SaveChangesAsync();
            }
            return Ok(new { status = "success", saved = false });
        }

        private IActionResult Denied() => Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");
        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
