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
    /// Stores (and their recent reels) within Feed:NearbyRadiusKm of the request
    /// location. Returns nothing when the client sent no location — never guesses.
    /// Bounding-box prefilter in SQL, exact haversine in memory.
    /// </summary>
    public class NearbyCandidateSource : FeedCandidateSourceBase
    {
        private readonly FeedOptions _options;

        public NearbyCandidateSource(ApplicationDbContext db, IOptions<FeedOptions> options) : base(db)
            => _options = options.Value;

        public override string Key => "nearby";

        public override async Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default)
        {
            if (context.Latitude is not double lat || context.Longitude is not double lng)
                return Array.Empty<FeedCandidate>();

            var radiusKm = _options.NearbyRadiusKm;
            var latDelta = radiusKm / 111.0;
            var lngDelta = radiusKm / (111.0 * Math.Max(0.1, Math.Cos(lat * Math.PI / 180)));

            var stores = await Db.Stores.AsNoTracking()
                .Where(s => s.IsActive && s.VerificationStatus == "approved"
                            && s.Latitude != null && s.Longitude != null
                            && s.Latitude >= lat - latDelta && s.Latitude <= lat + latDelta
                            && s.Longitude >= lng - lngDelta && s.Longitude <= lng + lngDelta
                            && (context.Category == null || s.Category == context.Category))
                .Select(s => new { s.Id, s.Latitude, s.Longitude, s.CreatedAt })
                .Take(200)
                .ToListAsync(ct);

            var inRange = stores
                .Select(s => new { s.Id, s.CreatedAt, Dist = HaversineKm(lat, lng, s.Latitude!.Value, s.Longitude!.Value) })
                .Where(s => s.Dist <= radiusKm)
                .OrderBy(s => s.Dist)
                .Take(take)
                .ToList();

            if (inRange.Count == 0) return Array.Empty<FeedCandidate>();

            var result = new List<FeedCandidate>();
            if (context.WantsType(FeedItemTypes.Store))
            {
                result.AddRange(inRange.Select(s => new FeedCandidate
                {
                    ItemId = s.Id,
                    ItemType = FeedItemTypes.Store,
                    SourceKey = Key,
                    ReasonCode = FeedReasonCodes.NearbyStore,
                    BaseScore = 0.4 + 0.6 * (1 - s.Dist / radiusKm),
                    SourceTimestamp = s.CreatedAt
                }));
            }

            if (context.WantsType(FeedItemTypes.Reel))
            {
                var nearIds = inRange.Select(s => s.Id).ToList();
                var reels = await Db.Reels.AsNoTracking()
                    .Where(r => nearIds.Contains(r.StoreId))
                    .OrderByDescending(r => r.CreatedAt)
                    .Take(take)
                    .Select(r => new { r.Id, r.CreatedAt })
                    .ToListAsync(ct);

                result.AddRange(reels.Select((r, i) => new FeedCandidate
                {
                    ItemId = r.Id,
                    ItemType = FeedItemTypes.Reel,
                    SourceKey = Key,
                    ReasonCode = FeedReasonCodes.TrendingNearby,
                    BaseScore = RankScore(i, reels.Count) * 0.85,
                    SourceTimestamp = r.CreatedAt
                }));
            }

            return result;
        }

        private static double HaversineKm(double lat1, double lng1, double lat2, double lng2)
        {
            const double r = 6371;
            var dLat = (lat2 - lat1) * Math.PI / 180;
            var dLng = (lng2 - lng1) * Math.PI / 180;
            var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2)
                    + Math.Cos(lat1 * Math.PI / 180) * Math.Cos(lat2 * Math.PI / 180)
                    * Math.Sin(dLng / 2) * Math.Sin(dLng / 2);
            return 2 * r * Math.Asin(Math.Sqrt(a));
        }
    }
}
