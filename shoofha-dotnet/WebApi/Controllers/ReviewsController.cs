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

            // The video must be one WE stored, for THIS caller, under the
            // review_video purpose, scoped to THIS order/store/product. Without this
            // the upload endpoint's authorization was unreachable — see
            // ResolveVideoAsync.
            var (videoOk, videoUrl, videoFailure) = await ResolveVideoAsync(
                req.VideoUrl, req.OrderId, req.StoreId, req.ProductId);
            if (!videoOk) return videoFailure!;

            var review = new Review
            {
                AuthorAccountId = _ctx.AccountId, // authoritative, server-set
                UserId = _ctx.UserId,             // compat/audit
                StoreId = req.StoreId,
                ProductId = req.ProductId,
                Rating = req.Rating,
                Comment = req.Comment,
                VideoUrl = videoUrl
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

            // THE UPDATE PATH WAS THE HOLE. Create could be hardened all it liked;
            // a caller could create a clean review and then PUT any URL they wanted
            // into it. The same resolution runs here, scoped to the review's own
            // store and product.
            var (videoOk, videoUrl, videoFailure) = await ResolveVideoAsync(
                req.VideoUrl, orderId: null, review.StoreId, review.ProductId);
            if (!videoOk) return videoFailure!;

            review.Rating = req.Rating;
            review.Comment = req.Comment;

            // Omitting the field leaves the existing video in place; supplying one
            // replaces it, and only a verified one can get this far.
            review.VideoUrl = videoUrl ?? review.VideoUrl;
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

        /// <summary>
        /// Turns a client-supplied media URL into a video reference the server
        /// itself authorized — or refuses it.
        ///
        /// WHY THIS EXISTS. `VideoUrl` was stored verbatim from the request body.
        /// The upload endpoint had been hardened so that a `review_video` requires a
        /// delivered, caller-owned order, but nothing connected that check to the
        /// field it was protecting. A caller could ignore the upload endpoint
        /// entirely and post `video_url: "https://anywhere/whatever.mp4"`, which
        /// then rendered inside a "verified purchase" review — arbitrary
        /// third-party content under Shoofha's badge, and an SSRF/tracking surface
        /// for whoever viewed it. They could equally replay a URL belonging to
        /// another account's upload.
        ///
        /// Every fact below comes from `UploadReferences`, written by the server at
        /// the moment it authorized the upload. Nothing is inferred from the URL
        /// string: parsing an object key out of an attacker-supplied URL would just
        /// be asking the attacker what the answer is.
        ///
        /// The checks are, in order: the URL must resolve to a stored reference at
        /// all; it must belong to the ACTIVE ACCOUNT; its purpose must be
        /// `review_video`; and its recorded order/store/product scope must match the
        /// review being written.
        /// </summary>
        private async Task<(bool Ok, string? Url, IActionResult? Failure)> ResolveVideoAsync(
            string? requestedUrl, string? orderId, string storeId, string? productId)
        {
            if (string.IsNullOrWhiteSpace(requestedUrl)) return (true, null, null);

            var reference = await _db.UploadReferences
                .AsNoTracking()
                .FirstOrDefaultAsync(u => u.Url == requestedUrl);

            // An external URL, a made-up one, or one whose upload was never
            // recorded. All three are the same answer: this is not ours.
            if (reference == null)
                return (false, null, Error(400, "REVIEW_VIDEO_NOT_RECOGNISED",
                    "رابط الفيديو غير معروف. يجب رفع الفيديو عبر التطبيق أولاً"));

            if (!string.Equals(reference.AccountId, _ctx.AccountId, StringComparison.Ordinal))
                return (false, null, Error(403, "ACCOUNT_ACCESS_DENIED",
                    "لا يمكنك استخدام ملف لا يخص حسابك"));

            // A product image or a store logo must not become a review video by
            // being pasted into a different field.
            if (!string.Equals(reference.Purpose, ReviewVideoPurpose, StringComparison.Ordinal))
                return (false, null, Error(400, "REVIEW_VIDEO_PURPOSE_INVALID",
                    "هذا الملف غير مخصص لفيديو التقييم"));

            // The upload was bound to one order at upload time. On create the caller
            // names the order, and the two must agree.
            if (orderId != null &&
                !string.Equals(reference.OrderId, orderId, StringComparison.Ordinal))
            {
                return (false, null, Error(403, "REVIEW_SCOPE_MISMATCH",
                    "الفيديو مرتبط بطلب مختلف"));
            }

            if (!string.Equals(reference.StoreId, storeId, StringComparison.Ordinal))
                return (false, null, Error(403, "REVIEW_SCOPE_MISMATCH",
                    "الفيديو مرتبط بمتجر مختلف"));

            // A video uploaded for the whole order (no product) may back a review of
            // any product on that order; one uploaded for a specific product may not
            // be moved to another.
            if (!string.IsNullOrEmpty(reference.ProductId) &&
                !string.Equals(reference.ProductId, productId, StringComparison.Ordinal))
            {
                return (false, null, Error(403, "REVIEW_SCOPE_MISMATCH",
                    "الفيديو مرتبط بمنتج مختلف"));
            }

            await MarkConsumedAsync(reference.ObjectKey);

            // The STORED url, not the request's. They are equal here by construction;
            // returning the stored one makes that explicit and keeps the request
            // string out of the database.
            return (true, reference.Url, null);
        }

        /// <summary>Records that a reference has been attached, for operational
        /// visibility of orphaned objects. Never a one-shot lock: a caller may
        /// legitimately re-attach the same video when editing their own review.</summary>
        private async Task MarkConsumedAsync(string objectKey)
        {
            var tracked = await _db.UploadReferences
                .FirstOrDefaultAsync(u => u.ObjectKey == objectKey);

            if (tracked != null && tracked.ConsumedAt == null)
                tracked.ConsumedAt = DateTime.UtcNow;
        }

        /// <summary>Must match the purpose key in
        /// <c>UploadController.Purposes</c>.</summary>
        private const string ReviewVideoPurpose = "review_video";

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
