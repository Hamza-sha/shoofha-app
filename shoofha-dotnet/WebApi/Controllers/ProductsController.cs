using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Claims;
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
    [ApiController]
    [Route("api/v1/products")]
    public class ProductsController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IRedisCacheService _cache;
        private readonly IFashionDnaService _fashionDna;
        private readonly IAccountContext _ctx;

        public ProductsController(ApplicationDbContext db, IRedisCacheService cache, IFashionDnaService fashionDna, IAccountContext ctx)
        {
            _db = db;
            _cache = cache;
            _fashionDna = fashionDna;
            _ctx = ctx;
        }

        [HttpGet]
        public async Task<IActionResult> ListProducts(
            [FromQuery] int page = 1,
            [FromQuery] int perPage = 20,
            [FromQuery] string? category = null,
            [FromQuery] string? subcategory = null,
            [FromQuery] string? search = null,
            [FromQuery] double? minPrice = null,
            [FromQuery] double? maxPrice = null,
            [FromQuery] string sort = "newest", // newest, price_asc, price_desc
            [FromQuery] string? storeId = null)
        {
            var cacheKey = $"products_list_p{page}_pp{perPage}_c{category}_sub{subcategory}_s{search}_min{minPrice}_max{maxPrice}_sort{sort}_st{storeId}";
            var cached = await _cache.GetAsync<ProductListResponseDto>(cacheKey);
            if (cached != null)
            {
                return Ok(cached);
            }

            var query = _db.Products
                .AsNoTracking()
                .Include(p => p.Store)
                .Where(p => p.IsActive && p.Store.IsActive);

            if (!string.IsNullOrEmpty(category))
            {
                query = query.Where(p => p.Category == category);
            }

            if (!string.IsNullOrEmpty(subcategory))
            {
                query = query.Where(p => p.Subcategory == subcategory);
            }

            if (!string.IsNullOrEmpty(search))
            {
                query = query.Where(p => p.Name.ToLower().Contains(search.ToLower()));
            }

            if (minPrice.HasValue)
            {
                query = query.Where(p => p.Price >= minPrice.Value);
            }

            if (maxPrice.HasValue)
            {
                query = query.Where(p => p.Price <= maxPrice.Value);
            }

            if (!string.IsNullOrEmpty(storeId))
            {
                query = query.Where(p => p.StoreId == storeId);
            }

            var total = await query.CountAsync();

            // Sort
            if (sort == "price_asc")
            {
                query = query.OrderBy(p => p.Price);
            }
            else if (sort == "price_desc")
            {
                query = query.OrderByDescending(p => p.Price);
            }
            else
            {
                query = query.OrderByDescending(p => p.CreatedAt);
            }

            var products = await query
                .Skip((page - 1) * perPage)
                .Take(perPage)
                .ToListAsync();

            var productDtos = products.Select(p => new ProductResponseDto
            {
                Id = p.Id,
                StoreId = p.StoreId,
                StoreName = p.Store.Name,
                Name = p.Name,
                Description = p.Description,
                Price = p.Price,
                DiscountPrice = p.DiscountPrice,
                Category = p.Category,
                Subcategory = p.Subcategory,
                ImageUrl = p.ImageUrl,
                Stock = p.Stock,
                Sizes = p.Sizes,
                Brand = p.Brand,
                ViewsCount = p.ViewsCount,
                CreatedAt = p.CreatedAt
            }).ToList();

            if (sort == "ai_recommend")
            {
                var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
                if (!string.IsNullOrEmpty(userId))
                {
                    productDtos = await _fashionDna.RankProductsByDnaAsync(userId, productDtos);
                }
            }

            var response = new ProductListResponseDto
            {
                Products = productDtos,
                Total = total,
                Page = page,
                PerPage = perPage
            };

            // Cache for 5 minutes
            await _cache.SetAsync(cacheKey, response, TimeSpan.FromMinutes(5));

            return Ok(response);
        }

        [HttpGet("{id}")]
        public async Task<IActionResult> GetProduct(string id)
        {
            var product = await _db.Products
                .Include(p => p.Store)
                .FirstOrDefaultAsync(p => p.Id == id);

            if (product == null)
            {
                return NotFound(new { detail = "المنتج غير موجود" });
            }

            // Atomically increment views count in database
            product.ViewsCount += 1;
            await _db.SaveChangesAsync();

            var response = new ProductResponseDto
            {
                Id = product.Id,
                StoreId = product.StoreId,
                StoreName = product.Store.Name,
                Name = product.Name,
                Description = product.Description,
                Price = product.Price,
                DiscountPrice = product.DiscountPrice,
                Category = product.Category,
                Subcategory = product.Subcategory,
                ImageUrl = product.ImageUrl,
                Stock = product.Stock,
                Sizes = product.Sizes,
                Brand = product.Brand,
                ViewsCount = product.ViewsCount,
                CreatedAt = product.CreatedAt
            };

            return Ok(response);
        }

        [Authorize]
        [RequireAccountContext]
        [HttpPost]
        public async Task<IActionResult> CreateProduct([FromBody] ProductCreateDto req)
        {
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.ProductsCreate);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            // The active business account's store is authoritative; a client-supplied
            // foreign StoreId is rejected.
            var store = await _db.Stores.FirstOrDefaultAsync(s => s.AccountId == _ctx.AccountId);
            if (store == null)
                return Error(404, "STORE_NOT_FOUND", "أنشئ متجر أولاً");
            if (!string.IsNullOrEmpty(req.StoreId) && req.StoreId != store.Id)
                return Error(403, "ACCOUNT_ACCESS_DENIED", "لا يمكنك إضافة منتج لمتجر لا تملكه");

            var product = new Product
            {
                StoreId = store.Id,
                Name = req.Name,
                Description = req.Description,
                Price = req.Price,
                DiscountPrice = req.DiscountPrice,
                Category = req.Category,
                Subcategory = req.Subcategory,
                ImageUrl = req.ImageUrl,
                Stock = req.Stock,
                IsActive = true
            };

            _db.Products.Add(product);
            await _db.SaveChangesAsync();
            await _cache.RemoveAsync("products_list_*");

            return StatusCode(201, ToDto(product, store.Name));
        }

        [Authorize]
        [RequireAccountContext]
        [HttpPut("{id}")]
        public async Task<IActionResult> UpdateProduct(string id, [FromBody] ProductUpdateDto req)
        {
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.ProductsEdit);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            var product = await _db.Products.Include(p => p.Store).FirstOrDefaultAsync(p => p.Id == id);
            if (product == null) return Error(404, "PRODUCT_NOT_FOUND", "المنتج غير موجود");

            // Authorize by the product's store belonging to the active account — never UserId.
            if (product.Store.AccountId != _ctx.AccountId)
                return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية تعديل هذا المنتج");

            product.Name = req.Name;
            product.Description = req.Description ?? product.Description;
            product.Price = req.Price;
            product.DiscountPrice = req.DiscountPrice ?? product.DiscountPrice;
            product.Category = req.Category;
            product.Subcategory = req.Subcategory ?? product.Subcategory;
            product.ImageUrl = req.ImageUrl ?? product.ImageUrl;
            product.Stock = req.Stock;
            product.IsActive = req.IsActive;

            await _db.SaveChangesAsync();
            await _cache.RemoveAsync("products_list_*");

            return Ok(ToDto(product, product.Store.Name));
        }

        [Authorize]
        [RequireAccountContext]
        [HttpDelete("{id}")]
        public async Task<IActionResult> DeleteProduct(string id)
        {
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.ProductsDelete);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            var product = await _db.Products.Include(p => p.Store).FirstOrDefaultAsync(p => p.Id == id);
            if (product == null) return Error(404, "PRODUCT_NOT_FOUND", "المنتج غير موجود");

            if (product.Store.AccountId != _ctx.AccountId)
                return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية حذف هذا المنتج");

            product.IsActive = false; // soft delete
            await _db.SaveChangesAsync();
            await _cache.RemoveAsync("products_list_*");

            return NoContent();
        }

        // ---- helpers ----
        private static ProductResponseDto ToDto(Product p, string storeName) => new()
        {
            Id = p.Id,
            StoreId = p.StoreId,
            StoreName = storeName,
            Name = p.Name,
            Description = p.Description,
            Price = p.Price,
            DiscountPrice = p.DiscountPrice,
            Category = p.Category,
            Subcategory = p.Subcategory,
            ImageUrl = p.ImageUrl,
            Stock = p.Stock,
            Sizes = p.Sizes,
            Brand = p.Brand,
            ViewsCount = p.ViewsCount,
            CreatedAt = p.CreatedAt
        };

        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
