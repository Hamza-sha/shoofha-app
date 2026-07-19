using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Feed.Sources
{
    /// <summary>
    /// Content in the categories the ACTIVE account has shown affinity for:
    /// saved products, order history and followed stores — all account-scoped.
    /// </summary>
    public class CategoryAffinityCandidateSource : FeedCandidateSourceBase
    {
        public CategoryAffinityCandidateSource(ApplicationDbContext db) : base(db) { }

        public override string Key => "category_affinity";

        public override async Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default)
        {
            var accountId = context.AccountId;

            var savedCategories = await Db.AccountSavedProducts.AsNoTracking()
                .Where(s => s.AccountId == accountId)
                .Select(s => s.Product.Category)
                .ToListAsync(ct);

            var orderCategories = await Db.OrderItems.AsNoTracking()
                .Where(oi => oi.Order.BuyerAccountId == accountId)
                .Select(oi => oi.Product.Category)
                .Take(200)
                .ToListAsync(ct);

            var followedCategories = await Db.StoreFollows.AsNoTracking()
                .Where(f => f.FollowerAccountId == accountId)
                .Select(f => f.Store.Category)
                .ToListAsync(ct);

            // Saved > ordered > followed, most-signal categories first.
            var topCategories = savedCategories.Select(c => (c, w: 3.0))
                .Concat(orderCategories.Select(c => (c, w: 2.0)))
                .Concat(followedCategories.Select(c => (c, w: 1.0)))
                .Where(x => !string.IsNullOrEmpty(x.c))
                .GroupBy(x => x.c)
                .Select(g => new { Category = g.Key, Weight = g.Sum(x => x.w) })
                .OrderByDescending(x => x.Weight)
                .Take(5)
                .ToList();

            if (topCategories.Count == 0) return Array.Empty<FeedCandidate>();
            var categories = topCategories.Select(c => c.Category).ToList();
            var maxWeight = topCategories.Max(c => c.Weight);

            var result = new List<FeedCandidate>();

            if (context.WantsType(FeedItemTypes.Reel))
            {
                var reels = await Db.Reels.AsNoTracking()
                    .Where(r => categories.Contains(r.Store.Category)
                                && r.Store.IsActive && r.Store.VerificationStatus == "approved")
                    .OrderByDescending(r => r.LikesCount * 3 + r.ViewsCount)
                    .ThenByDescending(r => r.CreatedAt)
                    .Take(take)
                    .Select(r => new { r.Id, r.CreatedAt, r.Store.Category })
                    .ToListAsync(ct);

                result.AddRange(reels.Select((r, i) =>
                {
                    var affinity = topCategories.First(c => c.Category == r.Category).Weight / maxWeight;
                    return new FeedCandidate
                    {
                        ItemId = r.Id,
                        ItemType = FeedItemTypes.Reel,
                        SourceKey = Key,
                        ReasonCode = FeedReasonCodes.PopularInCategory,
                        BaseScore = RankScore(i, reels.Count) * (0.6 + 0.4 * affinity),
                        SourceTimestamp = r.CreatedAt
                    };
                }));
            }

            if (context.WantsType(FeedItemTypes.Product))
            {
                var products = await Db.Products.AsNoTracking()
                    .Where(p => categories.Contains(p.Category) && p.IsActive && p.Stock > 0
                                && p.Store.IsActive && p.Store.VerificationStatus == "approved")
                    .OrderByDescending(p => p.CreatedAt)
                    .Take(Math.Max(6, take / 3))
                    .Select(p => new { p.Id, p.CreatedAt, p.Category })
                    .ToListAsync(ct);

                result.AddRange(products.Select((p, i) =>
                {
                    var affinity = topCategories.First(c => c.Category == p.Category).Weight / maxWeight;
                    return new FeedCandidate
                    {
                        ItemId = p.Id,
                        ItemType = FeedItemTypes.Product,
                        SourceKey = Key,
                        ReasonCode = FeedReasonCodes.BasedOnSavedCategory,
                        BaseScore = RankScore(i, products.Count) * (0.6 + 0.4 * affinity),
                        SourceTimestamp = p.CreatedAt
                    };
                }));
            }

            return result;
        }
    }
}
