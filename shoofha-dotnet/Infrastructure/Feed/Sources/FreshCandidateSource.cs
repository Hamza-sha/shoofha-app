using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Feed.Sources
{
    /// <summary>Newest platform-wide content within Feed:FreshWindowDays.</summary>
    public class FreshCandidateSource : FeedCandidateSourceBase
    {
        private readonly FeedOptions _options;

        public FreshCandidateSource(ApplicationDbContext db, IOptions<FeedOptions> options) : base(db)
            => _options = options.Value;

        public override string Key => "fresh";

        public override async Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default)
        {
            var since = context.Now.AddDays(-_options.FreshWindowDays);
            var result = new List<FeedCandidate>();

            if (context.WantsType(FeedItemTypes.Reel))
            {
                var reels = await Db.Reels.AsNoTracking()
                    .Where(r => r.CreatedAt >= since
                                && r.Store.IsActive && r.Store.VerificationStatus == "approved"
                                && (context.Category == null || r.Store.Category == context.Category))
                    .OrderByDescending(r => r.CreatedAt)
                    .Take(take)
                    .Select(r => new { r.Id, r.CreatedAt })
                    .ToListAsync(ct);

                result.AddRange(reels.Select((r, i) => new FeedCandidate
                {
                    ItemId = r.Id,
                    ItemType = FeedItemTypes.Reel,
                    SourceKey = Key,
                    ReasonCode = FeedReasonCodes.Fresh,
                    BaseScore = RankScore(i, reels.Count) * 0.8,
                    SourceTimestamp = r.CreatedAt
                }));
            }

            if (context.WantsType(FeedItemTypes.Product))
            {
                var productTake = Math.Max(4, take / 4);
                var products = await Db.Products.AsNoTracking()
                    .Where(p => p.CreatedAt >= since && p.IsActive && p.Stock > 0
                                && p.Store.IsActive && p.Store.VerificationStatus == "approved"
                                && (context.Category == null || p.Category == context.Category))
                    .OrderByDescending(p => p.CreatedAt)
                    .Take(productTake)
                    .Select(p => new { p.Id, p.CreatedAt })
                    .ToListAsync(ct);

                result.AddRange(products.Select((p, i) => new FeedCandidate
                {
                    ItemId = p.Id,
                    ItemType = FeedItemTypes.Product,
                    SourceKey = Key,
                    ReasonCode = FeedReasonCodes.Fresh,
                    BaseScore = RankScore(i, products.Count) * 0.7,
                    SourceTimestamp = p.CreatedAt
                }));
            }

            return result;
        }
    }
}
