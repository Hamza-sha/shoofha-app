# EXPERIMENTATION_FOUNDATION — flags, weights, deterministic bucketing (SD1)

Deliberately minimal: no experimentation platform, no client-side assignment.

## Server-authoritative configuration (single source of truth)
All knobs bind from configuration with safe code defaults (`FeedOptions`):
- `Feed:Weights:*` — scorer weights (RANKING_V1).
- `Feed:Sources:{key}:Enabled|Weight` — per-source kill switches / reweighting.
- `Feed:Diversity:*` — window, per-store/creator/category caps, type run cap,
  `ExplorationPercent`.
- `Feed:DefaultPageSize`, `Feed:MaxPageSize`, `Feed:CacheHintSeconds`,
  `Feed:AssemblyCacheEnabled|AssemblyCacheTtlSeconds`,
  `Feed:FreshnessHalfLifeHours`, `Feed:FreshWindowDays`, `Feed:NearbyRadiusKm`.
- Env form: `Feed__Weights__Freshness=1.2` etc. — this IS the "remote config"
  abstraction for SD1; a hosted config service can later hydrate the same section.
- Client prefetch count (3 videos) and page size live client-side for now; page
  size is server-clamped regardless.

## Experiments (`IExperimentService` / `ExperimentService`)
- **Deterministic account bucketing:** `bucket = SHA256("{key}:{accountId}")[0..3] mod 100`.
  Pure function — same account always resolves the same variant; different
  accounts of the same User bucket independently (account = personalization
  identity).
- Config per experiment: `Experiments:{key}:Enabled` (kill switch — disabled ⇒
  everyone is `control`, instantly) and `Experiments:{key}:TreatmentPercent` (0–100).
- `ExperimentAssignment` row is written on first ENABLED exposure — an analysis
  record (join events↔variant), NOT the source of truth; the hash is. Unique
  `(AccountId, ExperimentKey)`.
- `experiment_id` (`"feed_ranking_v1:control"`) rides on every feed response and
  is echoed on events. Since SD2A it is also SIGNED INTO the feed cursor: a
  variant change ends the pagination session (`FEED_CURSOR_EXPIRED`) instead of
  silently continuing another experiment's assembly.
- **The client cannot assign itself:** no assignment inputs exist in any API; the
  variant is computed server-side only.
- SD1 registers one experiment key: `feed_ranking_v1` (default: disabled).

## Safe defaults & kill switches
Every source, the assembly cache and every experiment can be disabled by config
without a deploy. Defaults ship conservative (exploration 10 %, experiment off).
