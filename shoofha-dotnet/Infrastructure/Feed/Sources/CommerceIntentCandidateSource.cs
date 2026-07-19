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
    /// Purchase-intent products: in-stock items in the same categories as the
    /// ACTIVE account's cart and saved products, excluding what it already has.
    /// </summary>
    public class CommerceIntentCandidateSource : FeedCandidateSourceBase
    {
        public CommerceIntentCandidateSource(ApplicationDbContext db) : base(db) { }

        public override string Key => "commerce_intent";

        public override async Task<IReadOnlyList<FeedCandidate>> GetCandidatesAsync(
            FeedQueryContext context, int take, CancellationToken ct = default)
        {
            if (!context.WantsType(FeedItemTypes.Product)) return Array.Empty<FeedCandidate>();

            var accountId = context.AccountId;

            var cartProducts = await Db.CartItems.AsNoTracking()
                .Where(c => c.AccountId == accountId)
                .Select(c => new { c.ProductId, c.Product.Category })
                .ToListAsync(ct);
            var savedProducts = await Db.AccountSavedProducts.AsNoTracking()
                .Where(s => s.AccountId == accountId)
                .Select(s => new { s.ProductId, s.Product.Category })
                .ToListAsync(ct);

            var intentCategories = cartProducts.Select(p => p.Category)
                .Concat(savedProducts.Select(p => p.Category))
                .Where(c => !string.IsNullOrEmpty(c))
                .Distinct()
                .Take(5)
                .ToList();
            if (intentCategories.Count == 0) return Array.Empty<FeedCandidate>();

            var ownedIds = cartProducts.Select(p => p.ProductId)
                .Concat(savedProducts.Select(p => p.ProductId))
                .ToHashSet();

            var products = await Db.Products.AsNoTracking()
                .Where(p => intentCategories.Contains(p.Category) && p.IsActive && p.Stock > 0
                            && p.Store.IsActive && p.Store.VerificationStatus == "approved")
                .OrderByDescending(p => p.ViewsCount)
                .ThenByDescending(p => p.CreatedAt)
                .Take(take)
                .Select(p => new { p.Id, p.CreatedAt })
                .ToListAsync(ct);

            var fresh = products.Where(p => !ownedIds.Contains(p.Id)).ToList();
            return fresh.Select((p, i) => new FeedCandidate
            {
                ItemId = p.Id,
                ItemType = FeedItemTypes.Product,
                SourceKey = Key,
                ReasonCode = FeedReasonCodes.BasedOnCart,
                BaseScore = RankScore(i, fresh.Count),
                SourceTimestamp = p.CreatedAt
            }).ToList();
        }
    }
}
