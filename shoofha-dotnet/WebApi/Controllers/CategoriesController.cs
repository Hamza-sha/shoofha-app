using System;
using System.Collections.Generic;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/categories")]
    public class CategoriesController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IRedisCacheService _cache;

        public CategoriesController(ApplicationDbContext db, IRedisCacheService cache)
        {
            _db = db;
            _cache = cache;
        }

        [HttpGet]
        public async Task<IActionResult> ListCategories()
        {
            var cacheKey = "categories_list";
            var cached = await _cache.GetAsync<List<CategoryResponseDto>>(cacheKey);
            if (cached != null)
            {
                return Ok(cached);
            }

            var categories = await _db.Categories
                .AsNoTracking()
                .Where(c => c.IsActive)
                .OrderBy(c => c.SortOrder)
                .ToListAsync();

            var response = new List<CategoryResponseDto>();
            foreach (var c in categories)
            {
                var subs = string.IsNullOrEmpty(c.Subcategories) 
                    ? new List<string>() 
                    : JsonSerializer.Deserialize<List<string>>(c.Subcategories) ?? new List<string>();

                response.Add(new CategoryResponseDto
                {
                    Id = c.Id,
                    Name = c.Name,
                    NameAr = c.NameAr,
                    Slug = c.Slug,
                    Icon = c.Icon,
                    Color = c.Color,
                    Subcategories = subs
                });
            }

            // Cache for 1 hour
            await _cache.SetAsync(cacheKey, response, TimeSpan.FromHours(1));

            return Ok(response);
        }

        [HttpGet("{slug}")]
        public async Task<IActionResult> GetCategory(string slug)
        {
            var c = await _db.Categories
                .AsNoTracking()
                .FirstOrDefaultAsync(cat => cat.Slug == slug);

            if (c == null)
            {
                return NotFound(new { detail = "التصنيف غير موجود" });
            }

            var subs = string.IsNullOrEmpty(c.Subcategories) 
                ? new List<string>() 
                : JsonSerializer.Deserialize<List<string>>(c.Subcategories) ?? new List<string>();

            return Ok(new CategoryResponseDto
            {
                Id = c.Id,
                Name = c.Name,
                NameAr = c.NameAr,
                Slug = c.Slug,
                Icon = c.Icon,
                Color = c.Color,
                Subcategories = subs
            });
        }

        [HttpPost("seed")]
        public async Task<IActionResult> SeedCategories()
        {
            var count = await _db.Categories.CountAsync();
            if (count > 0)
            {
                return Ok(new { message = "التصنيفات موجودة مسبقاً" });
            }

            var defaults = new List<(string slug, string nameAr, string icon, string color, List<string> subs)>
            {
                ("furniture", "أثاث ومفروشات", "chair_outlined", "5D4037", new List<string>{"كنب", "طاولات", "إضاءة", "ديكور"}),
                ("food", "طعام ومشروبات", "restaurant_menu", "BF360C", new List<string>{"مطاعم", "كافيهات", "حلويات", "توصيل"}),
                ("fashion", "موضة وأزياء", "checkroom_outlined", "880E4F", new List<string>{"رجالي", "نسائي", "أطفال", "أحذية", "إكسسوارات"}),
                ("tech", "إلكترونيات", "devices_other", "1B2757", new List<string>{"موبايلات", "لابتوبات", "إكسسوارات", "ألعاب"}),
                ("beauty", "جمال وعناية", "brush_outlined", "8C3FAF", new List<string>{"مكياج", "عطور", "شعر", "بشرة"}),
                ("gifts", "هدايا ومناسبات", "card_giftcard_outlined", "3D155F", new List<string>{"أعراس", "أعياد ميلاد", "مناسبات", "تغليف"})
            };

            for (int i = 0; i < defaults.Count; i++)
            {
                var item = defaults[i];
                var cat = new Category
                {
                    Name = item.slug,
                    NameAr = item.nameAr,
                    Slug = item.slug,
                    Icon = item.icon,
                    Color = item.color,
                    SortOrder = i,
                    Subcategories = JsonSerializer.Serialize(item.subs),
                    IsActive = true
                };
                _db.Categories.Add(cat);
            }

            await _db.SaveChangesAsync();

            // Clear cache
            await _cache.RemoveAsync("categories_list");

            return Ok(new { message = "تم إنشاء 6 تصنيفات بنجاح" });
        }
    }
}
