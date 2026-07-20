# TRENDING_VELOCITY_V1 — Redis time-window engagement velocity (SD2A)

**Weighted counting over rolling windows — explicitly NOT machine learning.**
Code: `Infrastructure/Feed/TrendingVelocityService.cs`,
`Infrastructure/Services/RedisTrendingBackend.cs`; consumed by
`TrendingCandidateSource`; fed by `EventsController` on every ACCEPTED event.

## Structure
- **Buckets:** 5-minute sorted sets `trend:z:{itemType}:{bucket}` (TTL 2 h) and
  1-hour sorted sets `trend:zh:{itemType}:{bucket}` (TTL 26 h). Every applied
  signal increments both granularities.
- **Windows:** `5m` = 2 fine buckets · `1h` = 13 fine buckets · `24h` = 25
  coarse buckets. Queries ZUNIONSTORE the window's buckets into a 30-second
  materialized key, then read the top N.
- **Actor caps:** per (item, actor, 5-min bucket) contributions are tracked in
  `trend:a:{itemType}:{bucket}` (hash; TTL 2 h) and capped at
  `Trending:MaxPerActorPerBucket` (|3.0|, symmetric for negatives) — one
  account replaying events cannot dominate unique-actor engagement
  (verified by test `Single_actor_spam_cannot_dominate_unique_actors`).
- **Privacy:** actor ids are salted-SHA-256 hashed (12 hex chars) before
  touching Redis — no raw account/user identifiers in keys or fields.

## Signal weights (config `Trending:Weights:{event}`; defaults)
impression 0.05 · visible_2s 0.2 · meaningful watch (video_progress ≥
`Trending:MeaningfulWatchMs` = 10 s) 1.0 · video_completed 2.0 · replay 1.0 ·
item_opened 1.0 · product_opened 1.5 · store_opened 1.0 · product_saved 2.0 ·
add_to_cart 3.0 · follow_created 2.0 · share_clicked 2.0 · comments_opened 1.0 ·
**content_hidden −3 · content_reported −5 · not_interested −2**.
Items with net score ≤ 0 never trend.

## Decay, category, locality
Age decay comes from the windows themselves (old buckets fall out) plus the
feed scorer's freshness term. Category/local trending is applied at candidate
level: `TrendingCandidateSource` hydrates the Redis top-N through the DB and
applies the request's category filter; nearby-trending remains the composition
of the nearby source with velocity-informed base scores (per-category Redis
keys are a future optimization, deliberately not v1).

## Failure mode
Every backend op fails soft. Redis down ⇒ `TopAsync` returns empty ⇒
`TrendingCandidateSource` falls back to the SD1 static DB ordering
(likes×3+views in the fresh window) — the feed never depends on Redis.
Ingest never blocks on trending (`RecordAsync` swallows its own errors).
Kill switch: `Trending:Enabled=false`.
