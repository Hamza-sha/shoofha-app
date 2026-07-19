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
    /// Recent reels + products from stores the ACTIVE account follows
    /// (StoreFollow.FollowerAccountId — never UserId).
    /// </summary>
    public class FollowingCandidateSource : FeedCandidateSourceBase
    {
        public FollowingCandidateSource(ApplicationDbContext db) : base(db) { }

        public override string Key => "following";

        public override async Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default)
        {
            var followedStoreIds = Db.StoreFollows.AsNoTracking()
                .Where(f => f.FollowerAccountId == context.AccountId)
                .Select(f => f.StoreId);

            var result = new List<FeedCandidate>();
            var newWindow = context.Now.AddHours(-48);

            if (context.WantsType(FeedItemTypes.Reel))
            {
                var reels = await Db.Reels.AsNoTracking()
                    .Where(r => followedStoreIds.Contains(r.StoreId)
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
                    ReasonCode = r.CreatedAt >= newWindow
                        ? FeedReasonCodes.NewFromFollowedStore
                        : FeedReasonCodes.Following,
                    BaseScore = RankScore(i, reels.Count),
                    SourceTimestamp = r.CreatedAt
                }));
            }

            if (context.WantsType(FeedItemTypes.Product))
            {
                var productTake = Math.Max(4, take / 4);
                var products = await Db.Products.AsNoTracking()
                    .Where(p => followedStoreIds.Contains(p.StoreId)
                                && p.IsActive && p.Stock > 0
                                && p.Store.IsActive && p.Store.VerificationStatus == "approved")
                    .OrderByDescending(p => p.CreatedAt)
                    .Take(productTake)
                    .Select(p => new { p.Id, p.CreatedAt })
                    .ToListAsync(ct);

                result.AddRange(products.Select((p, i) => new FeedCandidate
                {
                    ItemId = p.Id,
                    ItemType = FeedItemTypes.Product,
                    SourceKey = Key,
                    ReasonCode = p.CreatedAt >= newWindow
                        ? FeedReasonCodes.NewFromFollowedStore
                        : FeedReasonCodes.Following,
                    BaseScore = RankScore(i, products.Count) * 0.9,
                    SourceTimestamp = p.CreatedAt
                }));
            }

            return result;
        }
    }
}
