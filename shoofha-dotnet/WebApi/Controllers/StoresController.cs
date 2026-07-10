using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Claims;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/stores")]
    public class StoresController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IRedisCacheService _cache;
        private readonly IStorageService _storage;

        public StoresController(
            ApplicationDbContext db,
            IRedisCacheService cache,
            IStorageService storage)
        {
            _db = db;
            _cache = cache;
            _storage = storage;
        }

        [HttpGet]
        public async Task<IActionResult> ListStores(
            [FromQuery] int page = 1,
            [FromQuery] int perPage = 20,
            [FromQuery] string? category = null,
            [FromQuery] string? search = null,
            [FromQuery] double? userLat = null,
            [FromQuery] double? userLng = null)
        {
            var cacheKey = $"stores_list_p{page}_pp{perPage}_c{category}_s{search}_lat{userLat}_lng{userLng}";
            var cached = await _cache.GetAsync<StoreListResponseDto>(cacheKey);
            if (cached != null)
            {
                return Ok(cached);
            }

            var query = _db.Stores.AsNoTracking().Where(s => s.IsActive);

            if (!string.IsNullOrEmpty(category))
            {
                query = query.Where(s => s.Category == category);
            }

            if (!string.IsNullOrEmpty(search))
            {
                query = query.Where(s => s.Name.ToLower().Contains(search.ToLower()));
            }

            var total = await query.CountAsync();

            var stores = await query
                .OrderByDescending(s => s.IsFeatured)
                .ThenByDescending(s => s.CreatedAt)
                .Skip((page - 1) * perPage)
                .Take(perPage)
                .ToListAsync();

            var storeIds = stores.Select(s => s.Id).ToList();

            // Bulk fetch followers
            var followersMap = await _db.StoreFollows
                .Where(sf => storeIds.Contains(sf.StoreId))
                .GroupBy(sf => sf.StoreId)
                .Select(g => new { StoreId = g.Key, Count = g.Count() })
                .ToDictionaryAsync(x => x.StoreId, x => x.Count);

            // Bulk fetch products count
            var productsMap = await _db.Products
                .Where(p => storeIds.Contains(p.StoreId))
                .GroupBy(p => p.StoreId)
                .Select(g => new { StoreId = g.Key, Count = g.Count() })
                .ToDictionaryAsync(x => x.StoreId, x => x.Count);

            var storeDtos = new List<StoreResponseDto>();
            foreach (var store in stores)
            {
                double distance = 0.0;
                if (userLat.HasValue && userLng.HasValue && store.Latitude.HasValue && store.Longitude.HasValue)
                {
                    distance = CalculateDistance(userLat.Value, userLng.Value, store.Latitude.Value, store.Longitude.Value);
                }

                storeDtos.Add(new StoreResponseDto
                {
                    Id = store.Id,
                    Name = store.Name,
                    Slug = store.Slug,
                    Description = store.Description,
                    Category = store.Category,
                    Phone = store.Phone,
                    LogoUrl = store.LogoUrl,
                    CoverUrl = store.CoverUrl,
                    Rating = store.Rating,
                    RatingCount = store.RatingCount,
                    Latitude = store.Latitude,
                    Longitude = store.Longitude,
                    IsFeatured = store.IsFeatured,
                    VerificationStatus = store.VerificationStatus,
                    IsVerified = store.VerificationStatus == "approved",
                    DistanceKm = Math.Round(distance, 1),
                    FollowersCount = followersMap.TryGetValue(store.Id, out var fCount) ? fCount : 0,
                    ProductsCount = productsMap.TryGetValue(store.Id, out var pCount) ? pCount : 0,
                    CreatedAt = store.CreatedAt
                });
            }

            var response = new StoreListResponseDto
            {
                Stores = storeDtos,
                Total = total,
                Page = page,
                PerPage = perPage
            };

            // Cache for 5 minutes
            await _cache.SetAsync(cacheKey, response, TimeSpan.FromMinutes(5));

            return Ok(response);
        }

        [HttpGet("{id}")]
        public async Task<IActionResult> GetStore(string id)
        {
            var store = await _db.Stores.AsNoTracking().FirstOrDefaultAsync(s => s.Id == id);
            if (store == null)
            {
                return NotFound(new { detail = "المتجر غير موجود" });
            }

            var followersCount = await _db.StoreFollows.CountAsync(sf => sf.StoreId == store.Id);
            var productsCount = await _db.Products.CountAsync(p => p.StoreId == store.Id);

            var response = new StoreResponseDto
            {
                Id = store.Id,
                Name = store.Name,
                Slug = store.Slug,
                Description = store.Description,
                Category = store.Category,
                Phone = store.Phone,
                LogoUrl = store.LogoUrl,
                CoverUrl = store.CoverUrl,
                Rating = store.Rating,
                RatingCount = store.RatingCount,
                Latitude = store.Latitude,
                Longitude = store.Longitude,
                IsFeatured = store.IsFeatured,
                VerificationStatus = store.VerificationStatus,
                IsVerified = store.VerificationStatus == "approved",
                DistanceKm = 0.0,
                FollowersCount = followersCount,
                ProductsCount = productsCount,
                CreatedAt = store.CreatedAt
            };

            return Ok(response);
        }

        [Authorize]
        [HttpPost]
        public async Task<IActionResult> CreateStore([FromBody] StoreCreateDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId))
            {
                return Unauthorized();
            }

            var user = await _db.Users.FindAsync(userId);
            if (user == null)
            {
                return Unauthorized();
            }

            // Check if user already owns a store
            var existingStore = await _db.Stores.AnyAsync(s => s.OwnerId == userId);
            if (existingStore)
            {
                return BadRequest(new { detail = "لديك متجر مسجل بالفعل" });
            }

            var slug = Slugify(req.Name);
            if (string.IsNullOrWhiteSpace(slug))
            {
                slug = "store-" + Guid.NewGuid().ToString().Substring(0, 8);
            }
            var slugExists = await _db.Stores.AnyAsync(s => s.Slug == slug);
            if (slugExists)
            {
                slug = $"{slug}-{Guid.NewGuid().ToString().Substring(0, 5)}";
            }

            var store = new Store
            {
                OwnerId = userId,
                Owner = user,
                Name = req.Name,
                Slug = slug,
                Description = req.Description,
                Category = req.Category,
                Phone = req.Phone,
                Latitude = req.Latitude,
                Longitude = req.Longitude,
                VerificationStatus = "draft",
                IsActive = true
            };

            // Grant merchant role to owner if they aren't admin
            if (user.Role == "user")
            {
                user.Role = "merchant";
            }

            _db.Stores.Add(store);
            await _db.SaveChangesAsync();

            // Clear general store caches
            await _cache.RemoveAsync("stores_list_*");

            return StatusCode(201, store);
        }

        [Authorize]
        [HttpPut("{id}")]
        public async Task<IActionResult> UpdateStore(string id, [FromBody] StoreUpdateDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var store = await _db.Stores.FirstOrDefaultAsync(s => s.Id == id);
            
            if (store == null)
            {
                return NotFound(new { detail = "المتجر غير موجود" });
            }

            if (store.OwnerId != userId && User.FindFirst(ClaimTypes.Role)?.Value != "admin")
            {
                return Forbid();
            }

            store.Description = req.Description ?? store.Description;
            store.Phone = req.Phone ?? store.Phone;
            store.LogoUrl = req.LogoUrl ?? store.LogoUrl;
            store.CoverUrl = req.CoverUrl ?? store.CoverUrl;
            store.Latitude = req.Latitude ?? store.Latitude;
            store.Longitude = req.Longitude ?? store.Longitude;

            await _db.SaveChangesAsync();

            return Ok(store);
        }

        [Authorize]
        [HttpPost("{id}/follow")]
        public async Task<IActionResult> FollowStore(string id)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var store = await _db.Stores.FindAsync(id);
            if (store == null)
            {
                return NotFound(new { detail = "المتجر غير موجود" });
            }

            var existing = await _db.StoreFollows.FirstOrDefaultAsync(sf => sf.UserId == userId && sf.StoreId == id);
            if (existing != null)
            {
                _db.StoreFollows.Remove(existing);
                await _db.SaveChangesAsync();
                return Ok(new { status = "success", followed = false, detail = "تم إلغاء المتابعة بنجاح" });
            }

            var follow = new StoreFollow
            {
                UserId = userId,
                StoreId = id
            };

            _db.StoreFollows.Add(follow);
            await _db.SaveChangesAsync();

            return Ok(new { status = "success", followed = true, detail = "تمت المتابعة بنجاح" });
        }

        [Authorize]
        [HttpPost("{id}/verify")]
        public async Task<IActionResult> SubmitVerification(string id, [FromBody] VerificationSubmitDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var store = await _db.Stores.FirstOrDefaultAsync(s => s.Id == id);

            if (store == null)
            {
                return NotFound(new { detail = "المتجر غير موجود" });
            }

            if (store.OwnerId != userId)
            {
                return Forbid();
            }

            store.CommercialRegisterUrl = req.CommercialRegisterUrl;
            store.NationalIdUrl = req.NationalIdUrl;
            store.Iban = req.Iban;
            store.IbanHolderName = req.IbanHolderName;
            store.VerificationStatus = "pending";
            store.SubmittedAt = DateTime.UtcNow;

            await _db.SaveChangesAsync();

            return Ok(new { status = "success", verification_status = "pending", detail = "تم تقديم المستندات للمراجعة بنجاح" });
        }

        // --- Helper Calculations ---
        private double CalculateDistance(double lat1, double lon1, double lat2, double lon2)
        {
            var r = 6371; // Earth radius in km
            var dLat = ToRadians(lat2 - lat1);
            var dLon = ToRadians(lon2 - lon1);
            var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
                    Math.Cos(ToRadians(lat1)) * Math.Cos(ToRadians(lat2)) *
                    Math.Sin(dLon / 2) * Math.Sin(dLon / 2);
            var c = 2 * Math.Asin(Math.Sqrt(a));
            return r * c;
        }

        private double ToRadians(double val) => (Math.PI / 180) * val;

        private string Slugify(string text)
        {
            text = text.ToLower().Trim();
            text = Regex.Replace(text, @"[^\w\s-]", "");
            text = Regex.Replace(text, @"[\s_]+", "-");
            return Regex.Replace(text, @"-+", "-").Trim('-');
        }
    }
}
