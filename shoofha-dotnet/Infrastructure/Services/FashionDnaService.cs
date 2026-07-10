using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Services
{
    public class FashionDnaService : IFashionDnaService
    {
        private readonly ApplicationDbContext _db;
        private readonly IRedisCacheService _cache;

        public FashionDnaService(ApplicationDbContext db, IRedisCacheService cache)
        {
            _db = db;
            _cache = cache;
        }

        public async Task<ProductDnaMatchDto> CalculateProductMatchAsync(string userId, string productId)
        {
            var cacheKey = $"product:dna:{productId}:{userId}";
            var cached = await _cache.GetAsync<ProductDnaMatchDto>(cacheKey);
            if (cached != null) return cached;

            var product = await _db.Products.FindAsync(productId);
            if (product == null)
            {
                return new ProductDnaMatchDto { DnaMatchScore = 0 };
            }

            var dna = await _db.UserStyleDnas.FirstOrDefaultAsync(u => u.UserId == userId);
            if (dna == null)
            {
                // New user fallback match
                return new ProductDnaMatchDto
                {
                    DnaMatchScore = 70,
                    MatchReasons = new List<string> { "ترشيح افتراضي مبدئي لتعريف ذوقك العام" }
                };
            }

            // Parse User preferences
            var favBrands = SafeDeserializeList(dna.FavoriteBrands);
            var favColors = SafeDeserializeList(dna.FavoriteColors);
            var favStyles = SafeDeserializeList(dna.StylePreferences);

            double score = 50.0; // Baseline style compatibility
            var reasons = new List<string>();
            var matchedBrands = new List<string>();
            var matchedColors = new List<string>();
            var matchedStyles = new List<string>();

            // 1. Brand Matching (Weight 30%)
            if (!string.IsNullOrEmpty(product.Brand) && favBrands.Any(b => b.Equals(product.Brand, StringComparison.OrdinalIgnoreCase)))
            {
                score += 15.0;
                matchedBrands.Add(product.Brand);
                reasons.Add($"من ماركة {product.Brand} التي تفضلها");
            }

            // 2. Category / Style Matching (Weight 40%)
            if (favStyles.Any(s => s.Equals(product.Category, StringComparison.OrdinalIgnoreCase)))
            {
                score += 20.0;
                matchedStyles.Add(product.Category);
                reasons.Add($"يتوافق مع أسلوبك الـ {product.Category} المفضل");
            }

            // 3. Color Matching (Weight 30%) - Parse color tags from description or mockup colors
            var itemColors = ExtractMockColors(product.Description ?? "", product.Name);
            var matchedColorOverlaps = favColors.Intersect(itemColors, StringComparer.OrdinalIgnoreCase).ToList();
            if (matchedColorOverlaps.Count > 0)
            {
                score += 15.0;
                matchedColors.AddRange(matchedColorOverlaps);
                reasons.Add("يناسب الألوان والتدرجات التي تفضلها");
            }

            // Ensure reasoning outputs default if empty
            if (reasons.Count == 0)
            {
                reasons.Add("متوافق مع التصنيفات الأساسية لاهتمامك");
            }

            var finalScore = Math.Min(100, (int)score);
            var result = new ProductDnaMatchDto
            {
                DnaMatchScore = finalScore,
                MatchedBrands = matchedBrands,
                MatchedColors = matchedColors,
                MatchedStyles = matchedStyles,
                MatchReasons = reasons
            };

            // Cache for 7 days
            await _cache.SetAsync(cacheKey, result, TimeSpan.FromDays(7));
            return result;
        }

        public async Task<StoreDnaMatchDto> CalculateStoreMatchAsync(string userId, string storeId)
        {
            var cacheKey = $"store:dna:{storeId}:{userId}";
            var cached = await _cache.GetAsync<StoreDnaMatchDto>(cacheKey);
            if (cached != null) return cached;

            var store = await _db.Stores.FindAsync(storeId);
            if (store == null) return new StoreDnaMatchDto { DnaMatchScore = 0 };

            var dna = await _db.UserStyleDnas.FirstOrDefaultAsync(u => u.UserId == userId);
            if (dna == null)
            {
                return new StoreDnaMatchDto { DnaMatchScore = 65, MatchReasons = new List<string> { "متوافق مع المتاجر الرائجة" } };
            }

            var favBrands = SafeDeserializeList(dna.FavoriteBrands);
            var favStyles = SafeDeserializeList(dna.StylePreferences);

            double score = 50.0;
            var reasons = new List<string>();

            // Category match
            if (favStyles.Any(s => s.Equals(store.Category, StringComparison.OrdinalIgnoreCase)))
            {
                score += 25.0;
                reasons.Add($"يتوافق مع اهتمامك العام بمنتجات الـ {store.Category}");
            }

            // Brand matching overlaps
            if (favBrands.Any(b => store.Description?.Contains(b, StringComparison.OrdinalIgnoreCase) ?? false))
            {
                score += 15.0;
                reasons.Add("يعرض ماركات تشتري منها باستمرار");
            }

            if (reasons.Count == 0)
            {
                reasons.Add("متجر مميز من المتاجر المفضلة بالمنطقة");
            }

            var finalScore = Math.Min(100, (int)score);
            var result = new StoreDnaMatchDto
            {
                DnaMatchScore = finalScore,
                MatchReasons = reasons
            };

            await _cache.SetAsync(cacheKey, result, TimeSpan.FromDays(7));
            return result;
        }

        public async Task<List<ProductResponseDto>> RankProductsByDnaAsync(string userId, List<ProductResponseDto> products)
        {
            if (products == null || products.Count == 0) return new List<ProductResponseDto>();

            var scoredList = new List<(ProductResponseDto product, int score)>();
            foreach (var p in products)
            {
                var match = await CalculateProductMatchAsync(userId, p.Id);
                scoredList.Add((p, match.DnaMatchScore));
            }

            return scoredList
                .OrderByDescending(x => x.score)
                .Select(x => x.product)
                .ToList();
        }

        public async Task<List<StoreResponseDto>> RankStoresByDnaAsync(string userId, List<StoreResponseDto> stores)
        {
            if (stores == null || stores.Count == 0) return new List<StoreResponseDto>();

            var scoredList = new List<(StoreResponseDto store, int score)>();
            foreach (var s in stores)
            {
                var match = await CalculateStoreMatchAsync(userId, s.Id);
                scoredList.Add((s, match.DnaMatchScore));
            }

            return scoredList
                .OrderByDescending(x => x.score)
                .Select(x => x.store)
                .ToList();
        }

        public async Task InvalidateUserFeedCacheAsync(string userId)
        {
            await _cache.RemoveAsync($"user:dna:{userId}");
            await _cache.RemoveAsync($"user:feed:{userId}");
        }

        private List<string> SafeDeserializeList(string? json)
        {
            if (string.IsNullOrEmpty(json)) return new List<string>();
            try
            {
                return JsonSerializer.Deserialize<List<string>>(json) ?? new List<string>();
            }
            catch
            {
                return new List<string>();
            }
        }

        private List<string> ExtractMockColors(string desc, string name)
        {
            // Simple mockup extractor to find color matches in description or name
            var found = new List<string>();
            var colors = new[] { "أسود", "أبيض", "كحلي", "أحمر", "#FFFFFF", "#000000", "#1B2757" };
            foreach (var col in colors)
            {
                if (desc.Contains(col, StringComparison.OrdinalIgnoreCase) || name.Contains(col, StringComparison.OrdinalIgnoreCase))
                {
                    found.Add(col);
                }
            }
            return found;
        }
    }
}
