using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Services
{
    public class RecommendationService : IRecommendationService
    {
        private readonly ApplicationDbContext _db;

        public RecommendationService(ApplicationDbContext db)
        {
            _db = db;
        }

        public async Task<List<ProductResponseDto>> GetRecommendedProductsAsync(string userId, int count = 10)
        {
            // 1. Get user's preferred categories based on product views
            var topCategories = await _db.AnalyticsEvents
                .AsNoTracking()
                .Where(ae => ae.UserId == userId && ae.EventType == "product_viewed" && ae.ProductId != null)
                .Join(_db.Products, ae => ae.ProductId, p => p.Id, (ae, p) => p.Category)
                .GroupBy(cat => cat)
                .OrderByDescending(g => g.Count())
                .Select(g => g.Key)
                .Take(3)
                .ToListAsync();

            // 2. Exclude already purchased product IDs
            var purchasedProductIds = await _db.Orders
                .AsNoTracking()
                .Where(o => o.UserId == userId)
                .SelectMany(o => o.Items)
                .Select(oi => oi.ProductId)
                .ToListAsync();

            var query = _db.Products
                .AsNoTracking()
                .Include(p => p.Store)
                .Where(p => p.IsActive && p.Store.IsActive && !purchasedProductIds.Contains(p.Id));

            if (topCategories.Count > 0)
            {
                query = query.Where(p => topCategories.Contains(p.Category));
            }

            var recommendedProducts = await query
                .OrderByDescending(p => p.ViewsCount)
                .Take(count)
                .ToListAsync();

            // Fallback if no categories or small results
            if (recommendedProducts.Count < count)
            {
                var remaining = count - recommendedProducts.Count;
                var excludeIds = recommendedProducts.Select(p => p.Id).Concat(purchasedProductIds).ToList();
                
                var popular = await _db.Products
                    .AsNoTracking()
                    .Include(p => p.Store)
                    .Where(p => p.IsActive && p.Store.IsActive && !excludeIds.Contains(p.Id))
                    .OrderByDescending(p => p.ViewsCount)
                    .Take(remaining)
                    .ToListAsync();
                
                recommendedProducts.AddRange(popular);
            }

            return recommendedProducts.Select(p => new ProductResponseDto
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
        }

        public async Task<List<StoreResponseDto>> GetSuggestedStoresAsync(string userId, int count = 5)
        {
            // 1. Get categories the user interacts with
            var topCategories = await _db.AnalyticsEvents
                .AsNoTracking()
                .Where(ae => ae.UserId == userId && ae.EventType == "product_viewed" && ae.ProductId != null)
                .Join(_db.Products, ae => ae.ProductId, p => p.Id, (ae, p) => p.Category)
                .GroupBy(cat => cat)
                .OrderByDescending(g => g.Count())
                .Select(g => g.Key)
                .Take(2)
                .ToListAsync();

            // 2. Exclude stores already followed
            var followedStoreIds = await _db.StoreFollows
                .AsNoTracking()
                .Where(sf => sf.UserId == userId)
                .Select(sf => sf.StoreId)
                .ToListAsync();

            var query = _db.Stores
                .AsNoTracking()
                .Where(s => s.IsActive && !followedStoreIds.Contains(s.Id));

            if (topCategories.Count > 0)
            {
                query = query.Where(s => topCategories.Contains(s.Category));
            }

            var stores = await query
                .OrderByDescending(s => s.IsFeatured)
                .ThenByDescending(s => s.Rating)
                .Take(count)
                .ToListAsync();

            // Fallback
            if (stores.Count < count)
            {
                var remaining = count - stores.Count;
                var excludeIds = stores.Select(s => s.Id).Concat(followedStoreIds).ToList();

                var generalStores = await _db.Stores
                    .AsNoTracking()
                    .Where(s => s.IsActive && !excludeIds.Contains(s.Id))
                    .OrderByDescending(s => s.IsFeatured)
                    .ThenByDescending(s => s.Rating)
                    .Take(remaining)
                    .ToListAsync();

                stores.AddRange(generalStores);
            }

            return stores.Select(s => new StoreResponseDto
            {
                Id = s.Id,
                Name = s.Name,
                Slug = s.Slug,
                Description = s.Description,
                Category = s.Category,
                Phone = s.Phone,
                LogoUrl = s.LogoUrl,
                CoverUrl = s.CoverUrl,
                Rating = s.Rating,
                RatingCount = s.RatingCount,
                Latitude = s.Latitude,
                Longitude = s.Longitude,
                IsFeatured = s.IsFeatured,
                VerificationStatus = s.VerificationStatus,
                IsVerified = s.VerificationStatus == "approved",
                DistanceKm = 0.0,
                CreatedAt = s.CreatedAt
            }).ToList();
        }
    }
}
