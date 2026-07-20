using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    /// <summary>
    /// Real /reels endpoints (SD2A). Until now the Flutter client called routes
    /// that only ever existed on the retired Python backend — merchants could
    /// not list or publish reels and every like/save/view 404'd. Contract keeps
    /// the LEGACY list keys (reels/total/page/per_page — see CLAUDE.md contract
    /// rules) so existing client code works unchanged. This is a plain
    /// chronological/list API — discovery ranking lives exclusively in
    /// GET /api/v1/feed.
    /// </summary>
    [ApiController]
    [Route("api/v1/reels")]
    public class ReelsController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IAccountContext _ctx;

        public ReelsController(ApplicationDbContext db, IAccountContext ctx)
        {
            _db = db;
            _ctx = ctx;
        }

        private ObjectResult Error(int status, string code, string message) =>
            StatusCode(status, new { code, message, detail = message, errors = new { } });

        private object MapReel(Reel r, string storeName, string storeCategory) => new
        {
            id = r.Id,
            store_id = r.StoreId,
            store_name = storeName,
            store_category = storeCategory,
            title = r.Caption ?? "",
            subtitle = "",
            video_url = r.VideoUrl,
            likes_count = r.LikesCount,
            views_count = r.ViewsCount,
            saves_count = 0, // no per-reel saves counter column yet
            created_at = r.CreatedAt
        };

        /// <summary>Public chronological list. `following_only` needs an account context.</summary>
        [HttpGet]
        public async Task<IActionResult> ListReels(
            [FromQuery] int page = 1,
            [FromQuery(Name = "per_page")] int perPage = 20,
            [FromQuery] string? category = null,
            [FromQuery(Name = "store_id")] string? storeId = null,
            [FromQuery] string? search = null,
            [FromQuery(Name = "following_only")] bool followingOnly = false,
            CancellationToken ct = default)
        {
            page = Math.Max(1, page);
            perPage = Math.Clamp(perPage, 1, 50);

            var query = _db.Reels.AsNoTracking()
                .Where(r => r.Store.IsActive && r.Store.VerificationStatus == "approved");

            if (!string.IsNullOrWhiteSpace(category))
                query = query.Where(r => r.Store.Category == category);
            if (!string.IsNullOrWhiteSpace(storeId))
                query = query.Where(r => r.StoreId == storeId);
            if (!string.IsNullOrWhiteSpace(search))
            {
                var term = search.Trim().ToLowerInvariant();
                // Literal text match — search is search, not ranking.
                query = query.Where(r =>
                    (r.Caption != null && r.Caption.ToLower().Contains(term))
                    || r.Store.Name.ToLower().Contains(term));
            }

            if (followingOnly)
            {
                // Follows belong to the ACTIVE account. Resolve it live; reject guests.
                var resolver = HttpContext.RequestServices
                    .GetService(typeof(Shoofha.Infrastructure.Services.AccountContextResolver))
                    as Shoofha.Infrastructure.Services.AccountContextResolver;
                var resolved = resolver == null ? null : await resolver.ResolveAsync(HttpContext);
                if (resolved is not { Ok: true })
                    return Error(401, "UNAUTHORIZED", "تسجيل الدخول مطلوب لمتابعة المتاجر");

                var accountId = _ctx.AccountId;
                var followed = _db.StoreFollows.Where(f => f.FollowerAccountId == accountId)
                    .Select(f => f.StoreId);
                query = query.Where(r => followed.Contains(r.StoreId));
            }

            var total = await query.CountAsync(ct);
            var rows = await query
                .OrderByDescending(r => r.CreatedAt)
                .Skip((page - 1) * perPage)
                .Take(perPage)
                .Select(r => new { Reel = r, StoreName = r.Store.Name, StoreCategory = r.Store.Category })
                .ToListAsync(ct);

            return Ok(new
            {
                reels = rows.Select(x => MapReel(x.Reel, x.StoreName, x.StoreCategory)),
                total,
                page,
                per_page = perPage
            });
        }

        /// <summary>Legacy compat: generic recent reels (NOT personalized — the
        /// personalized surface is GET /api/v1/feed). `interests` is ignored.</summary>
        [HttpGet("for-you")]
        public Task<IActionResult> ForYouLegacy(
            [FromQuery] int page = 1,
            [FromQuery(Name = "per_page")] int perPage = 20,
            CancellationToken ct = default)
            => ListReels(page, perPage, null, null, null, false, ct);

        public class CreateReelDto
        {
            public string Title { get; set; } = "";
            public string VideoUrl { get; set; } = "";
            public string? Subtitle { get; set; }
        }

        /// <summary>Publish a reel for the ACTIVE business account's store.</summary>
        [Authorize]
        [RequireAccountContext]
        [HttpPost]
        public async Task<IActionResult> CreateReel([FromBody] CreateReelDto dto, CancellationToken ct)
        {
            var guard = AccountGuards.RequireBusiness(_ctx, Permissions.ReelsCreate);
            if (guard != null) return Error(guard.Status, guard.Code, guard.Message);

            if (string.IsNullOrWhiteSpace(dto.VideoUrl) || dto.VideoUrl.Length > 1024)
                return Error(400, "REEL_VIDEO_REQUIRED", "رابط الفيديو مطلوب");
            if (dto.Title.Length > 300)
                return Error(400, "REEL_TITLE_TOO_LONG", "العنوان طويل جداً");

            var store = await _db.Stores.FirstOrDefaultAsync(s => s.AccountId == _ctx.AccountId, ct);
            if (store == null)
                return Error(404, "STORE_NOT_FOUND", "لا يوجد متجر مرتبط بهذا الحساب");

            var reel = new Reel
            {
                StoreId = store.Id,
                VideoUrl = dto.VideoUrl.Trim(),
                Caption = string.IsNullOrWhiteSpace(dto.Title) ? null : dto.Title.Trim()
            };
            _db.Reels.Add(reel);
            await _db.SaveChangesAsync(ct);

            return StatusCode(201, MapReel(reel, store.Name, store.Category));
        }

        /// <summary>Toggle like. Counter is user-based (legacy ReelLike schema).</summary>
        [Authorize]
        [RequireAccountContext]
        [HttpPost("{id}/like")]
        public async Task<IActionResult> ToggleLike(string id, CancellationToken ct)
        {
            var reel = await _db.Reels.FirstOrDefaultAsync(r => r.Id == id, ct);
            if (reel == null) return Error(404, "REEL_NOT_FOUND", "الريل غير موجود");

            var userId = _ctx.UserId;
            var existing = await _db.ReelLikes.FirstOrDefaultAsync(l => l.ReelId == id && l.UserId == userId, ct);
            bool liked;
            if (existing != null)
            {
                _db.ReelLikes.Remove(existing);
                reel.LikesCount = Math.Max(0, reel.LikesCount - 1);
                liked = false;
            }
            else
            {
                _db.ReelLikes.Add(new ReelLike { ReelId = id, UserId = userId });
                reel.LikesCount++;
                liked = true;
            }
            await _db.SaveChangesAsync(ct);
            return Ok(new { liked, likes_count = reel.LikesCount });
        }

        /// <summary>Toggle save for the ACTIVE account (AccountSavedContent).</summary>
        [Authorize]
        [RequireAccountContext]
        [HttpPost("{id}/save")]
        public async Task<IActionResult> ToggleSave(string id, CancellationToken ct)
        {
            var exists = await _db.Reels.AnyAsync(r => r.Id == id, ct);
            if (!exists) return Error(404, "REEL_NOT_FOUND", "الريل غير موجود");

            var accountId = _ctx.AccountId;
            var existing = await _db.AccountSavedContents.FirstOrDefaultAsync(
                s => s.AccountId == accountId && s.ContentType == FeedItemTypes.Reel && s.ContentId == id, ct);
            bool saved;
            if (existing != null)
            {
                _db.AccountSavedContents.Remove(existing);
                saved = false;
            }
            else
            {
                _db.AccountSavedContents.Add(new AccountSavedContent
                {
                    AccountId = accountId,
                    ContentType = FeedItemTypes.Reel,
                    ContentId = id
                });
                saved = true;
            }
            await _db.SaveChangesAsync(ct);
            return Ok(new { saved });
        }

        /// <summary>Anonymous-friendly view counter (watch analytics flow through
        /// POST /api/v1/events — this only maintains the public counter).</summary>
        [HttpPost("{id}/view")]
        public async Task<IActionResult> RecordView(
            string id,
            [FromQuery(Name = "watch_time")] int watchTime = 0,
            [FromQuery(Name = "is_completed")] bool isCompleted = false,
            CancellationToken ct = default)
        {
            var reel = await _db.Reels.FirstOrDefaultAsync(r => r.Id == id, ct);
            if (reel == null) return Error(404, "REEL_NOT_FOUND", "الريل غير موجود");

            reel.ViewsCount++;
            await _db.SaveChangesAsync(ct);

            _ = watchTime;
            _ = isCompleted; // watch-time analytics live in FeedInteractionEvents
            return Ok(new { views_count = reel.ViewsCount });
        }
    }
}
