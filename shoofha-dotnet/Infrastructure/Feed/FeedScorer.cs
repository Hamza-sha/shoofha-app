using System;
using Microsoft.Extensions.Options;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Feed
{
    /// <summary>
    /// Ranking V1 — a TRANSPARENT, configurable, rule-based scorer. This is not
    /// AI and not machine learning; every term is a documented heuristic whose
    /// weight comes from Feed:Weights configuration (see RANKING_V1.md).
    /// Pure function of its inputs → deterministic and unit-testable.
    /// </summary>
    public class FeedScorer
    {
        private readonly FeedOptions _options;

        public FeedScorer(IOptions<FeedOptions> options) => _options = options.Value;

        public double Score(
            FeedCandidate candidate,
            HydratedFeedItem item,
            FeedPersonalization personalization,
            FeedQueryContext context)
        {
            var w = _options.Weights;
            var sourceWeight = _options.SourceOptions(candidate.SourceKey).Weight;

            // Freshness: exponential decay with configurable half-life.
            var ageHours = Math.Max(0, (context.Now - item.CreatedAt).TotalHours);
            var freshness = Math.Pow(2, -ageHours / Math.Max(1, _options.FreshnessHalfLifeHours));

            // Engagement: log-compressed so megahit items don't drown the feed.
            var engagementRaw = item.LikesCount * 3 + item.ViewsCount;
            var engagement = Math.Min(1.0, Math.Log10(1 + engagementRaw) / 4.0);

            // Store affinity: followed beats interacted beats unknown.
            double storeAffinity = 0;
            if (item.StoreId != null)
            {
                if (personalization.FollowedStoreIds.Contains(item.StoreId)) storeAffinity = 1.0;
                else if (personalization.InteractedStoreIds.Contains(item.StoreId)) storeAffinity = 0.6;
            }

            var categoryAffinity = item.Category != null
                ? personalization.CategoryAffinity.GetValueOrDefault(item.Category)
                : 0;

            // Location: store cards only (reels/products rank by other signals).
            double location = 0;
            if (context.Latitude is double lat && context.Longitude is double lng
                && item.Latitude is double ilat && item.Longitude is double ilng)
            {
                var dKm = HaversineKm(lat, lng, ilat, ilng);
                location = Math.Max(0, 1 - dKm / Math.Max(1, _options.NearbyRadiusKm));
            }

            // Purchase intent: products in categories the account is shopping.
            var intent = item.ItemType == FeedItemTypes.Product
                         && item.Category != null
                         && personalization.IntentCategories.Contains(item.Category) ? 1.0 : 0;

            // Negative feedback: not_interested is a strong penalty, not a gate
            // (hidden/reported never reach the scorer — the eligibility gate ate them).
            double negative = 0;
            if (personalization.NotInterestedKeys.Contains(item.Key)) negative = 1.0;
            else if (item.StoreId != null && personalization.NotInterestedStoreIds.Contains(item.StoreId)) negative = 0.7;

            // Session-stable jitter: breaks ties deterministically per session.
            var jitter = StableUnit(context.SessionSeed, item.Key);

            return w.Base * candidate.BaseScore * sourceWeight
                   + w.Freshness * freshness
                   + w.Engagement * engagement
                   + w.StoreAffinity * storeAffinity
                   + w.CategoryAffinity * categoryAffinity
                   + w.Location * location
                   + w.CommerceIntent * intent
                   - w.NegativeFeedbackPenalty * negative
                   + w.ExplorationJitter * jitter;
        }

        internal static double StableUnit(long seed, string id)
        {
            unchecked
            {
                ulong h = 1469598103934665603UL ^ (ulong)seed;
                foreach (var c in id)
                {
                    h ^= c;
                    h *= 1099511628211UL;
                }
                return (h % 100_000UL) / 100_000.0;
            }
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
