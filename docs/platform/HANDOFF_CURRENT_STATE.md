# HANDOFF — Current State (SD1 Social Discovery Foundation Complete)

_Last updated: 2026-07-18. SD1 gate: PARTIAL PASS (all code/tests/Docker runtime
verified; physical-device pass pending — V2058 was not connected)._

## Branch & Checkpoint References
- **Branch:** `claude/social-discovery-foundation`
- **Safety Tag:** `safe/pre-social-discovery-foundation` (`a695ed04…`, = B2B3+snapshot HEAD)
- **SD1 commits:** `8f769b5` docs(discovery) · `2604014` feat(discovery) pipeline ·
  `215d12f` fix(tests) SignalR harness · `d9e4d20` test(discovery) ·
  `5eb1544` feat(flutter) discovery feed · `6d6a4a9` fix(tests) jwt resolve ·
  (+ final docs(platform) commit recording this state)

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
