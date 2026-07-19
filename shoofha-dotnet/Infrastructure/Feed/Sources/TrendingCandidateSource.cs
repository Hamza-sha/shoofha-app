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
    /// <summary>
    /// Engagement-velocity approximation over a recent window: likes are weighted
    /// above views, normalized against the best item in the batch. SD1 reads
    /// counters from the DB; a Redis rolling counter can replace this query
    /// behind the same Key without touching the pipeline.
    /// </summary>
    public class TrendingCandidateSource : FeedCandidateSourceBase
    {
        private readonly FeedOptions _options;

        public TrendingCandidateSource(ApplicationDbContext db, IOptions<FeedOptions> options) : base(db)
            => _options = options.Value;

        public override string Key => "trending";

        public override async Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default)
        {
            if (!context.WantsType(FeedItemTypes.Reel)) return Array.Empty<FeedCandidate>();

            var since = context.Now.AddDays(-_options.FreshWindowDays);
            var reels = await Db.Reels.AsNoTracking()
                .Where(r => r.CreatedAt >= since
                            && r.Store.IsActive && r.Store.VerificationStatus == "approved"
                            && (context.Category == null || r.Store.Category == context.Category))
                .OrderByDescending(r => r.LikesCount * 3 + r.ViewsCount)
                .ThenByDescending(r => r.CreatedAt)
                .Take(take)
                .Select(r => new { r.Id, r.CreatedAt, Engagement = r.LikesCount * 3 + r.ViewsCount })
                .ToListAsync(ct);

            if (reels.Count == 0) return Array.Empty<FeedCandidate>();

            var maxEngagement = Math.Max(1, reels.Max(r => r.Engagement));
            return reels.Select(r => new FeedCandidate
            {
                ItemId = r.Id,
                ItemType = FeedItemTypes.Reel,
                SourceKey = Key,
                ReasonCode = FeedReasonCodes.Trending,
                BaseScore = 0.4 + 0.6 * r.Engagement / maxEngagement,
                SourceTimestamp = r.CreatedAt
            }).ToList();
        }
    }
}
