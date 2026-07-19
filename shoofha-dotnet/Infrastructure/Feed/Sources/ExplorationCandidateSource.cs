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
    /// Controlled discovery of stores the ACTIVE account has no relationship
    /// with, so new/small stores get feed opportunity. Selection is a
    /// deterministic session-seeded sample (StableUnit), NOT engagement-ranked —
    /// that's the whole point: items earn exposure without a track record.
    /// </summary>
    public class ExplorationCandidateSource : FeedCandidateSourceBase
    {
        public ExplorationCandidateSource(ApplicationDbContext db) : base(db) { }

        public override string Key => "exploration";

        public override async Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default)
        {
            var accountId = context.AccountId;
            var followedStoreIds = Db.StoreFollows.AsNoTracking()
                .Where(f => f.FollowerAccountId == accountId)
                .Select(f => f.StoreId);

            var stores = await Db.Stores.AsNoTracking()
                .Where(s => s.IsActive && s.VerificationStatus == "approved"
                            && !followedStoreIds.Contains(s.Id)
                            && (context.Category == null || s.Category == context.Category))
                .OrderByDescending(s => s.CreatedAt)
                .Take(200)
                .Select(s => new { s.Id, s.CreatedAt })
                .ToListAsync(ct);

            if (stores.Count == 0) return Array.Empty<FeedCandidate>();

            // Seeded shuffle: same session ⇒ same sample (stable pagination),
            // new session ⇒ different stores get their chance.
            var sampled = stores
                .OrderBy(s => StableUnit(context.SessionSeed, s.Id))
                .Take(Math.Max(4, take / 4))
                .ToList();

            var result = new List<FeedCandidate>();
            if (context.WantsType(FeedItemTypes.Store))
            {
                result.AddRange(sampled.Select((s, i) => new FeedCandidate
                {
                    ItemId = s.Id,
                    ItemType = FeedItemTypes.Store,
                    SourceKey = Key,
                    ReasonCode = FeedReasonCodes.ExploreNewStore,
                    BaseScore = RankScore(i, sampled.Count) * 0.6,
                    SourceTimestamp = s.CreatedAt
                }));
            }

            if (context.WantsType(FeedItemTypes.Reel))
            {
                var sampledIds = sampled.Select(s => s.Id).ToList();
                var reels = await Db.Reels.AsNoTracking()
                    .Where(r => sampledIds.Contains(r.StoreId))
                    .OrderByDescending(r => r.CreatedAt)
                    .Take(take)
                    .Select(r => new { r.Id, r.CreatedAt })
                    .ToListAsync(ct);

                // One reel per explored store keeps the exploration slice varied.
                result.AddRange(reels
                    .OrderBy(r => StableUnit(context.SessionSeed + 1, r.Id))
                    .Take(Math.Max(4, take / 4))
                    .Select((r, i) => new FeedCandidate
                    {
                        ItemId = r.Id,
                        ItemType = FeedItemTypes.Reel,
                        SourceKey = Key,
                        ReasonCode = FeedReasonCodes.ExploreNewStore,
                        BaseScore = RankScore(i, Math.Max(4, take / 4)) * 0.6,
                        SourceTimestamp = r.CreatedAt
                    }));
            }

            return result;
        }
    }
}
