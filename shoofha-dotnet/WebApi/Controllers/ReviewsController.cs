using System;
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

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/reviews")]
    public class ReviewsController : ControllerBase
    {
        private readonly ApplicationDbContext _db;
        private readonly IRedisCacheService _cache;

        public ReviewsController(ApplicationDbContext db, IRedisCacheService cache)
        {
            _db = db;
            _cache = cache;
        }

        [HttpGet]
        public async Task<IActionResult> ListReviews(
            [FromQuery] string? storeId = null,
            [FromQuery] string? productId = null,
            [FromQuery] int page = 1,
            [FromQuery] int perPage = 20)
        {
            var query = _db.Reviews.AsNoTracking().Include(r => r.User).AsQueryable();

            if (!string.IsNullOrEmpty(storeId))
            {
                query = query.Where(r => r.StoreId == storeId);
            }

            if (!string.IsNullOrEmpty(productId))
            {
                query = query.Where(r => r.ProductId == productId);
            }

            var total = await query.CountAsync();

            var reviews = await query
                .OrderByDescending(r => r.CreatedAt)
                .Skip((page - 1) * perPage)
                .Take(perPage)
                .ToListAsync();

            var reviewDtos = reviews.Select(r => new ReviewResponseDto
            {
                Id = r.Id,
                UserId = r.UserId,
                UserName = r.User.Name,
                UserAvatar = r.User.AvatarUrl,
                Rating = r.Rating,
                Comment = r.Comment,
                VideoUrl = r.VideoUrl,
                CreatedAt = r.CreatedAt
            }).ToList();

            return Ok(new ReviewListResponseDto
            {
                Reviews = reviewDtos,
                Total = total,
                Page = page,
                PerPage = perPage
            });
        }

        [Authorize]
        [HttpPost]
        public async Task<IActionResult> CreateReview([FromBody] ReviewCreateDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            // 1. Verify the order exists and belongs to this user
            var order = await _db.Orders
                .Include(o => o.Items)
                .FirstOrDefaultAsync(o => o.Id == req.OrderId);

            if (order == null)
            {
                return NotFound(new { detail = "الطلب المحدد غير موجود" });
            }

            if (order.UserId != userId)
            {
                return Forbid();
            }

            // 2. Verify order status is "delivered"
            if (order.Status.ToLower() != "delivered")
            {
                return BadRequest(new { detail = "لا يمكن تقييم الطلب قبل التوصيل الفعلي" });
            }

            // 3. Verify order is at least 1 hour old (from creation time)
            if (DateTime.UtcNow - order.CreatedAt < TimeSpan.FromHours(1))
            {
                return BadRequest(new { detail = "لا يمكن تقييم الطلب قبل مرور ساعة على الأقل من استلامه" });
            }

            // 4. Rate limiting: max 5 reviews per user per day (using Redis)
            var rateKey = $"reviews_today:{userId}";
            var reviewsToday = await _cache.GetAsync<int?>(rateKey) ?? 0;
            if (reviewsToday >= 5)
            {
                return BadRequest(new { detail = "عذراً، لقد تجاوزت الحد الأقصى للتقييمات اليومية المسموح بها (5 تقييمات)" });
            }

            // 5. One review per order (unique order review check)
            var existingReview = await _db.Reviews.AnyAsync(r => r.UserId == userId && r.StoreId == req.StoreId && r.ProductId == req.ProductId);
            if (existingReview)
            {
                return BadRequest(new { detail = "لقد قمت بتقييم هذا المنتج بالفعل" });
            }

            // 6. Comment length validation
            if (!string.IsNullOrEmpty(req.Comment) && req.Comment.Length < 10)
            {
                return BadRequest(new { detail = "يجب ألا يقل نص التقييم عن 10 أحرف" });
            }

            var review = new Review
            {
                UserId = userId,
                StoreId = req.StoreId,
                ProductId = req.ProductId,
                Rating = req.Rating,
                Comment = req.Comment,
                VideoUrl = req.VideoUrl
            };

            // 7. Check rating anomaly/suspicious patterns (e.g., all 5.0 or 1.0 ratings)
            var reviewsCount = await _db.Reviews.CountAsync(r => r.UserId == userId);
            if (reviewsCount >= 5)
            {
                var ratings = await _db.Reviews.Where(r => r.UserId == userId).Select(r => r.Rating).ToListAsync();
                ratings.Add(req.Rating);
                
                var allFive = ratings.All(r => r == 5.0);
                var allOne = ratings.All(r => r == 1.0);
                if (allFive || allOne)
                {
                    // Log anomaly or flag suspicious review
                    Console.WriteLine($"[FLAGGED] Suspicious review pattern detected for user {userId}");
                }
            }

            _db.Reviews.Add(review);

            // Update Store Rating
            var store = await _db.Stores.FindAsync(req.StoreId);
            if (store != null)
            {
                var currentTotalRating = store.Rating * store.RatingCount;
                store.RatingCount += 1;
                store.Rating = Math.Round((currentTotalRating + req.Rating) / store.RatingCount, 1);
            }

            await _db.SaveChangesAsync();

            // Increment Redis rate limit count (Reset daily/24h)
            await _cache.SetAsync(rateKey, reviewsToday + 1, TimeSpan.FromDays(1));

            return StatusCode(201, new ReviewResponseDto
            {
                Id = review.Id,
                UserId = userId,
                UserName = User.FindFirst(ClaimTypes.Name)?.Value ?? "مستخدم",
                Rating = review.Rating,
                Comment = review.Comment,
                VideoUrl = review.VideoUrl,
                CreatedAt = review.CreatedAt
            });
        }
    }
}
