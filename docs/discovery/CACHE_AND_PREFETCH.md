# CACHE_AND_PREFETCH — layered caching & media strategy (SD1)

## Backend
| Layer | Key | TTL | Invalidation | Notes |
|---|---|---|---|---|
| Feed assembly cache (Redis) | `feed:asm:{accountId}:{surface}:{seed}` | `Feed:AssemblyCacheTtlSeconds` (120 s) | TTL only | Ranked **id-list only** (type/id/source/reason/score). Page items are re-hydrated + re-gated on EVERY request, so eligibility can never be served stale. Kill switch `Feed:AssemblyCacheEnabled`. |
| Store/product list cache (Redis, pre-existing) | endpoint-specific | 5 min | TTL | untouched by SD1 |
| Trending counters | — | — | — | SD1 approximates from DB counters; a Redis rolling counter can replace `TrendingCandidateSource` behind the same key later |

**No cross-account leakage by construction:** every feed cache key embeds the
AccountId; the cached value contains ids only (no personalized fields — those are
computed per request); tests assert two accounts with the same seed produce two
distinct cache entries.

## Flutter
- **In-memory page cache:** `DiscoveryFeedController` state (items + cursor) IS the
  cache, held per `(surface)` family instance whose dependency is the ACTIVE
  account id — switching accounts rebuilds it (autoDispose drops the old state, no
  disk residue, no stale flash). Bounded by pagination (15/page) and session scope.
- **Disk cache:** deliberately NOT enabled for feed pages in SD1 (account-scoped
  invalidation on disk is a privacy trap; revisit with an explicit design).
- **`cache_hint_seconds`** (response field, default 30): how long the client may
  treat the newest page as fresh before a foreground refresh should re-request.

## Media
- Video: `VideoCacheService.preCacheVideos` prefetches the next **3** reels on page
  change (existing service, wired for the discovery path too). Off-screen players
  pause (existing `isPlayActive` contract in `FeedReelCard`).
- Images/posters: CDN URLs come from DTOs (`store_logo_url`, `image_url`,
  `cover_url`); standard image cache applies. Poster-before-video and cancelling
  off-screen downloads remain follow-up items tracked for the media checkpoint.

## Telemetry batching (client)
`FeedInteractionLogger`: flush at 20 events or 15 s; failed batches stay queued
(server `event_id` idempotency makes retry safe); queue cap 500 (oldest dropped);
queue is flushed-then-cleared on account switch, never re-attributed.
