using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Feed
{
    /// <summary>
    /// Internal hydrated view of a candidate — only the fields the pipeline needs.
    /// Never serialized to the client (DTO mapping happens in the assembly service).
    /// </summary>
    public sealed class HydratedFeedItem
    {
        public required string ItemId { get; init; }
        public required string ItemType { get; init; }
        public string Key => $"{ItemType}:{ItemId}";

        public string? StoreId { get; init; }
        public string? StoreName { get; init; }
        public string? StoreCategory { get; init; }
        public string? StoreLogoUrl { get; init; }
        /// <summary>Owning Business Account of the store (creator identity).</summary>
        public string? CreatorAccountId { get; init; }
        /// <summary>Product category, or store category for reels/stores.</summary>
        public string? Category { get; init; }
        public DateTime CreatedAt { get; init; }
        public int LikesCount { get; init; }
        public int ViewsCount { get; init; }

        /// <summary>Entity-level integrity verdict (active, approved, in stock…).</summary>
        public bool EntityEligible { get; init; }

        // Reel payload
        public string? VideoUrl { get; init; }
        public string? Caption { get; init; }

        // Product payload
        public string? ProductName { get; init; }
        public double Price { get; init; }
        public double? DiscountPrice { get; init; }
        public string? ImageUrl { get; init; }
        public int Stock { get; init; }

        // Store payload
        public string? Slug { get; init; }
        public string? CoverUrl { get; init; }
        public double Rating { get; init; }
        public int RatingCount { get; init; }
        public double? Latitude { get; init; }
        public double? Longitude { get; init; }
    }

    /// <summary>
    /// MANDATORY integrity gate. Ranking score can never override these checks:
    /// missing/deleted entities, inactive or unapproved stores, inactive or
    /// out-of-stock products, and content the ACTIVE account hid or reported
    /// (including everything belonging to a hidden/reported store) are removed
    /// before ranking. Authorization gates run before this (account context).
    /// </summary>
    public class FeedEligibilityFilter
    {
        private readonly ApplicationDbContext _db;

        public FeedEligibilityFilter(ApplicationDbContext db) => _db = db;

        /// <summary>Bulk-hydrates candidates by type. Unknown ids simply don't appear.</summary>
        public async Task<Dictionary<string, HydratedFeedItem>> HydrateAsync(
            IReadOnlyCollection<(string ItemType, string ItemId)> keys, CancellationToken ct = default)
        {
            var map = new Dictionary<string, HydratedFeedItem>();

            var reelIds = keys.Where(k => k.ItemType == FeedItemTypes.Reel).Select(k => k.ItemId).Distinct().ToList();
            if (reelIds.Count > 0)
            {
                var reels = await _db.Reels.AsNoTracking()
                    .Where(r => reelIds.Contains(r.Id))
                    .Select(r => new
                    {
                        r.Id, r.StoreId, r.VideoUrl, r.Caption, r.LikesCount, r.ViewsCount, r.CreatedAt,
                        StoreName = r.Store.Name, StoreCategory = r.Store.Category,
                        StoreLogo = r.Store.LogoUrl, StoreAccountId = r.Store.AccountId,
                        StoreActive = r.Store.IsActive, StoreVerification = r.Store.VerificationStatus
                    })
                    .ToListAsync(ct);

                foreach (var r in reels)
                {
                    var item = new HydratedFeedItem
                    {
                        ItemId = r.Id,
                        ItemType = FeedItemTypes.Reel,
                        StoreId = r.StoreId,
                        StoreName = r.StoreName,
                        StoreCategory = r.StoreCategory,
                        StoreLogoUrl = r.StoreLogo,
                        CreatorAccountId = r.StoreAccountId,
                        Category = r.StoreCategory,
                        CreatedAt = r.CreatedAt,
                        LikesCount = r.LikesCount,
                        ViewsCount = r.ViewsCount,
                        VideoUrl = r.VideoUrl,
                        Caption = r.Caption,
                        EntityEligible = r.StoreActive && r.StoreVerification == "approved"
                                         && !string.IsNullOrEmpty(r.VideoUrl)
                    };
                    map[item.Key] = item;
                }
            }

            var productIds = keys.Where(k => k.ItemType == FeedItemTypes.Product).Select(k => k.ItemId).Distinct().ToList();
            if (productIds.Count > 0)
            {
                var products = await _db.Products.AsNoTracking()
                    .Where(p => productIds.Contains(p.Id))
                    .Select(p => new
                    {
                        p.Id, p.StoreId, p.Name, p.Price, p.DiscountPrice, p.Category, p.ImageUrl,
                        p.Stock, p.IsActive, p.ViewsCount, p.CreatedAt,
                        StoreName = p.Store.Name, StoreCategory = p.Store.Category,
                        StoreLogo = p.Store.LogoUrl, StoreAccountId = p.Store.AccountId,
                        StoreActive = p.Store.IsActive, StoreVerification = p.Store.VerificationStatus
                    })
                    .ToListAsync(ct);

                foreach (var p in products)
                {
                    var item = new HydratedFeedItem
                    {
                        ItemId = p.Id,
                        ItemType = FeedItemTypes.Product,
                        StoreId = p.StoreId,
                        StoreName = p.StoreName,
                        StoreCategory = p.StoreCategory,
                        StoreLogoUrl = p.StoreLogo,
                        CreatorAccountId = p.StoreAccountId,
                        Category = p.Category,
                        CreatedAt = p.CreatedAt,
                        ViewsCount = p.ViewsCount,
                        ProductName = p.Name,
                        Price = p.Price,
                        DiscountPrice = p.DiscountPrice,
                        ImageUrl = p.ImageUrl,
                        Stock = p.Stock,
                        // Purchase is the product CTA — out of stock means ineligible.
                        EntityEligible = p.IsActive && p.Stock > 0
                                         && p.StoreActive && p.StoreVerification == "approved"
                    };
                    map[item.Key] = item;
                }
            }

            var storeIds = keys.Where(k => k.ItemType == FeedItemTypes.Store).Select(k => k.ItemId).Distinct().ToList();
            if (storeIds.Count > 0)
            {
                var stores = await _db.Stores.AsNoTracking()
                    .Where(s => storeIds.Contains(s.Id))
                    .Select(s => new
                    {
                        s.Id, s.Name, s.Slug, s.Category, s.LogoUrl, s.CoverUrl, s.Rating, s.RatingCount,
                        s.Latitude, s.Longitude, s.IsActive, s.VerificationStatus, s.CreatedAt, s.AccountId
                    })
                    .ToListAsync(ct);

                foreach (var s in stores)
                {
                    var item = new HydratedFeedItem
                    {
                        ItemId = s.Id,
                        ItemType = FeedItemTypes.Store,
                        StoreId = s.Id,
                        StoreName = s.Name,
                        StoreCategory = s.Category,
                        StoreLogoUrl = s.LogoUrl,
                        CreatorAccountId = s.AccountId,
                        Category = s.Category,
                        CreatedAt = s.CreatedAt,
                        Slug = s.Slug,
                        CoverUrl = s.CoverUrl,
                        Rating = s.Rating,
                        RatingCount = s.RatingCount,
                        Latitude = s.Latitude,
                        Longitude = s.Longitude,
                        EntityEligible = s.IsActive && s.VerificationStatus == "approved"
                    };
                    map[item.Key] = item;
                }
            }

            return map;
        }

        /// <summary>
        /// Keys the ACTIVE account hard-suppressed: "type:id" for each hidden or
        /// reported item, plus "store:{id}" entries that also suppress that
        /// store's reels/products (checked via HydratedFeedItem.StoreId).
        /// not_interested is deliberately NOT here — it's a scoring penalty.
        /// </summary>
        public async Task<HashSet<string>> GetSuppressedKeysAsync(string accountId, CancellationToken ct = default)
        {
            var rows = await _db.AccountContentFeedbacks.AsNoTracking()
                .Where(f => f.AccountId == accountId
                            && (f.FeedbackType == "hidden" || f.FeedbackType == "reported"))
                .Select(f => new { f.ItemType, f.ItemId })
                .ToListAsync(ct);
            return rows.Select(r => $"{r.ItemType}:{r.ItemId}").ToHashSet();
        }

        /// <summary>The gate. Never overridden by ranking score.</summary>
        public static bool IsEligible(HydratedFeedItem item, HashSet<string> suppressedKeys)
        {
            if (!item.EntityEligible) return false;
            if (suppressedKeys.Contains(item.Key)) return false;
            // Hiding/reporting a store suppresses all of its content.
            if (item.StoreId != null
                && item.ItemType != FeedItemTypes.Store
                && suppressedKeys.Contains($"{FeedItemTypes.Store}:{item.StoreId}")) return false;
            return true;
        }
    }
}
