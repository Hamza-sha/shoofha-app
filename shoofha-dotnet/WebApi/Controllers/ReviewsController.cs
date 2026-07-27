using System;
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
    [ApiController]
    [Route("api/v1/reviews")]
    public class ReviewsController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IRedisCacheService _cache;
        private readonly IAccountContext _ctx;
        private readonly Microsoft.Extensions.Configuration.IConfiguration _config;

        public ReviewsController(ApplicationDbContext db, IRedisCacheService cache, IAccountContext ctx,
            Microsoft.Extensions.Configuration.IConfiguration config)
        {
            _db = db;
            _cache = cache;
            _ctx = ctx;
            _config = config;
        }

        /// <summary>Public review listing with safe Account author identity.</summary>
        [HttpGet]
        public async Task<IActionResult> ListReviews(
            [FromQuery] string? storeId = null,
            [FromQuery] string? productId = null,
            [FromQuery] int page = 1,
            [FromQuery] int perPage = 20)
        {
            var query = _db.Reviews.AsNoTracking().Include(r => r.User).AsQueryable();
            if (!string.IsNullOrEmpty(storeId)) query = query.Where(r => r.StoreId == storeId);
            if (!string.IsNullOrEmpty(productId)) query = query.Where(r => r.ProductId == productId);

            var total = await query.CountAsync();
            var reviews = await query
                .OrderByDescending(r => r.CreatedAt)
                .Skip((page - 1) * perPage).Take(perPage)
                .ToListAsync();

            // Resolve author account identity in one batch (safe fields only).
            var accountIds = reviews.Where(r => r.AuthorAccountId != null).Select(r => r.AuthorAccountId!).Distinct().ToList();
            var accounts = await _db.Accounts.AsNoTracking()
                .Where(a => accountIds.Contains(a.Id))
                .ToDictionaryAsync(a => a.Id, a => a);

            var dtos = reviews.Select(r => ToDto(r, r.AuthorAccountId != null && accounts.TryGetValue(r.AuthorAccountId, out var a) ? a : null, r.User)).ToList();
            return Ok(new ReviewListResponseDto { Reviews = dtos, Total = total, Page = page, PerPage = perPage });
        }

        [Authorize]
        [RequireAccountContext]
        [HttpPost]
        public async Task<IActionResult> CreateReview([FromBody] ReviewCreateDto req)
        {
            if (!_ctx.HasPermission(Permissions.ReviewsCreate)) return Denied();

            // Verified-purchase gate: the order must belong to the ACTIVE ACCOUNT and be delivered.
            var order = await _db.Orders.Include(o => o.Items).FirstOrDefaultAsync(o => o.Id == req.OrderId);
            if (order == null) return Error(404, "ORDER_NOT_FOUND", "الطلب المحدد غير موجود");
            if (order.BuyerAccountId != _ctx.AccountId)
                return Error(403, "ACCOUNT_ACCESS_DENIED", "لا يمكنك تقييم طلب لا يخص حسابك");
            if (order.Status.ToLower() != "delivered")
                return Error(400, "ORDER_NOT_DELIVERED", "لا يمكن تقييم الطلب قبل التوصيل الفعلي");

            // The order gate alone is not enough: it proves the caller bought
            // SOMETHING, not that they bought THIS. Without the two checks below, a
            // buyer with any one delivered order could post a verified-purchase
            // review against any store and any product in the catalogue — the
            // "verified purchase" badge would then be attached to a purchase that
            // never happened. The same scope rule is enforced on the upload side
            // (UploadController.EnsureDeliveredOrderAsync); keeping them identical
            // is deliberate.
            if (!string.Equals(req.StoreId, order.StoreId, StringComparison.Ordinal))
                return Error(403, "REVIEW_SCOPE_MISMATCH", "لا يمكن تقييم متجر خارج هذا الطلب");

            if (!string.IsNullOrEmpty(req.ProductId) &&
                !order.Items.Any(i => i.ProductId == req.ProductId))
                return Error(403, "REVIEW_SCOPE_MISMATCH", "لا يمكن تقييم منتج خارج هذا الطلب");
            // Configurable settle window after delivery (default 1h) — reduces impulsive/abusive
            // reviews before the buyer has actually used the product. See docs (A6).
            var minHours = _config.GetValue<double?>("Reviews:MinHoursAfterDelivery") ?? 1.0;
            if (minHours > 0 && DateTime.UtcNow - order.CreatedAt < TimeSpan.FromHours(minHours))
                return Error(400, "REVIEW_TOO_EARLY", $"لا يمكن تقييم الطلب قبل مرور {minHours} ساعة على استلامه");

            var rateKey = $"reviews_today:{_ctx.AccountId}";
            var reviewsToday = await _cache.GetAsync<int?>(rateKey) ?? 0;
            if (reviewsToday >= 5)
                return Error(400, "REVIEW_RATE_LIMIT", "لقد تجاوزت الحد الأقصى للتقييمات اليومية (5)");

            // One review per account per product.
            var dup = await _db.Reviews.AnyAsync(r =>
                r.AuthorAccountId == _ctx.AccountId && r.StoreId == req.StoreId && r.ProductId == req.ProductId);
            if (dup) return Error(400, "REVIEW_DUPLICATE", "لقد قمت بتقييم هذا المنتج بالفعل");

            if (!string.IsNullOrEmpty(req.Comment) && req.Comment.Length < 10)
                return Error(400, "REVIEW_TOO_SHORT", "يجب ألا يقل نص التقييم عن 10 أحرف");

            var review = new Review
            {
                AuthorAccountId = _ctx.AccountId, // authoritative, server-set
                UserId = _ctx.UserId,             // compat/audit
                StoreId = req.StoreId,
                ProductId = req.ProductId,
                Rating = req.Rating,
                Comment = req.Comment,
                VideoUrl = req.VideoUrl
            };
            _db.Reviews.Add(review);

            var store = await _db.Stores.FindAsync(req.StoreId);
            if (store != null)
            {
                var currentTotal = store.Rating * store.RatingCount;
                store.RatingCount += 1;
                store.Rating = Math.Round((currentTotal + req.Rating) / store.RatingCount, 1);
            }
            await _db.SaveChangesAsync();
            await _cache.SetAsync(rateKey, reviewsToday + 1, TimeSpan.FromDays(1));

            var account = await _db.Accounts.FindAsync(_ctx.AccountId);
            return StatusCode(201, ToDto(review, account, null));
        }

        [Authorize]
        [RequireAccountContext]
        [HttpPut("{id}")]
        public async Task<IActionResult> UpdateReview(string id, [FromBody] ReviewUpdateDto req)
        {
            if (!_ctx.HasPermission(Permissions.ReviewsEditOwn)) return Denied();

            var review = await _db.Reviews.FirstOrDefaultAsync(r => r.Id == id);
            if (review == null) return Error(404, "REVIEW_NOT_FOUND", "التقييم غير موجود");
            if (review.AuthorAccountId != _ctx.AccountId)
                return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية تعديل هذا التقييم");

            review.Rating = req.Rating;
            review.Comment = req.Comment;
            review.VideoUrl = req.VideoUrl ?? review.VideoUrl;
            await _db.SaveChangesAsync();

            var account = await _db.Accounts.FindAsync(_ctx.AccountId);
            return Ok(ToDto(review, account, null));
        }

        [Authorize]
        [RequireAccountContext]
        [HttpDelete("{id}")]
        public async Task<IActionResult> DeleteReview(string id)
        {
            if (!_ctx.HasPermission(Permissions.ReviewsDeleteOwn)) return Denied();

            var review = await _db.Reviews.FirstOrDefaultAsync(r => r.Id == id);
            if (review == null) return Error(404, "REVIEW_NOT_FOUND", "التقييم غير موجود");
            if (review.AuthorAccountId != _ctx.AccountId)
                return Error(403, "ACCOUNT_ACCESS_DENIED", "لا تملك صلاحية حذف هذا التقييم");

            _db.Reviews.Remove(review);
            await _db.SaveChangesAsync();
            return NoContent();
        }

        // ---- helpers ----
        private static ReviewResponseDto ToDto(Review r, Account? account, User? legacyUser) => new()
        {
            Id = r.Id,
            AuthorAccountId = r.AuthorAccountId,
            AuthorUsername = account?.Username,
            AuthorType = account?.AccountType,
            AuthorVerified = account?.IsVerified ?? false,
            UserId = r.UserId,
            UserName = account?.DisplayName ?? legacyUser?.Name ?? "مستخدم",
            UserAvatar = account?.AvatarUrl ?? legacyUser?.AvatarUrl,
            Rating = r.Rating,
            Comment = r.Comment,
            VideoUrl = r.VideoUrl,
            CreatedAt = r.CreatedAt
        };

        private IActionResult Denied() => Error(403, "ACCOUNT_PERMISSION_DENIED", "لا تملك الصلاحية المطلوبة");
        private IActionResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });
    }
}
