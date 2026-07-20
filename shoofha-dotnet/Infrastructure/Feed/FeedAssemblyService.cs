using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Feed
{
    /// <summary>Validated inputs for one feed page (identity comes from IAccountContext).</summary>
    public sealed record FeedPageRequest
    {
        public required string AccountId { get; init; }
        public required string UserId { get; init; }
        public string Surface { get; init; } = "home";
        public string? Cursor { get; init; }
        public int Limit { get; init; }
        public double? Latitude { get; init; }
        public double? Longitude { get; init; }
        public string? Category { get; init; }
        public IReadOnlySet<string>? ContentTypes { get; init; }
    }

    /// <summary>Compact ranked-list entry stored in the short-lived assembly cache.</summary>
    public sealed record CachedFeedEntry(string Type, string Id, string Source, string Reason, double Score);

    /// <summary>
    /// Either a page or a cursor error. ErrorCode is one of
    /// FEED_CURSOR_EXPIRED (client refreshes the session) or
    /// FEED_CURSOR_INVALID (tampered/foreign cursor — rejected).
    /// </summary>
    public sealed record FeedPageResult(FeedResponseDto? Page, string? ErrorCode)
    {
        public const string CursorExpired = "FEED_CURSOR_EXPIRED";
        public const string CursorInvalid = "FEED_CURSOR_INVALID";
        public static FeedPageResult Ok(FeedResponseDto page) => new(page, null);
        public static FeedPageResult Error(string code) => new(null, code);
    }

    /// <summary>
    /// The multi-stage discovery pipeline:
    /// sources → merge/dedup → eligibility gate → rule scorer → diversity rerank
    /// → page slice → DTO mapping. The ranked id-list is cached per
    /// (account, surface, seed) for AssemblyCacheTtlSeconds so cursor pages
    /// slice one stable ordering; page items are re-hydrated and re-gated on
    /// every request, so a just-hidden or just-sold-out item can never be served
    /// from cache. Cache keys embed AccountId — no cross-account reuse.
    /// </summary>
    public class FeedAssemblyService
    {
        public const string RankingExperimentKey = "feed_ranking_v1";

        private readonly ApplicationDbContext _db;
        private readonly IEnumerable<IFeedCandidateSource> _sources;
        private readonly FeedEligibilityFilter _filter;
        private readonly FeedPersonalizationLoader _personalization;
        private readonly FeedScorer _scorer;
        private readonly FeedDiversityReranker _reranker;
        private readonly IExperimentService _experiments;
        private readonly IRedisCacheService _cache;
        private readonly FeedCursorProtector _cursorProtector;
        private readonly FeedOptions _options;
        private readonly ILogger<FeedAssemblyService> _logger;

        public FeedAssemblyService(
            ApplicationDbContext db,
            IEnumerable<IFeedCandidateSource> sources,
            FeedEligibilityFilter filter,
            FeedPersonalizationLoader personalization,
            FeedScorer scorer,
            FeedDiversityReranker reranker,
            IExperimentService experiments,
            IRedisCacheService cache,
            FeedCursorProtector cursorProtector,
            IOptions<FeedOptions> options,
            ILogger<FeedAssemblyService> logger)
        {
            _db = db;
            _sources = sources;
            _filter = filter;
            _personalization = personalization;
            _scorer = scorer;
            _reranker = reranker;
            _experiments = experiments;
            _cache = cache;
            _cursorProtector = cursorProtector;
            _options = options.Value;
            _logger = logger;
        }

        public async Task<FeedPageResult> GetPageAsync(FeedPageRequest request, CancellationToken ct = default)
        {
            var stopwatch = Stopwatch.StartNew();
            var now = DateTime.UtcNow;

            // Experiment first — the cursor is bound to the variant, so a
            // reassignment ends the session instead of mixing two assemblies.
            var experiment = await _experiments.GetVariantAsync(request.AccountId, RankingExperimentKey, ct);

            long seed;
            int offset;
            long sessionStartUnix;
            switch (_cursorProtector.Validate(request.Cursor, request.AccountId, request.Surface,
                        experiment.ExperimentId, now, out var cursorPayload))
            {
                case FeedCursorStatus.Valid:
                    seed = cursorPayload.Seed;
                    offset = cursorPayload.Offset;
                    sessionStartUnix = cursorPayload.GeneratedAtUnix;
                    break;
                case FeedCursorStatus.None:
                    seed = unchecked(now.Ticks ^ Random.Shared.NextInt64());
                    offset = 0;
                    sessionStartUnix = new DateTimeOffset(now).ToUnixTimeSeconds();
                    break;
                case FeedCursorStatus.Expired:
                    return FeedPageResult.Error(FeedPageResult.CursorExpired);
                default:
                    return FeedPageResult.Error(FeedPageResult.CursorInvalid);
            }

            var limit = Math.Clamp(request.Limit <= 0 ? _options.DefaultPageSize : request.Limit,
                1, _options.MaxPageSize);

            var context = new FeedQueryContext
            {
                AccountId = request.AccountId,
                UserId = request.UserId,
                Surface = request.Surface,
                SessionSeed = seed,
                Now = now,
                Latitude = request.Latitude,
                Longitude = request.Longitude,
                Category = request.Category,
                ContentTypes = request.ContentTypes
            };

            // ---- Ranked list: assembly cache or full pipeline -------------------
            var cacheKey = $"feed:asm:{request.AccountId}:{request.Surface}:{seed}";
            List<CachedFeedEntry>? ranked = null;
            var servedFromCache = false;
            int candidateCount = 0, eligibleCount = 0;

            if (_options.AssemblyCacheEnabled)
            {
                try
                {
                    ranked = await _cache.GetAsync<List<CachedFeedEntry>>(cacheKey);
                }
                catch (Exception ex)
                {
                    _logger.LogWarning(ex, "Feed assembly cache read failed; assembling fresh.");
                }
            }

            if (ranked != null)
            {
                servedFromCache = true;
                candidateCount = eligibleCount = ranked.Count;
            }
            else
            {
                (ranked, candidateCount, eligibleCount) = await AssembleAsync(context, ct);
                if (_options.AssemblyCacheEnabled)
                {
                    try
                    {
                        // Never shorter than a live cursor session: pages within
                        // the session must slice one pinned ordering.
                        var ttl = Math.Max(_options.AssemblyCacheTtlSeconds, _options.CursorTtlSeconds);
                        await _cache.SetAsync(cacheKey, ranked, TimeSpan.FromSeconds(ttl));
                    }
                    catch (Exception ex)
                    {
                        _logger.LogWarning(ex, "Feed assembly cache write failed (feed still served).");
                    }
                }
            }

            // ---- Page slice + fresh re-gate -------------------------------------
            var slice = ranked.Skip(offset).Take(limit).ToList();
            var hydration = await _filter.HydrateAsync(
                slice.Select(e => (e.Type, e.Id)).ToList(), ct);
            var suppressed = await _filter.GetSuppressedKeysAsync(request.AccountId, ct);

            var pageEntries = slice
                .Where(e => hydration.TryGetValue($"{e.Type}:{e.Id}", out var h)
                            && FeedEligibilityFilter.IsEligible(h, suppressed))
                .ToList();

            var feedRequestId = Guid.NewGuid().ToString();
            var items = await BuildDtosAsync(pageEntries, hydration, request, feedRequestId, offset, ct);

            var nextOffset = offset + limit;
            var hasMore = ranked.Count > nextOffset;

            stopwatch.Stop();
            await WriteRequestLogAsync(new FeedRequestLog
            {
                Id = feedRequestId,
                AccountId = request.AccountId,
                UserId = request.UserId,
                Surface = request.Surface,
                SessionSeed = seed,
                Offset = offset,
                Limit = limit,
                CandidateCount = candidateCount,
                EligibleCount = eligibleCount,
                ReturnedCount = items.Count,
                ServedFromCache = servedFromCache,
                DurationMs = stopwatch.ElapsedMilliseconds,
                ExperimentId = experiment.ExperimentId
            }, ct);

            return FeedPageResult.Ok(new FeedResponseDto
            {
                Items = items,
                NextCursor = hasMore
                    ? _cursorProtector.Encode(new FeedCursorPayload(
                        seed, nextOffset, request.AccountId, request.Surface,
                        experiment.ExperimentId, sessionStartUnix))
                    : null,
                HasMore = hasMore,
                FeedRequestId = feedRequestId,
                ExperimentId = experiment.ExperimentId,
                GeneratedAt = now,
                CacheHintSeconds = _options.CacheHintSeconds
            });
        }

        // ---- Stage 1-6: sources → merge → gate → score → rerank ----------------
        private async Task<(List<CachedFeedEntry> Ranked, int CandidateCount, int EligibleCount)> AssembleAsync(
            FeedQueryContext context, CancellationToken ct)
        {
            var surfaceAllowlist = _options.SourcesForSurface(context.Surface);
            var all = new List<FeedCandidate>();
            var perSourceCounts = new Dictionary<string, int>();
            foreach (var source in _sources)
            {
                if (!_options.SourceOptions(source.Key).Enabled) continue;
                if (surfaceAllowlist != null && !surfaceAllowlist.Contains(source.Key)) continue;
                try
                {
                    var produced = await source.GetCandidatesAsync(context, _options.CandidateTakePerSource, ct);
                    perSourceCounts[source.Key] = produced.Count;
                    all.AddRange(produced);
                }
                catch (Exception ex)
                {
                    // One broken source degrades the feed, it must not kill it.
                    _logger.LogWarning(ex, "Feed candidate source {Source} failed.", source.Key);
                }
            }
            _logger.LogInformation("feed_sources surface={Surface} account={AccountId} counts={Counts}",
                context.Surface, context.AccountId,
                string.Join(",", perSourceCounts.Select(kv => $"{kv.Key}:{kv.Value}")));

            // Merge/dedup: one entry per entity, keeping the strongest source claim.
            // Score ties resolve by source specificity (a followed-store claim is a
            // more truthful reason than "popular in category" for the same item).
            var merged = all
                .GroupBy(c => $"{c.ItemType}:{c.ItemId}")
                .Select(g => g
                    .OrderByDescending(c => c.BaseScore * _options.SourceOptions(c.SourceKey).Weight)
                    .ThenBy(c => SourcePriority(c.SourceKey))
                    .ThenBy(c => c.SourceKey, StringComparer.Ordinal)
                    .First())
                .ToList();

            var hydration = await _filter.HydrateAsync(
                merged.Select(c => (c.ItemType, c.ItemId)).ToList(), ct);
            var suppressed = await _filter.GetSuppressedKeysAsync(context.AccountId, ct);

            var eligible = new List<(FeedCandidate Candidate, HydratedFeedItem Item)>();
            foreach (var candidate in merged)
            {
                if (hydration.TryGetValue($"{candidate.ItemType}:{candidate.ItemId}", out var item)
                    && FeedEligibilityFilter.IsEligible(item, suppressed))
                {
                    eligible.Add((candidate, item));
                }
            }

            var personalization = await _personalization.LoadAsync(context.AccountId, ct);

            var scored = eligible
                .Select(e => new ScoredFeedItem(e.Candidate, e.Item,
                    _scorer.Score(e.Candidate, e.Item, personalization, context)))
                .OrderByDescending(s => s.Score)
                .ThenBy(s => s.Item.Key, StringComparer.Ordinal) // deterministic ties
                .ToList();

            var reranked = _reranker.Rerank(scored);
            if (reranked.Count > _options.MaxRankedItems)
                reranked = reranked.Take(_options.MaxRankedItems).ToList();

            var entries = reranked
                .Select(s => new CachedFeedEntry(
                    s.Item.ItemType, s.Item.ItemId, s.Candidate.SourceKey, s.Candidate.ReasonCode, s.Score))
                .ToList();

            return (entries, all.Count, eligible.Count);
        }

        // ---- Stage 7: safe DTO mapping with per-account interaction state ------
        private async Task<List<FeedItemDto>> BuildDtosAsync(
            List<CachedFeedEntry> entries,
            Dictionary<string, HydratedFeedItem> hydration,
            FeedPageRequest request,
            string feedRequestId,
            int offset,
            CancellationToken ct)
        {
            var reelIds = entries.Where(e => e.Type == FeedItemTypes.Reel).Select(e => e.Id).ToList();
            var productIds = entries.Where(e => e.Type == FeedItemTypes.Product).Select(e => e.Id).ToList();
            var storeIds = entries
                .Select(e => hydration[$"{e.Type}:{e.Id}"].StoreId)
                .Where(id => id != null)
                .Select(id => id!)
                .Distinct()
                .ToList();

            var savedProducts = productIds.Count == 0 ? new HashSet<string>() :
                (await _db.AccountSavedProducts.AsNoTracking()
                    .Where(s => s.AccountId == request.AccountId && productIds.Contains(s.ProductId))
                    .Select(s => s.ProductId).ToListAsync(ct)).ToHashSet();

            var savedReels = reelIds.Count == 0 ? new HashSet<string>() :
                (await _db.AccountSavedContents.AsNoTracking()
                    .Where(s => s.AccountId == request.AccountId
                                && s.ContentType == FeedItemTypes.Reel && reelIds.Contains(s.ContentId))
                    .Select(s => s.ContentId).ToListAsync(ct)).ToHashSet();

            var followedStores = storeIds.Count == 0 ? new HashSet<string>() :
                (await _db.StoreFollows.AsNoTracking()
                    .Where(f => f.FollowerAccountId == request.AccountId && storeIds.Contains(f.StoreId))
                    .Select(f => f.StoreId).ToListAsync(ct)).ToHashSet();

            var items = new List<FeedItemDto>(entries.Count);
            foreach (var (entry, index) in entries.Select((e, i) => (e, i)))
            {
                var h = hydration[$"{entry.Type}:{entry.Id}"];
                var position = offset + index;
                var dto = new FeedItemDto
                {
                    Id = h.ItemId,
                    ItemType = h.ItemType,
                    Position = position,
                    CandidateSource = entry.Source,
                    ReasonCode = entry.Reason,
                    TrackingToken = EncodeTrackingToken(feedRequestId, position, entry.Source, entry.Reason)
                };

                switch (h.ItemType)
                {
                    case FeedItemTypes.Reel:
                        dto.Reel = new FeedReelDto
                        {
                            Id = h.ItemId,
                            StoreId = h.StoreId!,
                            StoreName = h.StoreName ?? "",
                            StoreCategory = h.StoreCategory ?? "",
                            StoreLogoUrl = h.StoreLogoUrl,
                            VideoUrl = h.VideoUrl ?? "",
                            Caption = h.Caption,
                            LikesCount = h.LikesCount,
                            ViewsCount = h.ViewsCount,
                            CreatedAt = h.CreatedAt,
                            IsSaved = savedReels.Contains(h.ItemId),
                            IsStoreFollowed = h.StoreId != null && followedStores.Contains(h.StoreId)
                        };
                        break;
                    case FeedItemTypes.Product:
                        dto.Product = new FeedProductDto
                        {
                            Id = h.ItemId,
                            StoreId = h.StoreId!,
                            StoreName = h.StoreName ?? "",
                            Name = h.ProductName ?? "",
                            Price = (decimal)h.Price,
                            DiscountPrice = h.DiscountPrice.HasValue ? (decimal)h.DiscountPrice.Value : null,
                            Category = h.Category ?? "",
                            ImageUrl = h.ImageUrl,
                            InStock = h.Stock > 0,
                            CreatedAt = h.CreatedAt,
                            IsSaved = savedProducts.Contains(h.ItemId)
                        };
                        break;
                    case FeedItemTypes.Store:
                        double? distanceKm = null;
                        if (request.Latitude is double lat && request.Longitude is double lng
                            && h.Latitude is double slat && h.Longitude is double slng)
                        {
                            distanceKm = Math.Round(HaversineKm(lat, lng, slat, slng), 1);
                        }
                        dto.Store = new FeedStoreDto
                        {
                            Id = h.ItemId,
                            Name = h.StoreName ?? "",
                            Slug = h.Slug ?? "",
                            Category = h.Category ?? "",
                            LogoUrl = h.StoreLogoUrl,
                            CoverUrl = h.CoverUrl,
                            Rating = h.Rating,
                            RatingCount = h.RatingCount,
                            DistanceKm = distanceKm,
                            IsFollowed = followedStores.Contains(h.ItemId)
                        };
                        break;
                }

                items.Add(dto);
            }

            return items;
        }

        private async Task WriteRequestLogAsync(FeedRequestLog log, CancellationToken ct)
        {
            try
            {
                _db.FeedRequestLogs.Add(log);
                await _db.SaveChangesAsync(ct);
            }
            catch (Exception ex)
            {
                // Measurement must never take the feed down.
                _logger.LogWarning(ex, "FeedRequestLog write failed for {FeedRequestId}", log.Id);
            }
        }

        /// <summary>Tie-break order for merge: lower = more specific/personal claim.</summary>
        private static int SourcePriority(string sourceKey) => sourceKey switch
        {
            "following" => 0,
            "commerce_intent" => 1,
            "store_affinity" => 2,
            "nearby" => 3,
            "category_affinity" => 4,
            "trending" => 5,
            "fresh" => 6,
            "exploration" => 7,
            _ => 8
        };

        private static string EncodeTrackingToken(string feedRequestId, int position, string source, string reason)
        {
            var json = JsonSerializer.Serialize(new { rid = feedRequestId, pos = position, src = source, rc = reason });
            return Convert.ToBase64String(Encoding.UTF8.GetBytes(json))
                .TrimEnd('=').Replace('+', '-').Replace('/', '_');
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
