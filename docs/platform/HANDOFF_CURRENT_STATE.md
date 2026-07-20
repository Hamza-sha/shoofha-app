# HANDOFF — Current State (SD2A Discovery Completion)

_Last updated: 2026-07-19. SD2A gate: PARTIAL PASS — everything except the
physical-device acceptance is implemented, tested and Docker-runtime verified;
V2058 was not connected in either session (see
docs/discovery/DEVICE_ACCEPTANCE_SD2A.md for the ready-to-run 28-step script)._

## Branch & Checkpoint References
- **Branch:** `claude/sd2a-discovery-completion` (from `safe/sd1-partial-pass` = `0dbe885`)
- **SD1 commits:** `8f769b5`·`2604014`·`215d12f`·`d9e4d20`·`5eb1544`·`6d6a4a9`·`0dbe885`
- **SD2A commits:** `6078d5f` signed cursors · `7afb0b4` surfaces + real /reels ·
  `adb1980` trending velocity + retention · `2ec25d9` flutter wiring/media/recovery ·
  `1b3763e` tests · `73b0e35` redis fail-fast · (+ docs commits recording this state)
- Pre-existing repo note: `git fsck` reports the OLD tag
  `safe/ag0-ag4-canonical-pass` pointing at a missing object (`d0a7f4a…`, from the
  external "antigravity" session that never pushed its objects here). Left
  untouched — owner may delete the broken tag.

## Milestone SD2A — Discovery Completion (DONE except device, 2026-07-19)
- **Signed cursors** (CURSOR_SEMANTICS.md): HMAC v2 session tokens bound to
  account/surface/experiment, 900 s TTL from first page; 400 `FEED_CURSOR_INVALID`
  / 410 `FEED_CURSOR_EXPIRED`; Flutter auto-refreshes once on 410.
- **Canonical surfaces**: home_for_you / home_following (STRICT following-only) /
  explore / nearby / products / stores + compat aliases; per-surface source
  allowlists in `Feed:SurfaceSources`.
- **Real /reels endpoints** (`ReelsController`): list/search/create/like/save/view
  with the legacy contract — Flutter no longer calls nonexistent routes; home
  Following + Explore ride /feed; search stays literal search.
- **Event wiring complete** through `FeedInteractionLogger` (+ video lifecycle:
  quartiles/completion/replay, first-frame metric, background pause; hide /
  not-interested share-sheet actions with optimistic removal). Gaps:
  comments_opened / content_reported / notification_opened await their UIs.
- **Trending velocity v1** (TRENDING_VELOCITY_V1.md): Redis 5m/1h/24h windows,
  actor caps, negative penalties, hashed actors, DB fallback. Not ML.
- **Retention enforced**: daily `feed-data-retention` Hangfire job (batched,
  idempotent, dry-run; deleted-account purge + event tombstoning).
- **Verification**: 138/138 dotnet · 12/12 flutter · 0 analyzer errors ·
  26/26 SD1 smoke + 13/13 SD2A functional checks on Docker · baseline
  PERFORMANCE_BASELINE_SD2A.md (cold p50 63 ms / warm 16 ms / redis-down 82 ms
  after fix `73b0e35`; concurrency capped by the global 100 req/min rate-limit
  partition — flagged for review).
- **Next (SD2B suggestion)**: V2058 device acceptance, notifications list UI +
  notification_opened, report flow UI, per-request DB query instrumentation,
  rate-limiter partition review, poster-before-video media work.

## Milestone SD1 — Social Discovery Foundation (DONE, 2026-07-18)
The feed is now a measurable multi-stage server pipeline, not a query:
`GET /api/v1/feed` (account-scoped, cursor) → 8 `IFeedCandidateSource` services →
merge/dedup → **mandatory eligibility gate** → configurable rule scorer (NOT ML) →
deterministic diversity reranker (incl. 10 % exploration guarantee) → page assembly
(account-keyed Redis assembly cache) → `FeedRequestLog`. `POST /api/v1/events`
ingests EVENT_TAXONOMY_V1 idempotently; hidden/reported/not_interested feed the
eligibility gate. Deterministic account-bucketed `ExperimentService`
(server-authoritative, kill-switched, `feed_ranking_v1` registered, default off).
Flutter: `discoveryFeedProvider(surface)` (rebuilds on account switch — no stale
flash), `FeedInteractionLogger` (single event construction point, impression-once,
batched, retry-safe, flushed+cleared on switch), home "For You" served by `/feed`.
Legacy Following/Search home modes still use the old client path (its `/reels`
endpoints STILL don't exist in .NET — pre-existing, unchanged by SD1).
Docs: `docs/discovery/` (architecture, taxonomy, contract, ranking, cache,
experimentation, privacy/retention, notification governance).

### SD1 verification evidence
- `dotnet test`: **110/110** (22 new feed tests; also repaired the snapshot-broken
  SignalR e2e harness). `flutter analyze`: 0 errors. `flutter test`: 9/9.
- Migration `AddFeedDiscovery` (4 new tables + indexes): SQL inspected (additive
  only), empty-DB apply, rollback (Down), re-apply, and live Docker-DB upgrade all
  clean.
- Docker runtime smoke (real backend, fresh user with P1/P2/B): **26/26** —
  contract fields, multi-source items, dedup, no same-store adjacency, sensitive-
  field scan, cursor page disjointness, FOLLOWING reasons for P1 only, independent
  P2/B feeds, ingest accepted/dup/rejected accounting, cross-request replay dedup,
  content_hidden gating P1 but not P2, foreign-account-header rejection, anonymous
  401, invalid surface 400, FeedRequestLogs/FeedInteractionEvents rows written.
- Perf baseline (dev Docker, seeded demo data): 9 requests, avg 73 ms, max 212 ms
  (cold assembly), assembly-cache hit path exercised. No "before" exists — the old
  system had no feed endpoint at all.
- **Not done:** physical Android V2058 run (device not connected), Flutter
  app-level §16 walkthrough, video-event wiring to the player, retention/deletion
  job (policy documented). Next session: connect V2058 → run §16 script.

## Database & EF Core Migrations Sequence (`dotnet ef migrations list`)
1. `InitialBaseline`
2. `AddAccounts`
3. `AddAccountContext`
4. `AddStoreAccountForeignKey`
5. `AddBuyerAccountScoping`
6. `AddCheckoutAndOrderSnapshots`
7. `AddMessagingAccountScoping`
8. `AddFeedDiscovery` (SD1: FeedInteractionEvents, AccountContentFeedbacks, ExperimentAssignments, FeedRequestLogs)

## Milestone AG0–AG4 — Multi-Account & SignalR Realtime Architecture (DONE)
- **AG0:** Repository takeover, branch setup, safety checkpoint tag `safe/b2b3-checkpoint`.
- **AG1 (SignalR Realtime Event Fan-out Tests):** Integration tests in `SignalREndToEndTests.cs` (5/5 test methods, 13 verification points) verifying event delivery (`message.created`, `notification.created`, `unread_counts.updated`) to target account connections (`P1`, `accB`), strict isolation from unrelated accounts (`P2`, `Q`, store owner's personal account), live membership revocation handling, and account reconnect subscription cleanup.
- **AG2 (Flutter Active-Account Architecture):** Typed domain models (`AccountSummary`, `ActiveAccountContext`), `AccountApi`, central `ApiClient` header injection (`X-Shoofha-Account-Id`), secure local storage persistence, and Riverpod `ActiveAccountNotifier` state management with rollback.
- **AG3 (Arabic RTL Account Switcher UI):** `AccountSwitcherSheet`, `CreateAccountScreen`, `ManageAccountsScreen`, with entry points in Profile header, bottom nav long-press, and Settings screen.
- **AG4 (Realtime Integration & Physical Verification):** Integrated `RealtimeService` for SignalR WebSocket connection lifecycle with active account context. Physical device verification on Android V2058 (`http://192.168.1.137:8080/api/v1`) confirming seamless switching (`P1 → P2 → Business B → P1`), state isolation, app restart restoration, and clean rollback on failure.
