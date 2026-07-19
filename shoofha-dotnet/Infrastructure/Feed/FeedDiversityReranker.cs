using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.Extensions.Options;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Feed
{
    /// <summary>One scored, eligible item flowing through rerank/page assembly.</summary>
    public sealed record ScoredFeedItem(FeedCandidate Candidate, HydratedFeedItem Item, double Score);

    /// <summary>
    /// Deterministic greedy diversity pass over the score-ordered list.
    /// Rules (all limits from Feed:Diversity configuration, documented in
    /// RANKING_V1.md):
    ///  1. ≤ MaxPerStoreInWindow items of the same store per rolling window.
    ///  2. ≤ MaxPerCreatorInWindow items of the same creator account per window.
    ///  3. ≤ MaxPerCategoryInWindow items of the same category per window.
    ///  4. ≤ MaxConsecutiveSameType consecutive items of one content type.
    ///  5. Never two same-store items back-to-back (near-duplicate guard).
    ///  6. ≥ 1 exploration-source item per ⌈1/ExplorationPercent⌉ positions when
    ///     exploration candidates exist (controlled opportunity for new stores).
    /// If no remaining item satisfies the constraints, the best-scored item is
    /// emitted anyway — diversity reorders, it never drops eligible content.
    /// No ads/promotion surface exists yet; a domination cap is documented for
    /// when one does.
    /// </summary>
    public class FeedDiversityReranker
    {
        private readonly FeedDiversityOptions _options;

        public FeedDiversityReranker(IOptions<FeedOptions> options) => _options = options.Value.Diversity;

        public List<ScoredFeedItem> Rerank(IReadOnlyList<ScoredFeedItem> rankedByScore)
        {
            if (rankedByScore.Count <= 1) return rankedByScore.ToList();

            var remaining = new LinkedList<ScoredFeedItem>(rankedByScore);
            var result = new List<ScoredFeedItem>(rankedByScore.Count);

            var explorationEvery = _options.ExplorationPercent > 0
                ? Math.Max(2, (int)Math.Ceiling(1 / _options.ExplorationPercent))
                : int.MaxValue;
            var sinceExploration = 0;

            while (remaining.Count > 0)
            {
                var window = result.Skip(Math.Max(0, result.Count - _options.WindowSize)).ToList();
                var previous = result.Count > 0 ? result[^1] : null;

                // Exploration guarantee first: if the quota window elapsed without
                // an exploration item, pull the best remaining one (if any).
                LinkedListNode<ScoredFeedItem>? pick = null;
                if (sinceExploration >= explorationEvery - 1)
                {
                    pick = FirstNode(remaining, s => s.Candidate.SourceKey == "exploration"
                                                     && Satisfies(s, window, previous));
                }

                pick ??= FirstNode(remaining, s => Satisfies(s, window, previous));

                // Constraint relaxation, staged: first try to at least keep the
                // adjacency guarantee, then emit the top item rather than
                // dropping content (only possible when a single store's items
                // are all that remain).
                pick ??= FirstNode(remaining, s => previous == null || s.Item.StoreId == null
                                                   || previous.Item.StoreId != s.Item.StoreId);
                pick ??= remaining.First!;

                remaining.Remove(pick);
                result.Add(pick.Value);
                sinceExploration = pick.Value.Candidate.SourceKey == "exploration" ? 0 : sinceExploration + 1;
            }

            return result;
        }

        private bool Satisfies(ScoredFeedItem s, List<ScoredFeedItem> window, ScoredFeedItem? previous)
        {
            var storeId = s.Item.StoreId;
            var creatorId = s.Item.CreatorAccountId;
            var category = s.Item.Category;

            if (previous != null && storeId != null && previous.Item.StoreId == storeId)
                return false; // rule 5: no same-store back-to-back

            if (storeId != null
                && window.Count(x => x.Item.StoreId == storeId) >= _options.MaxPerStoreInWindow)
                return false;

            if (creatorId != null
                && window.Count(x => x.Item.CreatorAccountId == creatorId) >= _options.MaxPerCreatorInWindow)
                return false;

            if (category != null
                && window.Count(x => x.Item.Category == category) >= _options.MaxPerCategoryInWindow)
                return false;

            // Rule 4: cap the run of consecutive identical content types.
            var run = 0;
            for (var i = window.Count - 1; i >= 0; i--)
            {
                if (window[i].Item.ItemType == s.Item.ItemType) run++;
                else break;
            }
            if (run >= _options.MaxConsecutiveSameType) return false;

            return true;
        }

        private static LinkedListNode<ScoredFeedItem>? FirstNode(
            LinkedList<ScoredFeedItem> list, Func<ScoredFeedItem, bool> predicate)
        {
            for (var node = list.First; node != null; node = node.Next)
                if (predicate(node.Value)) return node;
            return null;
        }
    }
}
