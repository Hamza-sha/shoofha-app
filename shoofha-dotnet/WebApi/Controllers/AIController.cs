using System;
using System.Security.Claims;
using System.Text.Json;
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
    [Authorize]
    [ApiController]
    [Route("api/v1/ai")]
    public class AIController : ControllerBase
    {
        private readonly IAIService _aiService;
        private readonly IRedisCacheService _cache;
        private readonly ApplicationDbContext _db;
        private readonly IFashionDnaService _fashionDna;

        public AIController(IAIService aiService, IRedisCacheService cache, ApplicationDbContext db, IFashionDnaService fashionDna)
        {
            _aiService = aiService;
            _cache = cache;
            _db = db;
            _fashionDna = fashionDna;
        }

        [HttpPost("sizing")]
        public async Task<IActionResult> GetSizeRecommendation([FromBody] SizeRecommendationRequestDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            // Retrieve product details for brand sizing and inventory checks
            string? brand = "Standard";
            var availableSizes = new System.Collections.Generic.List<string> { "S", "M", "L", "XL" };
            string sizesHash = "default";

            if (!string.IsNullOrEmpty(req.ProductId))
            {
                var product = await _db.Products.FindAsync(req.ProductId);
                if (product != null)
                {
                    brand = product.Brand ?? "Standard";
                    if (!string.IsNullOrEmpty(product.Sizes))
                    {
                        availableSizes = product.Sizes.Split(',')
                            .Select(s => s.Trim())
                            .ToList();
                        sizesHash = product.Sizes.GetHashCode().ToString();
                    }
                }
            }

            // Caching policy: check Redis cache first (include sizesHash to auto-invalidate on product sizes change)
            var cacheKey = $"user:size:{userId}:{req.ProductId ?? "default"}:{sizesHash}";
            var cached = await _cache.GetAsync<SizeRecommendationResponseDto>(cacheKey);
            if (cached != null)
            {
                return Ok(cached);
            }

            // Calculate sizing
            var result = await _aiService.GetSizeRecommendationAsync(brand, availableSizes, req.Height, req.Weight, req.Age, req.Gender, req.BodyShape);

            // Save user profile metrics to database
            var styleDna = await _db.UserStyleDnas.FirstOrDefaultAsync(usd => usd.UserId == userId);
            if (styleDna == null)
            {
                styleDna = new UserStyleDna { UserId = userId };
                _db.UserStyleDnas.Add(styleDna);
            }

            styleDna.Height = req.Height;
            styleDna.Weight = req.Weight;
            styleDna.Age = req.Age;
            styleDna.Gender = req.Gender;
            styleDna.BodyShape = req.BodyShape;
            styleDna.UpdatedAt = DateTime.UtcNow;

            await _db.SaveChangesAsync();

            // Cache result in Redis for 30 days
            await _cache.SetAsync(cacheKey, result, TimeSpan.FromDays(30));

            return Ok(result);
        }

        [HttpPost("fashion-dna")]
        public async Task<IActionResult> UpdateFashionDna([FromBody] FashionDnaRequestDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var styleDna = await _db.UserStyleDnas.FirstOrDefaultAsync(usd => usd.UserId == userId);
            if (styleDna == null)
            {
                styleDna = new UserStyleDna { UserId = userId };
                _db.UserStyleDnas.Add(styleDna);
            }

            styleDna.StylePreferences = JsonSerializer.Serialize(req.StylePreferences);
            styleDna.FavoriteColors = JsonSerializer.Serialize(req.FavoriteColors);
            styleDna.FavoriteBrands = JsonSerializer.Serialize(req.FavoriteBrands);
            styleDna.UpdatedAt = DateTime.UtcNow;

            // Fetch DNA vector from AI service
            var aiProfile = await _aiService.GetFashionDnaProfileAsync(userId);
            styleDna.DnaVector = aiProfile.DnaVector;

            await _db.SaveChangesAsync();

            // Invalidate user DNA and feed cache keys
            await _fashionDna.InvalidateUserFeedCacheAsync(userId);
            var recKey = $"user:recommendations:{userId}";
            await _cache.RemoveAsync(recKey);

            return Ok(new FashionDnaResponseDto
            {
                StylePreferences = req.StylePreferences,
                FavoriteColors = req.FavoriteColors,
                FavoriteBrands = req.FavoriteBrands,
                DnaVector = styleDna.DnaVector
            });
        }

        [HttpGet("products/{productId}/dna-match")]
        public async Task<IActionResult> GetProductDnaMatch(string productId)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (string.IsNullOrEmpty(userId)) return Unauthorized();

            var result = await _fashionDna.CalculateProductMatchAsync(userId, productId);
            return Ok(result);
        }
    }
}
