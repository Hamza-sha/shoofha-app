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
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/stores")]
    public class StoresController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IRedisCacheService _cache;
        private readonly IStorageService _storage;
        private readonly IAccountContext _ctx;

        public StoresController(
            ApplicationDbContext db,
            IRedisCacheService cache,
            IStorageService storage,
            IAccountContext ctx)
        {
            _db = db;
            _cache = cache;
            _storage = storage;
            _ctx = ctx;
        }

        // ─────────────────────────────────────────────────────────────
        //  Public listing / details
        // ─────────────────────────────────────────────────────────────

        [HttpGet]
        public async Task<IActionResult> ListStores(
            [FromQuery] int page = 1,
            [FromQuery(Name = "per_page")] int perPage = 20,
            [FromQuery] string? category = null,
            [FromQuery] string? search = null,
            [FromQuery(Name = "lat")] double? userLat = null,
            [FromQuery(Name = "lng")] double? userLng = null)
        {
            var query = _db.Stores.AsNoTracking().Where(s => s.IsActive);

            if (!string.IsNullOrEmpty(category))
                query = query.Where(s => s.Category == category);
            if (!string.IsNullOrEmpty(search))
                query = query.Where(s => s.Name.ToLower().Contains(search.ToLower()));

            var total = await query.CountAsync();

            var stores = await query
                .OrderByDescending(s => s.IsFeatured)
                .ThenByDescending(s => s.CreatedAt)
                .Skip((page - 1) * perPage)
                .Take(perPage)
                .ToListAsync();

            var storeIds = stores.Select(s => s.Id).ToList();
            var followersMap = await CountByStoreAsync(_db.StoreFollows.Where(sf => storeIds.Contains(sf.StoreId)), sf => sf.StoreId);
            var productsMap = await CountByStoreAsync(_db.Products.Where(p => storeIds.Contains(p.StoreId)), p => p.StoreId);

            var storeDtos = stores.Select(store =>
            {
                double distance = 0.0;
                if (userLat.HasValue && userLng.HasValue && store.Latitude.HasValue && store.Longitude.HasValue)
                    distance = CalculateDistance(userLat.Value, userLng.Value, store.Latitude.Value, store.Longitude.Value);

                return MapStore(store,
                    followersMap.TryGetValue(store.Id, out var f) ? f : 0,
                    productsMap.TryGetValue(store.Id, out var p) ? p : 0,
                    Math.Round(distance, 1));
            }).ToList();

            return Ok(new StoreListResponseDto
            {
                Stores = storeDtos,
                Total = total,
                Page = page,
                PerPage = perPage
            });
        }

        [HttpGet("{id}")]
        public async Task<IActionResult> GetStore(string id)
        {
            var store = await _db.Stores.AsNoTracking().FirstOrDefaultAsync(s => s.Id == id);
            if (store == null) return NotFoundStore();

            var followers = await _db.StoreFollows.CountAsync(sf => sf.StoreId == store.Id);
            var products = await _db.Products.CountAsync(p => p.StoreId == store.Id);
            return Ok(MapStore(store, followers, products, 0.0));
        }

        // ─────────────────────────────────────────────────────────────
        //  Merchant self-service (/me/*) — literal segments win over {id}
        // ─────────────────────────────────────────────────────────────

        [Authorize]
        [RequireAccountContext]
        [HttpGet("me/store")]
        public async Task<IActionResult> GetMyStore()
        {
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.StoreView);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            // Resolve by the ACTIVE business account, never by Store.OwnerId.
            var store = await _db.Stores.AsNoTracking().FirstOrDefaultAsync(s => s.AccountId == _ctx.AccountId);
            if (store == null) return NotFoundStore();

            var followers = await _db.StoreFollows.CountAsync(sf => sf.StoreId == store.Id);
            var products = await _db.Products.CountAsync(p => p.StoreId == store.Id);
            return Ok(MapStore(store, followers, products, 0.0));
        }

        // The active ACCOUNT's followed stores (each account has independent follow state).
        [Authorize]
        [RequireAccountContext]
        [HttpGet("me/following")]
        public async Task<IActionResult> GetMyFollowing(
            [FromQuery] int page = 1,
            [FromQuery(Name = "per_page")] int perPage = 50)
        {
            var followedIds = await _db.StoreFollows
                .Where(sf => sf.FollowerAccountId == _ctx.AccountId)
                .Select(sf => sf.StoreId)
                .ToListAsync();

            if (followedIds.Count == 0)
                return Ok(new StoreListResponseDto { Stores = new(), Total = 0, Page = page, PerPage = perPage });

            var query = _db.Stores.AsNoTracking().Where(s => followedIds.Contains(s.Id) && s.IsActive);
            var total = await query.CountAsync();
            var stores = await query.Skip((page - 1) * perPage).Take(perPage).ToListAsync();

            var storeIds = stores.Select(s => s.Id).ToList();
            var followersMap = await CountByStoreAsync(_db.StoreFollows.Where(sf => storeIds.Contains(sf.StoreId)), sf => sf.StoreId);
            var productsMap = await CountByStoreAsync(_db.Products.Where(p => storeIds.Contains(p.StoreId)), p => p.StoreId);

            var dtos = stores.Select(s => MapStore(s,
                followersMap.TryGetValue(s.Id, out var f) ? f : 0,
                productsMap.TryGetValue(s.Id, out var p) ? p : 0, 0.0)).ToList();

            return Ok(new StoreListResponseDto { Stores = dtos, Total = total, Page = page, PerPage = perPage });
        }

        [Authorize]
        [RequireAccountContext]
        [HttpGet("me/verification")]
        public async Task<IActionResult> GetMyVerification()
        {
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.VerificationView);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            var store = await _db.Stores.AsNoTracking().FirstOrDefaultAsync(s => s.AccountId == _ctx.AccountId);
            if (store == null) return NotFoundStore();

            return Ok(new VerificationStatusResponseDto
            {
                VerificationStatus = store.VerificationStatus,
                SubmittedAt = store.SubmittedAt,
                VerifiedAt = store.VerifiedAt,
                RejectionReason = store.RejectionReason,
                HasCommercialRegister = !string.IsNullOrEmpty(store.CommercialRegisterUrl),
                HasNationalId = !string.IsNullOrEmpty(store.NationalIdUrl),
                HasIban = !string.IsNullOrEmpty(store.Iban)
            });
        }

        [Authorize]
        [RequireAccountContext]
        [HttpPost("me/verification/submit")]
        public async Task<IActionResult> SubmitMyVerification([FromBody] VerificationSubmitDto req)
        {
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.VerificationSubmit);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            var store = await _db.Stores.FirstOrDefaultAsync(s => s.AccountId == _ctx.AccountId);
            if (store == null)
                return NotFound(new { code = "STORE_NOT_FOUND", message = "أنشئ متجر أولاً", detail = "أنشئ متجر أولاً" });

            if (store.VerificationStatus == "approved")
                return Error(400, "ALREADY_VERIFIED", "متجرك موثّق بالفعل");
            if (store.VerificationStatus == "pending")
                return Error(400, "VERIFICATION_PENDING", "طلبك قيد المراجعة");

            var iban = (req.Iban ?? "").Replace(" ", "").ToUpperInvariant();
            if (!(iban.StartsWith("JO") && iban.Length == 30))
                return Error(400, "INVALID_IBAN", "رقم IBAN غير صحيح (مثال: JO94CBJO0010000000000131000302)");

            store.CommercialRegisterUrl = req.CommercialRegisterUrl;
            store.NationalIdUrl = req.NationalIdUrl;
            store.Iban = iban;
            store.IbanHolderName = req.IbanHolderName?.Trim();
            store.VerificationStatus = "pending";
            store.SubmittedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();

            return Ok(new VerificationStatusResponseDto
            {
                VerificationStatus = store.VerificationStatus,
                SubmittedAt = store.SubmittedAt,
                HasCommercialRegister = true,
                HasNationalId = true,
                HasIban = true
            });
        }

        [Authorize]
        [RequireAccountContext]
        [HttpGet("me/analytics")]
        public async Task<IActionResult> GetMyAnalytics()
        {
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.AnalyticsView);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            var store = await _db.Stores.AsNoTracking().FirstOrDefaultAsync(s => s.AccountId == _ctx.AccountId);
            if (store == null) return NotFoundStore();

            var productsCount = await _db.Products.CountAsync(p => p.StoreId == store.Id);
            var followersCount = await _db.StoreFollows.CountAsync(sf => sf.StoreId == store.Id);
            var reelsCount = await _db.Reels.CountAsync(r => r.StoreId == store.Id);
            var totalOrders = await _db.Orders.CountAsync(o => o.StoreId == store.Id);
            var pendingOrders = await _db.Orders.CountAsync(o => o.StoreId == store.Id && o.Status == "pending");
            var deliveredOrders = await _db.Orders.CountAsync(o => o.StoreId == store.Id && o.Status == "delivered");
            var reviewsCount = await _db.Reviews.CountAsync(r => r.StoreId == store.Id);

            var totalRevenue = await _db.Orders
                .Where(o => o.StoreId == store.Id)
                .SumAsync(o => (double?)o.Total) ?? 0.0;
            var totalViews = await _db.Products
                .Where(p => p.StoreId == store.Id)
                .SumAsync(p => (int?)p.ViewsCount) ?? 0;

            var reels = await _db.Reels.AsNoTracking()
                .Where(r => r.StoreId == store.Id)
                .OrderByDescending(r => r.CreatedAt)
                .ToListAsync();

            // NOTE: clicks/saves/sales/completions/revenue per reel are not yet
            // instrumented in the .NET model → reported as 0 (real: unrecorded).
            var reelDetails = reels.Select(r => new ReelAnalyticsDto
            {
                Id = r.Id,
                Title = r.Caption,
                ThumbnailUrl = null,
                ViewsCount = r.ViewsCount,
                LikesCount = r.LikesCount,
                SavesCount = 0,
                ClicksCount = 0,
                CompletionsCount = 0,
                SalesCount = 0,
                Revenue = 0.0
            }).ToList();

            return Ok(new StoreAnalyticsResponseDto
            {
                StoreId = store.Id,
                StoreName = store.Name,
                Rating = store.Rating,
                RatingCount = store.RatingCount,
                ProductsCount = productsCount,
                FollowersCount = followersCount,
                ReelsCount = reelsCount,
                TotalOrders = totalOrders,
                TotalRevenue = Math.Round(totalRevenue, 2),
                PendingOrders = pendingOrders,
                DeliveredOrders = deliveredOrders,
                ReviewsCount = reviewsCount,
                TotalViews = totalViews,
                ReelsDetails = reelDetails
            });
        }

        // ─────────────────────────────────────────────────────────────
        //  Create / update / follow
        // ─────────────────────────────────────────────────────────────

        [Authorize]
        [RequireAccountContext]
        [HttpPost]
        public async Task<IActionResult> CreateStore([FromBody] StoreCreateDto req)
        {
            // Requires an active BUSINESS account with store.create. A Personal/Creator
            // account cannot create a Store.
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.StoreCreate);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            // One primary Store per Business Account.
            if (await _db.Stores.AnyAsync(s => s.AccountId == _ctx.AccountId))
                return Error(400, "STORE_ALREADY_EXISTS", "هذا الحساب التجاري لديه متجر بالفعل");

            var slug = SlugGenerator.Generate(req.Name);
            if (await _db.Stores.AnyAsync(s => s.Slug == slug))
                slug = $"{slug}-{Guid.NewGuid().ToString("N").Substring(0, 5)}";

            var store = new Store
            {
                AccountId = _ctx.AccountId,   // authoritative owner
                OwnerId = _ctx.UserId,        // compatibility/audit field (not an authz source)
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

            // Keep the legacy global role flag in sync for back-compat consumers.
            var user = await _db.Users.FindAsync(_ctx.UserId);
            if (user != null && user.Role == "user") user.Role = "merchant";

            _db.Stores.Add(store);
            await _db.SaveChangesAsync();

            return StatusCode(201, MapStore(store, 0, 0, 0.0));
        }

        [Authorize]
        [RequireAccountContext]
        [HttpPut("{id}")]
        public async Task<IActionResult> UpdateStore(string id, [FromBody] StoreUpdateDto req)
        {
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.StoreEdit);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            var store = await _db.Stores.FirstOrDefaultAsync(s => s.Id == id);
            if (store == null) return NotFoundStore();

            // Ownership is the active account matching the store's AccountId — never UserId.
            if (store.AccountId != _ctx.AccountId)
                return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية الوصول إلى هذا المتجر");

            store.Description = req.Description ?? store.Description;
            store.Phone = req.Phone ?? store.Phone;
            store.LogoUrl = req.LogoUrl ?? store.LogoUrl;
            store.CoverUrl = req.CoverUrl ?? store.CoverUrl;
            store.Latitude = req.Latitude ?? store.Latitude;
            store.Longitude = req.Longitude ?? store.Longitude;
            await _db.SaveChangesAsync();

            var followers = await _db.StoreFollows.CountAsync(sf => sf.StoreId == store.Id);
            var products = await _db.Products.CountAsync(p => p.StoreId == store.Id);
            return Ok(MapStore(store, followers, products, 0.0));
        }

        // Idempotent follow: PUT = followed after, DELETE = unfollowed after. Repeated calls stable.
        [Authorize]
        [RequireAccountContext]
        [HttpPut("{id}/follow")]
        public async Task<IActionResult> PutFollow(string id)
        {
            if (!_ctx.HasPermission(Permissions.SocialFollow))
                return Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");

            var store = await _db.Stores.FindAsync(id);
            if (store == null) return NotFoundStore();

            var existing = await _db.StoreFollows
                .FirstOrDefaultAsync(sf => sf.FollowerAccountId == _ctx.AccountId && sf.StoreId == id);
            if (existing == null)
            {
                _db.StoreFollows.Add(new StoreFollow { FollowerAccountId = _ctx.AccountId, UserId = _ctx.UserId, StoreId = id });
                await _db.SaveChangesAsync();
            }
            return Ok(new { status = "success", followed = true });
        }

        // DEPRECATED toggle — kept for the current Flutter client only. New code must use
        // PUT/DELETE /stores/{id}/follow. Removal planned once Flutter migrates.
        [Authorize]
        [RequireAccountContext]
        [HttpPost("{id}/follow")]
        public async Task<IActionResult> FollowStore(string id)
        {
            if (!_ctx.HasPermission(Permissions.SocialFollow))
                return Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");

            var store = await _db.Stores.FindAsync(id);
            if (store == null) return NotFoundStore();

            var existing = await _db.StoreFollows
                .FirstOrDefaultAsync(sf => sf.FollowerAccountId == _ctx.AccountId && sf.StoreId == id);
            if (existing != null)
            {
                _db.StoreFollows.Remove(existing);
                await _db.SaveChangesAsync();
                return Ok(new { status = "success", followed = false, detail = "تم إلغاء المتابعة بنجاح" });
            }

            _db.StoreFollows.Add(new StoreFollow
            {
                FollowerAccountId = _ctx.AccountId,
                UserId = _ctx.UserId, // compat/audit
                StoreId = id
            });
            await _db.SaveChangesAsync();
            return Ok(new { status = "success", followed = true, detail = "تمت المتابعة بنجاح" });
        }

        [Authorize]
        [RequireAccountContext]
        [HttpDelete("{id}/follow")]
        public async Task<IActionResult> UnfollowStore(string id)
        {
            if (!_ctx.HasPermission(Permissions.SocialFollow))
                return Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");

            var existing = await _db.StoreFollows
                .FirstOrDefaultAsync(sf => sf.FollowerAccountId == _ctx.AccountId && sf.StoreId == id);
            if (existing != null)
            {
                _db.StoreFollows.Remove(existing);
                await _db.SaveChangesAsync();
            }
            return Ok(new { status = "success", followed = false });
        }

        // ─────────────────────────────────────────────────────────────
        //  Helpers
        // ─────────────────────────────────────────────────────────────

        private static StoreResponseDto MapStore(Store store, int followers, int products, double distanceKm) =>
            new()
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
                DistanceKm = distanceKm,
                FollowersCount = followers,
                ProductsCount = products,
                CreatedAt = store.CreatedAt
            };

        private static async Task<Dictionary<string, int>> CountByStoreAsync<T>(
            IQueryable<T> source, System.Linq.Expressions.Expression<Func<T, string>> keySelector)
        {
            return await source
                .GroupBy(keySelector)
                .Select(g => new { StoreId = g.Key, Count = g.Count() })
                .ToDictionaryAsync(x => x.StoreId, x => x.Count);
        }

        private string? CurrentUserId() => User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
        private IActionResult NotFoundStore() =>
            NotFound(new { code = "STORE_NOT_FOUND", message = "المتجر غير موجود", detail = "المتجر غير موجود" });
        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });

        private double CalculateDistance(double lat1, double lon1, double lat2, double lon2)
        {
            const double r = 6371;
            var dLat = ToRadians(lat2 - lat1);
            var dLon = ToRadians(lon2 - lon1);
            var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
                    Math.Cos(ToRadians(lat1)) * Math.Cos(ToRadians(lat2)) *
                    Math.Sin(dLon / 2) * Math.Sin(dLon / 2);
            return r * (2 * Math.Asin(Math.Sqrt(a)));
        }
        private double ToRadians(double val) => (Math.PI / 180) * val;
    }
}
