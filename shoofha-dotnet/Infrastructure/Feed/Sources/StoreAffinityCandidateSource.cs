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
    /// Recent content from stores the ACTIVE account already interacted with
    /// commercially (orders, saved products, cart) but may not follow.
    /// </summary>
    public class StoreAffinityCandidateSource : FeedCandidateSourceBase
    {
        public StoreAffinityCandidateSource(ApplicationDbContext db) : base(db) { }

        public override string Key => "store_affinity";

        public override async Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default)
        {
            var accountId = context.AccountId;

            var orderStoreIds = Db.Orders.AsNoTracking()
                .Where(o => o.BuyerAccountId == accountId)
                .OrderByDescending(o => o.CreatedAt)
                .Select(o => o.StoreId)
                .Take(50);
            var savedStoreIds = Db.AccountSavedProducts.AsNoTracking()
                .Where(s => s.AccountId == accountId)
                .Select(s => s.Product.StoreId);
            var cartStoreIds = Db.CartItems.AsNoTracking()
                .Where(c => c.AccountId == accountId)
                .Select(c => c.Product.StoreId);

            var storeIds = await orderStoreIds
                .Concat(savedStoreIds)
                .Concat(cartStoreIds)
                .Distinct()
                .Take(50)
                .ToListAsync(ct);

            if (storeIds.Count == 0) return Array.Empty<FeedCandidate>();

            var result = new List<FeedCandidate>();

            if (context.WantsType(FeedItemTypes.Reel))
            {
                var reels = await Db.Reels.AsNoTracking()
                    .Where(r => storeIds.Contains(r.StoreId)
                                && r.Store.IsActive && r.Store.VerificationStatus == "approved")
                    .OrderByDescending(r => r.CreatedAt)
                    .Take(take)
                    .Select(r => new { r.Id, r.CreatedAt })
                    .ToListAsync(ct);

                result.AddRange(reels.Select((r, i) => new FeedCandidate
                {
                    ItemId = r.Id,
                    ItemType = FeedItemTypes.Reel,
                    SourceKey = Key,
                    ReasonCode = FeedReasonCodes.RecentlyActiveStore,
                    BaseScore = RankScore(i, reels.Count) * 0.9,
                    SourceTimestamp = r.CreatedAt
                }));
            }

            if (context.WantsType(FeedItemTypes.Product))
            {
                var products = await Db.Products.AsNoTracking()
                    .Where(p => storeIds.Contains(p.StoreId) && p.IsActive && p.Stock > 0
                                && p.Store.IsActive && p.Store.VerificationStatus == "approved")
                    .OrderByDescending(p => p.CreatedAt)
                    .Take(Math.Max(6, take / 3))
                    .Select(p => new { p.Id, p.CreatedAt })
                    .ToListAsync(ct);

                result.AddRange(products.Select((p, i) => new FeedCandidate
                {
                    ItemId = p.Id,
                    ItemType = FeedItemTypes.Product,
                    SourceKey = Key,
                    ReasonCode = FeedReasonCodes.RecentlyActiveStore,
                    BaseScore = RankScore(i, products.Count) * 0.8,
                    SourceTimestamp = p.CreatedAt
                }));
            }

            return result;
        }
    }
}
