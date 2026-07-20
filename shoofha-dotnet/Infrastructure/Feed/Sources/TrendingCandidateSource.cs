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
    /// Trending reels. Primary signal: Redis time-window velocity
    /// (TRENDING_VELOCITY_V1 — unique-actor-capped weighted engagement over
    /// 1h, falling back to 24h). When Redis is unavailable or cold it degrades
    /// to the SD1 static DB counters (likes×3+views in the fresh window), so
    /// the feed never depends on Redis being up.
    /// </summary>
    public class TrendingCandidateSource : FeedCandidateSourceBase
    {
        private readonly FeedOptions _options;
        private readonly ITrendingVelocityService _velocity;

        public TrendingCandidateSource(
            ApplicationDbContext db, IOptions<FeedOptions> options, ITrendingVelocityService velocity)
            : base(db)
        {
            _options = options.Value;
            _velocity = velocity;
        }

        public override string Key => "trending";

        public override async Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default)
        {
            if (!context.WantsType(FeedItemTypes.Reel)) return Array.Empty<FeedCandidate>();

            var fromVelocity = await FromVelocityAsync(context, take, ct);
            if (fromVelocity.Count > 0) return fromVelocity;

            return await FromDbCountersAsync(context, take, ct);
        }

        private async Task<IReadOnlyList<FeedCandidate>> FromVelocityAsync(
            FeedQueryContext context, int take, CancellationToken ct)
        {
            var top = await _velocity.TopAsync(FeedItemTypes.Reel, "1h", take * 2, ct);
            if (top.Count == 0)
                top = await _velocity.TopAsync(FeedItemTypes.Reel, "24h", take * 2, ct);
            if (top.Count == 0) return Array.Empty<FeedCandidate>();

            var ids = top.Select(t => t.ItemId).ToList();
            var rows = await Db.Reels.AsNoTracking()
                .Where(r => ids.Contains(r.Id)
                            && r.Store.IsActive && r.Store.VerificationStatus == "approved"
                            && (context.Category == null || r.Store.Category == context.Category))
                .Select(r => new { r.Id, r.CreatedAt })
                .ToListAsync(ct);
            if (rows.Count == 0) return Array.Empty<FeedCandidate>();

            var byId = rows.ToDictionary(r => r.Id);
            var maxScore = Math.Max(top.Max(t => t.Score), 0.0001);

            return top
                .Where(t => byId.ContainsKey(t.ItemId))
                .Take(take)
                .Select(t => new FeedCandidate
                {
                    ItemId = t.ItemId,
                    ItemType = FeedItemTypes.Reel,
                    SourceKey = Key,
                    ReasonCode = FeedReasonCodes.Trending,
                    BaseScore = 0.4 + 0.6 * t.Score / maxScore,
                    SourceTimestamp = byId[t.ItemId].CreatedAt
                })
                .ToList();
        }

        private async Task<IReadOnlyList<FeedCandidate>> FromDbCountersAsync(
            FeedQueryContext context, int take, CancellationToken ct)
        {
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
