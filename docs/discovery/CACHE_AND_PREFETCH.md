# CACHE_AND_PREFETCH — layered caching & media strategy (SD1)

## Backend
| Layer | Key | TTL | Invalidation | Notes |
|---|---|---|---|---|
| Feed assembly cache (Redis) | `feed:asm:{accountId}:{surface}:{seed}` | max(`Feed:AssemblyCacheTtlSeconds`, `Feed:CursorTtlSeconds`) = 900 s | TTL only | Ranked **id-list only** (type/id/source/reason/score). Held ≥ the cursor session TTL so live sessions slice one pinned ordering. Page items are re-hydrated + re-gated on EVERY request, so eligibility can never be served stale. Kill switch `Feed:AssemblyCacheEnabled`. |
| Trending velocity buckets (Redis) | `trend:z/zh/a:{itemType}:{bucket}` | 2 h / 26 h | TTL only | see TRENDING_VELOCITY_V1.md — hashed actor ids, no raw identity |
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

## Media (SD2A video lifecycle)
- Only the ACTIVE pager card plays; `isPlayActive` transitions pause off-screen
  players; disposal releases the controller; app background/inactive pauses
  playback (`WidgetsBindingObserver` in `FeedReelCard`); account switch rebuilds
  the feed provider, disposing all old media.
- **Muted-by-default policy:** feed videos start muted (volume 0) and loop;
  audio activation is a deliberate user action (future control).
- Prefetch: bounded to the next `feedVideoPrefetchCount` (3) reels via
  `VideoCacheService` — full files are never mass-prefetched. Failure to init a
  video is swallowed once (no retry storm).
- First-frame time is measured per video (`perf_metric: video_first_frame`);
  quartile progress/completion/replay flow through the logger, throttled to
  ~1 sample/s at the widget and quartile-deduped in the logger.
- Images/posters: CDN URLs come from DTOs; standard image cache applies.
  Poster-before-video and cancelling off-screen image downloads remain follow-up
  items for the media checkpoint.

## Telemetry batching (client)
`FeedInteractionLogger`: flush at 20 events or 15 s; failed batches stay queued
(server `event_id` idempotency makes retry safe); queue cap 500 (oldest dropped);
queue is flushed-then-cleared on account switch, never re-attributed.
