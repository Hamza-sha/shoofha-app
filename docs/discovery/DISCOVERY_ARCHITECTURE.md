# Social Discovery Architecture (SD1 foundation)

## 1. Current-feed audit (from real code, 2026-07-13)
- **No feed endpoint / no ReelsController in .NET.** Flutter `reel_api.dart` calls `/reels`,
  `/reels/for-you`, `/reels/trending`, `/reels/{id}/like|save|click` — **none exist** in .NET (only
  `RecommendationsController` → `/recommendations/products`, `/recommendations/stores`). The home feed
  is effectively broken against the official backend.
- **Feed logic lives in the Flutter client.** `FeedController` (StateNotifier) holds intent-weight
  maps, decay, tokenized search signals, following-store filters — a client-side heuristic ordering.
  Page size 15, page-number pagination, infinite scroll. Not account-scoped (keyed off reactions/
  favorites, not the active account).
- **Zero interaction telemetry reaches the backend.** Flutter `AnalyticsService` only does
  `setUserId/Role`, `logLogin/SignUp/GuestEntry` (Firebase). No impression/click/watch-time/save/
  cart/hide/report events are sent anywhere. `AnalyticsEvent` entity exists (`UserId/StoreId/
  ProductId/EventType/Payload`) but **has no ingest endpoint and no AccountId** (pre-multi-account).
- **No candidate sources, no ranking service, no diversity, no eligibility gate** on the server.
- **Pagination:** page-number (`page`/`per_page`), not cursor. **Caching:** store/product lists cached
  in Redis 5 min; no feed-assembly cache; trending counters absent. **Indexes:** `Reel(StoreId,CreatedAt)`
  only; no feed candidate indexes. **SignalR:** ChatHub (B2B3) — no feed effect.
- **Account scoping:** the feed does not use `IAccountContext` at all today.

**Conclusion:** there is no discovery *system* — just a broken client heuristic with no measurement.
SD1 builds the measurable multi-stage foundation without ML.

## 2. The pipeline (SD1)
```
GET /api/v1/feed  (account-scoped via IAccountContext, cursor paginated)
  → IFeedCandidateSource[]  (Following / Fresh / Trending / Nearby / CategoryAffinity / StoreAffinity /
                             CommerceIntent / Exploration — independent services, config-toggled)
  → Merge (union of candidates, keep best base score per (type,id))
  → Deduplication (same entity collapsed)
  → Eligibility & Integrity Filter (MANDATORY GATE — deleted/inactive/out-of-stock/hidden/reported/
                                    blocked/out-of-range removed; never overridden by score)
  → Lightweight Ranking v1 (config-weighted rule scorer → transparent reason_code)
  → Diversity Reranker (per-store/creator caps, category balance, exploration %, small-store slots)
  → Page Assembly (cursor, cache_hint_seconds, feed_request_id, experiment_id)
  → FeedRequestLog (measurement)
Flutter: account-keyed FeedRepository → FeedController → prefetch + interaction logger → POST /events
```
Everything is an interface so Two-Tower retrieval / ANN / a feature store can replace a stage later
without touching the controller or Flutter. **No ML in SD1.**

## 3. Backend building blocks (IMPLEMENTED)
- `Application/Interfaces/IFeedCandidateSource.cs` (+ `FeedItemTypes`, `FeedQueryContext`,
  `FeedCandidate`), `FeedEventTypes.cs`, `IExperimentService.cs`, `Application/DTOs/FeedDtos.cs`.
- `Infrastructure/Feed/`: `FeedOptions.cs` (ALL tuning, config-bound), `FeedCursor.cs`,
  `FeedEligibilityFilter.cs` (mandatory gate + bulk hydration), `FeedPersonalization.cs`
  (account-scoped affinity loader), `FeedScorer.cs`, `FeedDiversityReranker.cs`,
  `FeedAssemblyService.cs` (orchestrator + assembly cache + FeedRequestLog), and
  `Sources/` — 8 independent sources (following, fresh, trending, nearby,
  category_affinity, store_affinity, commerce_intent, exploration).
- `Infrastructure/Services/ExperimentService.cs` — deterministic SHA-256 account bucketing.
- `WebApi/Controllers/FeedController.cs` (`GET /api/v1/feed`),
  `EventsController.cs` (`POST /api/v1/events`, idempotent batch ingest).
- Config: `Feed:Weights:*`, `Feed:Diversity:*`, `Feed:Sources:*`, `Experiments:*`
  (see EXPERIMENTATION_FOUNDATION.md). One broken source degrades the feed, never kills it.

## 4. New tables (additive migration `AddFeedDiscovery`)
`FeedInteractionEvents` (unique `(AccountId,EventId)`), `AccountContentFeedbacks`
(unique `(AccountId,ItemType,ItemId,FeedbackType)`), `ExperimentAssignments`
(unique `(AccountId,ExperimentKey)`), `FeedRequestLogs`; plus feed-scan indexes
`Reels(CreatedAt)`, `Products(CreatedAt)`. Up() = 4×CREATE TABLE + 11×CREATE INDEX,
zero drops/alters — SQL inspected. No ML tables.

## 5. Account scoping (verified by tests)
Candidates, feedback/hidden items, personalization, experiments, cursor sessions,
events and cache keys are ALL keyed by the **active account** (`IAccountContext`),
never the User. P1 hiding content never affects P2; same seed + different account
⇒ different cache entries and independent ranking.

## 6. Flutter architecture (IMPLEMENTED)
- `core/api/feed_api.dart` — `GET /feed` + `POST /events` (account header automatic).
- `features/feed/domain/discovery_feed_models.dart` — typed contract models +
  `toFeedReel()` adapter so the existing `FeedReelCard` renders unchanged.
- `features/feed/application/discovery_feed_controller.dart` —
  `discoveryFeedProvider(surface)`: autoDispose family that WATCHES the active
  account id ⇒ account switch rebuilds a fresh loading state (no stale flash, no
  leak); cursor pagination with cross-page dedupe and a hard in-flight guard.
- `features/feed/application/feed_interaction_logger.dart` — the ONLY place events
  are constructed: session boundaries, impression-once semantics, 2 s visibility
  timer, 20-event/15 s batching, retry-safe queue, flush+clear on account switch.
- `active_account_notifier.dart` now flushes telemetry under the old account and
  invalidates the legacy feed provider on switch.
- Home "For You" is served by the discovery feed (`surface=home`,
  `content_types=reel`); Following/Search remain on the legacy client controller
  until their surfaces migrate (documented limitation — legacy `/reels` endpoints
  still don't exist server-side).

## 7. SD2A additions (2026-07-19)
- **Signed cursors:** `FeedCursorProtector` — HMAC-signed v2 session tokens bound
  to (account, surface, experiment) with a 900 s TTL; `FEED_CURSOR_EXPIRED`(410) /
  `FEED_CURSOR_INVALID`(400); Flutter auto-refreshes once on 410. CURSOR_SEMANTICS.md.
- **Canonical surfaces:** home_for_you / home_following (STRICT following-only) /
  explore / nearby / products / stores, with per-surface source allowlists
  (`Feed:SurfaceSources`); `home`/`reels` kept as compat aliases.
- **Real /reels endpoints:** `ReelsController` (list/search/create/like/save/view,
  legacy contract keys) — Flutter no longer calls routes that don't exist;
  merchants can publish reels against .NET for the first time.
- **Trending velocity:** Redis windowed, actor-capped weighted engagement
  (TRENDING_VELOCITY_V1) feeding `TrendingCandidateSource`, DB-counter fallback.
- **Retention enforcement:** daily `FeedDataRetentionJob` (Hangfire) — see
  PRIVACY_AND_RETENTION.md.
- **Event wiring completed:** follow/share/store-open/product-open/save/cart/
  checkout/order (server-confirmed)/hide/not-interested (share-sheet actions with
  optimistic removal)/notification_received (realtime tap) + full video lifecycle
  (started/quartile progress/completed/replayed via the logger; app-background
  pause; first-frame perf metric). notification_opened awaits a real
  notifications list UI (documented gap).

## 8. Candidate-source reality audit (SD2A, verified against code + runtime logs)
Runtime counts from the dev dataset (5 stores/12 reels/6 products); every source
pre-filters store `IsActive && VerificationStatus='approved'` (+ product
active/stock) and takes ≤ `Feed:CandidateTakePerSource` (80).

| Source | Tables (indexes) | Signals & base score | Runtime count (cold / personalized) | Quality |
|---|---|---|---|---|
| following | StoreFollows (`FollowerAccountId,StoreId` uq) → Reels (`StoreId,CreatedAt`), Products (`StoreId,…`) | ACTIVE-account follows; positional 0.5–1.0; `FOLLOWING`/`NEW_FROM_FOLLOWED_STORE` | 0 / 3 | **REAL** (empty without follows — never backfills) |
| fresh | Reels/Products (`CreatedAt`) | recency only, by design; `FRESH` | 18 / 18 | **REAL** as a recency source — NOT personalized, and never claimed to be |
| trending | Redis `trend:*` buckets → Reels hydration; DB counters fallback (`CreatedAt`) | actor-capped windowed velocity; `TRENDING` | 12 (DB fallback) / 1–12 (velocity as buckets fill) | **REAL** with velocity; **PARTIAL** on DB fallback (static popularity, no uniqueness) |
| nearby | Stores (`Latitude/Longitude` scan + haversine) → Reels | request lat/lng only; 1−dist/radius; `NEARBY_STORE`/`TRENDING_NEARBY` | 0 / 0 | **EMPTY** in dev (no store coords, no client location) — REAL by design when both exist |
| category_affinity | AccountSavedProducts+OrderItems+StoreFollows → Reels/Products (`Category`) | weighted account category history (saved 3/ordered 2/followed 1); `POPULAR_IN_CATEGORY`/`BASED_ON_SAVED_CATEGORY` | 0 / 3 | **REAL** (cold-start EMPTY) |
| store_affinity | Orders(`BuyerAccountId,CreatedAt`)+saved+cart → store content | commercially-touched stores; `RECENTLY_ACTIVE_STORE` | 0 / n>0 with orders/saves | **REAL** (cold-start EMPTY); overlaps following when a followed store is also purchased-from — merge dedup + source priority resolve it |
| commerce_intent | CartItems(`AccountId`)+AccountSavedProducts → Products (`Category`) minus owned | live cart/saved categories; `BASED_ON_CART` | 0 / n>0 with cart | **REAL** (cold-start EMPTY); semantic sibling of category_affinity restricted to in-stock products excluding owned |
| exploration | Stores (recent 200, non-followed) + 1 reel each | session-seeded sample, deliberately non-personalized; `EXPLORE_NEW_STORE` | 17 / 17 | **REAL** as exploration (equal-chance policy is the feature) |

No source is BLOCKED. Cold-start feeds are honestly fresh+trending+exploration —
generic by necessity, labeled as such via reason codes, never sold as
personalization.

## 9. Performance instrumentation
Server: `FeedRequestLogs` records per-page `DurationMs`, candidate/eligible/returned
counts, cache hit, experiment — the before/after baseline for every future ranking
change. Client: `feed_requested`, `feed_page_loaded` and `perf_metric`
(`feed_request_latency`) flow through `/events` per surface. Remaining §11 metrics
(first-frame, scroll frame drops, …) are defined in the taxonomy (`perf_metric`)
and wired incrementally.
