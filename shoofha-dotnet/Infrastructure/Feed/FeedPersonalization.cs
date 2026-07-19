using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Feed
{
    /// <summary>
    /// The ACTIVE account's affinity signals, loaded once per feed assembly.
    /// Everything here is keyed by AccountId — two accounts of the same User
    /// produce completely independent personalization.
    /// </summary>
    public sealed class FeedPersonalization
    {
        public static readonly FeedPersonalization Empty = new();

        public HashSet<string> FollowedStoreIds { get; init; } = new();
        /// <summary>Stores with commercial interaction (orders / saved / cart).</summary>
        public HashSet<string> InteractedStoreIds { get; init; } = new();
        /// <summary>Category → affinity in [0,1].</summary>
        public Dictionary<string, double> CategoryAffinity { get; init; } = new();
        /// <summary>Categories with live purchase intent (cart + saved).</summary>
        public HashSet<string> IntentCategories { get; init; } = new();
        /// <summary>Stores the account marked not_interested (soft penalty).</summary>
        public HashSet<string> NotInterestedStoreIds { get; init; } = new();
        /// <summary>Exact items marked not_interested (soft penalty).</summary>
        public HashSet<string> NotInterestedKeys { get; init; } = new();
    }

    public class FeedPersonalizationLoader
    {
        private readonly ApplicationDbContext _db;

        public FeedPersonalizationLoader(ApplicationDbContext db) => _db = db;

        public async Task<FeedPersonalization> LoadAsync(string accountId, CancellationToken ct = default)
        {
            var followed = await _db.StoreFollows.AsNoTracking()
                .Where(f => f.FollowerAccountId == accountId)
                .Select(f => new { f.StoreId, f.Store.Category })
                .ToListAsync(ct);

            var saved = await _db.AccountSavedProducts.AsNoTracking()
                .Where(s => s.AccountId == accountId)
                .Select(s => new { s.Product.StoreId, s.Product.Category })
                .ToListAsync(ct);

            var cart = await _db.CartItems.AsNoTracking()
                .Where(c => c.AccountId == accountId)
                .Select(c => new { c.Product.StoreId, c.Product.Category })
                .ToListAsync(ct);

            var orders = await _db.OrderItems.AsNoTracking()
                .Where(oi => oi.Order.BuyerAccountId == accountId)
                .OrderByDescending(oi => oi.Order.CreatedAt)
                .Take(200)
                .Select(oi => new { oi.Product.StoreId, oi.Product.Category })
                .ToListAsync(ct);

            var notInterested = await _db.AccountContentFeedbacks.AsNoTracking()
                .Where(f => f.AccountId == accountId && f.FeedbackType == "not_interested")
                .Select(f => new { f.ItemType, f.ItemId })
                .ToListAsync(ct);

            // Weighted category affinity: saved 3, cart 3, ordered 2, followed 1 → normalized.
            var weights = new Dictionary<string, double>();
            void Bump(string? category, double w)
            {
                if (string.IsNullOrEmpty(category)) return;
                weights[category] = weights.GetValueOrDefault(category) + w;
            }
            foreach (var s in saved) Bump(s.Category, 3);
            foreach (var c in cart) Bump(c.Category, 3);
            foreach (var o in orders) Bump(o.Category, 2);
            foreach (var f in followed) Bump(f.Category, 1);
            var max = weights.Count > 0 ? weights.Values.Max() : 1;

            return new FeedPersonalization
            {
                FollowedStoreIds = followed.Select(f => f.StoreId).ToHashSet(),
                InteractedStoreIds = saved.Select(s => s.StoreId)
                    .Concat(cart.Select(c => c.StoreId))
                    .Concat(orders.Select(o => o.StoreId))
                    .ToHashSet(),
                CategoryAffinity = weights.ToDictionary(kv => kv.Key, kv => kv.Value / max),
                IntentCategories = saved.Select(s => s.Category)
                    .Concat(cart.Select(c => c.Category))
                    .Where(c => !string.IsNullOrEmpty(c))
                    .ToHashSet(),
                NotInterestedStoreIds = notInterested
                    .Where(n => n.ItemType == Application.Interfaces.FeedItemTypes.Store)
                    .Select(n => n.ItemId)
                    .ToHashSet(),
                NotInterestedKeys = notInterested
                    .Select(n => $"{n.ItemType}:{n.ItemId}")
                    .ToHashSet()
            };
        }
    }
}
