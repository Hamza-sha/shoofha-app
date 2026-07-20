# CLAUDE.md — Shoofha project guide (read before any change)

This file is the source of truth for architecture decisions. Do not contradict
it in future sessions without an explicit product decision from the owner.

## Official architecture
- **.NET 8 (`shoofha-dotnet/`, port 8080) is the single official backend** for
  ALL commerce and social-commerce functionality: auth, users, stores, products,
  reels, cart, checkout, orders, payments, reviews, messages, notifications,
  merchant management, admin, marketing, live shopping.
- **Python FastAPI (`backend/`) is an AI-only service.** It must not own any of
  the above. It is reached only behind the .NET API via `AIService__Url`
  (`Infrastructure/Services/AIService.cs`). The legacy full route set in
  `backend/app/api/routes/` is the historical contract reference and is being
  retired endpoint-by-endpoint as .NET reaches parity — do not build new
  Flutter features against it.
- **Flutter (`lib/`)** talks only to the .NET commerce API.

## API base paths
- Base path: `/api/v1`.
- Physical Android device: `http://192.168.1.137:8080/api/v1`.
- Emulator default (no dart-define): Android `10.0.2.2:8080`, iOS/desktop `localhost:8080`.
- Swagger: `http://localhost:8080/swagger`. AI service (local): `http://localhost:8001`.
- Run on device: `flutter run -d V2058 --dart-define=API_BASE=http://192.168.1.137:8080/api/v1`

## Contract rules
- Identical paths and snake_case field names Flutter ↔ .NET (enforced by
  `JsonSerializerOptions.PropertyNamingPolicy = SnakeCaseLower` in `Program.cs`).
- **Return typed DTOs only. Never return EF entities or navigation properties**
  (they cause JSON cycles and leak `PasswordHash`/`FcmToken`/IBAN).
- Query-string params that are snake_case on the wire need `[FromQuery(Name="...")]`
  (the JSON policy does NOT rename query binding). Example: `per_page`, `lat`, `lng`.
- Error envelope: `{ "code": "SNAKE_UPPER", "message": "<arabic>", "detail": "<arabic>", "errors": {} }`.
  `detail` is kept for the existing Flutter parser (`_handleResponse` reads
  `detail || message || errors`).
- Pagination: new list endpoints use `{ items, page, page_size, total, has_more }`.
  Existing list endpoints already consumed by Flutter keep their current keys
  (`stores`/`reels`/`orders`, `total`, `page`, `per_page`) — do not rename them.
- Never return frontend-generated ids as real database ids (no fake order numbers).

## Security rules (see docs/migration/SECURITY_BLOCKERS.md)
- **Never** return OTP codes, passwords, tokens, Firebase keys, Stripe secrets,
  DB creds, JWT secrets, or internal exception details in responses or logs.
- OTP: code goes only to `IOtpSender`. The only implemented sender logs to the
  server console **in Development only** (`DevLogOtpSender`). Production needs a
  real email/SMS sender. Attempt limit 5, resend cooldown 60s, 5-min TTL.
- All secrets come from env / `.env` (git-ignored). `.env.example` documents them.
  In Production the API fails fast if `JWT:SecretKey` is weak/missing.
- Firebase service-account keys are git-ignored and must be rotated (they were
  distributed in the project folder). Never commit them; load via env/mounted secret.
- Enforce on every endpoint: authentication, role authorization, and resource
  ownership (store owner, order owner, conversation participant, admin).

## Testing commands
- .NET: `cd shoofha-dotnet.Tests && dotnet test`
- .NET build: `cd shoofha-dotnet && dotnet build`
- Flutter: `flutter pub get && flutter analyze && flutter test`
- Docker: `docker compose --env-file .env config && docker compose build commerce-api && docker compose up -d && docker compose ps`

## Migration & DB rules
- Schema evolution is managed exclusively via EF Core Migrations (`context.Database.Migrate()`).
- Money must be `decimal`, not `double`. Add a stock concurrency token.
- Do not run destructive migrations or delete the user's local DB without
  explicit confirmation and a prominent report.

## Definition of done (per endpoint)
Route exists · authorized · request matches Flutter · response matches Flutter ·
no sensitive fields · DB change valid · `dotnet build` + `dotnet test` pass ·
Docker service starts · the real user flow is verified · docs updated · focused commit.

## Prohibited practices
- No fake API success, fake products/orders/payments, or hidden fallback data.
- No claiming a feature works before it is built AND verified.
- No placeholder Stripe keys as a "working" payment path.
- No charging USD when the displayed price is JOD (verify Stripe currency support).
- No blind file edits — understand the existing architecture first.

## Known Development-only behavior
- OTP is logged to the server console (never returned) — Development only.
- Hangfire dashboard and permissive CORS are open in Development only.
- Anonymous Firebase sign-in at app boot is a security concern flagged for the
  Sprint 4 chat-architecture decision — do not build new features that depend on it.

## Multi-account implementation status (AG0–AG4 COMPLETE & VERIFIED)
- **Identity ≠ Account is fully operational.** `Account` + `AccountMember` exist; every user has a Personal
  Owner account (created atomically at signup; backfill repairs legacy rows).
- **Active account context**: Sent via `X-Shoofha-Account-Id` header by `ApiClient` -> resolved by `AccountContextResolver` + `[RequireAccountContext]`.
- **SignalR Realtime Event Isolation**: `ChatHub` binds `account_id` on connect; events (`message.created`, `notification.created`, `unread_counts.updated`) reach authorized participant connections only (`P1`, `accB`), strictly isolated from unrelated accounts (`P2`, `Q`, store owner's personal account). Live membership re-validation (`HubAccountValidator`) blocks revoked/suspended connections.
- **Flutter Multi-Account Architecture**: `AccountSummary`, `ActiveAccountContext`, `AccountApi`, `ActiveAccountNotifier`, adaptive Arabic RTL UI (`AccountSwitcherSheet`, `CreateAccountScreen`, `ManageAccountsScreen`), and `RealtimeService` integration. Physical Android device V2058 verification passed seamlessly.

## Social discovery status (SD1 FOUNDATION COMPLETE — 2026-07-18)
- **The Feed is a multi-stage server pipeline, never one query/endpoint:**
  `GET /api/v1/feed` (account-scoped, cursor-paginated) → `IFeedCandidateSource`×8 →
  merge/dedup → mandatory eligibility gate (never overridden by score) → config-weighted
  rule scorer (transparent reason codes — NOT ML) → deterministic diversity reranker →
  page assembly + `FeedRequestLog`. Config lives in `Feed:*`; per-source kill switches.
- **Telemetry**: `POST /api/v1/events` — EVENT_TAXONOMY_V1, closed allowlist, typed
  columns only, idempotent per (AccountId, EventId), identity stamped server-side.
  Flutter events go ONLY through `FeedInteractionLogger` (never hand-built in UI).
- **Experiments**: `IExperimentService` — deterministic SHA-256 account bucketing,
  server-authoritative, kill-switched (`Experiments:{key}:*`); clients cannot self-assign.
- **Account isolation**: personalization, feedback, experiments, cursor sessions, events
  and cache keys are all ACTIVE-ACCOUNT-scoped; `discoveryFeedProvider` rebuilds on switch.
- Docs in `docs/discovery/` are the contract — extend the pipeline stages (e.g. future
  Two-Tower/ANN retrieval) behind the existing interfaces; do not bypass them.

## Social discovery status (SD2A COMPLETION — 2026-07-19)
- **Cursors are signed session tokens** (HMAC v2, bound to account+surface+experiment,
  900s TTL): tampered/foreign ⇒ 400 `FEED_CURSOR_INVALID`; TTL/experiment/version ⇒
  410 `FEED_CURSOR_EXPIRED` (Flutter auto-refreshes once). See CURSOR_SEMANTICS.md.
- **Canonical surfaces**: home_for_you · home_following (STRICT following-only) ·
  explore · nearby · products · stores (`home`/`reels` = compat aliases;
  `Feed:SurfaceSources` allowlists). Home For You/Following + Explore ride `/feed`.
- **`/reels` endpoints are REAL now** (`ReelsController`, legacy contract keys):
  list/search(create for business accounts)/like/save/view — never re-point Flutter
  at ranking for search; search stays literal.
- **Trending = Redis windowed velocity** (actor-capped, negative penalties, hashed
  actors, DB fallback — TRENDING_VELOCITY_V1.md). Weighted counting, NOT ML.
- **Retention is enforced** by the daily `feed-data-retention` Hangfire job
  (batched/idempotent/dry-run; deleted accounts purged + events tombstoned).
- All client events flow through `FeedInteractionLogger` ONLY (video quartiles,
  server-confirmed order_created, eager negative-feedback flush). Pending UIs:
  comments, report flow, notifications list (their events are defined, unwired).
- V2058 device acceptance still pending (device never connected) —
  DEVICE_ACCEPTANCE_SD2A.md holds the ready 28-step script.

## Platform direction (approved product vision — Phase A designed 2026-07-11)
Shoofha is a multi-account, capability-based social-commerce + local-discovery platform,
not a single product-cart app. Two architectural principles govern all new work:
1. **Identity ≠ Account.** `User` = credentials (JWT subject). `Account` = switchable
   workspace (personal/business/creator). `AccountMember` = membership + role. Active
   account is chosen per-request via the validated `X-Shoofha-Account-Id` header
   (`IAccountContext`), never trusted from the client, never encoded in the JWT.
2. **A Store is not always a product shop.** Each business chooses a primary archetype
   (product_commerce | venue_experience | high_consideration | mobility_service | hybrid)
   and enables normalized, server-validated capabilities. CTAs come from backend
   capability/offer resolution — Flutter must never infer actions from a visual category.
Money is `decimal`; bookings/inventory use concurrency protection; no cart CTA on non-cart
content. Full design in `docs/platform/` (start at IMPLEMENTATION_ROADMAP + HANDOFF_CURRENT_STATE).
Do not contradict this without an explicit owner decision. Phases implemented sequentially;
Phase B (multi-account foundation) is next and requires converting `EnsureCreated` → EF migrations first.

## Migration docs
See `docs/migration/`: CURRENT_ARCHITECTURE, API_PARITY_MATRIX, SECURITY_BLOCKERS,
MIGRATION_PLAN, TEST_MATRIX, CHANGELOG_DOTNET_MIGRATION.
See `docs/platform/`: MULTI_ACCOUNT_ARCHITECTURE, ACCOUNT_SECURITY_MODEL, BUSINESS_ARCHETYPES,
BUSINESS_CAPABILITIES, OFFER_AND_BOOKING_MODEL, UNIFIED_FEED_CONTRACT, UX_SCREEN_SPECIFICATIONS,
DATA_MIGRATION_PLAN, API_CONTRACT_V2, TEST_MATRIX_V2, IMPLEMENTATION_ROADMAP, HANDOFF_CURRENT_STATE.
