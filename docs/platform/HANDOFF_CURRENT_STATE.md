# HANDOFF — Current State (Checkpoint B2B3 complete)

_Last updated: 2026-07-13. Keep this file current after every milestone._

## Branch & commits
- Branch: `claude/dotnet-production-migration`
- **Checkpoint B2B3 commit: appended by the commit landing this update (see git log) — current HEAD / latest safe checkpoint (build-green, DB migrated, tests 83/83).**
- B2B2 hardening (Part A): `c9719f1`
- Checkpoint B2B2 (buyer commerce): `8d27210` (+ `92a3e53` handoff)

## Checkpoint B2B3 — messaging, notifications, SignalR account isolation (DONE)
- **Hardening (Part A, committed `c9719f1`):** order snapshots + buyer/merchant DTOs; CheckoutSession
  (server-authoritative totals, cart fingerprint, idempotent completion); SavedContent DB CHECK;
  idempotent follow PUT/DELETE; configurable review settle window; account-error-semantics tests.
- **Messaging:** new `ConversationParticipant` (account-scoped) + `Conversation`/`Message` gain
  ConversationType/Status/SenderAccountId/etc. MessagesController `[RequireAccountContext]`:
  conversations/messages resolve by active-account participation; SenderAccountId server-set; safe
  public Account sender DTO (no User email/phone); one persistent buyer_store conversation per
  (buyer account, store); per-account read state + unread counts. buyer_store participants = buyer
  account + Store.AccountId.
- **Notifications:** `Notification.RecipientAccountId` (+ Type/EntityType/DeepLinkRoute/Priority/ReadAt).
  NotificationsController (list, unread-count, {id}/read, read-all) account-scoped; message sends
  create a notification for the OTHER participant account with NO message text. `GET /accounts` now
  returns **truthful** per-account unread_messages_count + unread_notifications_count.
- **SignalR (Part D):** JWT-over-WebSocket (access_token query for /hubs/*); `ChatHub` binds one
  validated active account per connection (account_id query), joins only `account:{id}` +
  authorized `conversation:{id}` groups, re-validates membership live on every method
  (`HubAccountValidator`) so revocation/suspension blocks the next hub call. Canonical `RealtimeEvents`.
- **Backfill (Part E):** idempotent — legacy conversations→participants (buyer personal + store
  account), messages→SenderAccountId (buyer/seller), notifications→recipient personal account;
  ambiguous rows counted and LEFT for manual review (never guessed/deleted). Real DB had 0 legacy
  messaging rows → no-op; logic unit-tested.
- **Migration `AddMessagingAccountScoping`**: 18 columns + ConversationParticipants table + 5 indexes,
  0 drops. Clone-tested before real DB.
- **Verified live (Docker):** P1 conversation invisible to P2 and to second user Q; business B sees
  the store side; store owner's PERSONAL account does NOT see the B inbox; foreign conversation read
  403; message notification to the store account only (no message text); P2 unread=0; independent
  read state (P1 read doesn't clear B side); truthful `GET /accounts` counts (B: 1 msg + 1 notif;
  personals: 0); restart persists conversations/messages/read-state/notifications; SignalR negotiate
  401 without token / 200 with token; public reads + cart isolation intact. DB invariants: 0
  orphan/dup/missing. Tests 83/83.
- **NOT runtime-scripted:** full SignalR WebSocket message/group delivery (needs a WS client) — the
  hub's account-validation + participation logic is unit-tested (`HubAccountValidator`) and the
  negotiate/auth wiring is runtime-verified; live event fan-out is code-complete, not driven end-to-end.
- Safety tag: `safe/b1-checkpoint` → `b3c164a`.
- Checkpoint B2B1 (account-scoped store/product authz): `473995e` (+ `b0a55db` handoff)
- Checkpoint B2A (signup-account + IAccountContext + AccountsController): `ea0d4fd`
- Checkpoint B1 (accounts + backfill): `5936c03` · B0 (EF baseline): `7026cfa`
- Sprint 1: `2c331b5` (+ `28f84a1` R2 fix) · Phase A docs: `df8d78f` · Snapshot: `7fc4704` · Base: `4f475b7`

## Checkpoint B2B2 — account-scoped buyer commerce & social state (DONE, verified)
- **Buyer state is now scoped to the active ACCOUNT, not the User.** Cart, Orders (buyer side),
  Reviews, Follows, and Saved products/content each resolve by the active account.
- **Additive migration `AddBuyerAccountScoping`**: `CartItem.AccountId`, `Order.BuyerAccountId` +
  snapshots (`BuyerDisplayName`, `StoreName`, `OrderItem.ProductName`), `Review.AuthorAccountId`,
  `StoreFollow.FollowerAccountId`; new tables `AccountSavedProducts`, `AccountSavedContents`.
  Cart/Follow unique indexes moved User→Account (nullable, so no conflict on existing/legacy rows);
  legacy `UserId` kept as compat/audit. 0 drops. Clone-tested before real DB.
- **Idempotent buyer-scope backfill** links legacy cart/follow/order/review rows to each user's
  PERSONAL account (never business); order snapshots backfilled from joins. (All buyer tables were
  empty on the real DB, so it was a no-op there — logic verified by unit tests.)
- **Controllers** carry `[RequireAccountContext]`: CartController (cart.view/cart.edit),
  OrdersController (orders.view_own for buyer, orders.view for seller via Store.AccountId,
  purchases.create to place an order), ReviewsController (reviews.create/edit_own/delete_own; safe
  public Account author DTO — no email/phone; author set server-side; PUT/DELETE own only),
  StoresController follow (social.follow; POST toggle + DELETE unfollow) + `me/following`, new
  SavedController (saved.view/saved.manage; products + typed content). Orders/Reviews now DTO-only.
- **Order history immutability**: buyer name, store name, product name, item price, delivery
  address, variants are snapshotted so rename/deletion never corrupts history. Order delete policy:
  NOT cascade on account deletion (no FK cascade; BuyerAccountId is a soft ref; snapshots stand).
- **Shared-business purchase policy**: `checkout.create`/`purchases.create` are owner/admin ONLY
  (managers/staff/viewers cannot spend business money); cart/saved/follow/review operational actions
  available to staff+; viewer read-only. Centralized in `AccountPermissionResolver`.
- **B2B1 correction**: `verification.view` split from `verification.submit` (GET vs POST).
- **Verified live (Docker)**: same-user P1/P2/B isolation — P1 cart/follow/save/order visible to P1
  only; P2 and B see none; switch-back restores P1; order snapshots correct; P2 GET P1's order 403;
  cart cleared after order; unauthorized header 404; public store/product/review reads 200. DB
  invariants: 0 missing/dup/orphan across all buyer tables. Tests 69/69.

## Checkpoint B2B1 — account-scoped business ownership & authorization (DONE, verified)
- **Merchant Store/Product endpoints now authorize by the ACTIVE BUSINESS ACCOUNT**, not
  Store.OwnerId/User.Role. StoresController (`me/store`, `me/verification[+submit]`, `me/analytics`,
  `POST /stores`, `PUT /stores/{id}`) + ProductsController (create/update/delete) carry
  `[RequireAccountContext]` + `AccountGuards.RequireBusiness(ctx, permission)` and resolve the store
  by `Store.AccountId == ctx.AccountId`. Public store/product browsing unchanged.
- **CreateStore** attaches `Store.AccountId = ctx.AccountId` (OwnerId kept as compat/audit only);
  one primary store per business account; Personal/Creator → 403 `BUSINESS_ACCOUNT_REQUIRED`.
- **Products** return DTOs now (fixed the raw-entity leak/cycle); client-supplied foreign StoreId
  rejected; `ProductCreateDto.StoreId` made optional (server resolves it).
- **Permissions** extended (store.create/delete, reels.*) with the B2B1 role mapping; centralized.
- **Migration `AddStoreAccountForeignKey`**: FK `Store.AccountId → Account.Id` (Restrict) + relax
  `IX_Stores_OwnerId` unique→non-unique (User↔Store is now one-to-many; a user may own stores across
  multiple business accounts). Removed the unused `User.Store` navigation. 0 table/column drops.
- **Username concurrency**: bounded retry (regenerate on PG 23505 unique violation) in signup +
  POST /accounts. **Account creation abuse control**: `[EnableRateLimiting("auth")]` + configurable
  `Accounts:MaxPerUser` (default 20) + reserved/type validation + aggregate audit log.
- **Verified live (Docker)**: same-user Personal-vs-Business isolation — Personal active → me/store
  403, create-store 403, analytics 403, store hidden; Business active → 201/200. Product create 201
  (business) / 403 (personal). Foreign business edits store → 403. **Owner user with Personal active
  editing own store → 403 (OwnerId no longer grants access).** Public browse 200. Restart persists
  active account; header switches are request-only. FK Restrict blocks deleting an account with a
  store. DB invariants: 0 orphan/null AccountId. Clone-tested before real DB. Tests 58/58.

## Remaining legacy dependencies (post-B2B2)
- **compatibility-only (soft ref reads, not authz):** `UsersController` has_store (Store.OwnerId);
  `MerchantAnalyticsController` legacy `/merchant/analytics/stats`; all `UserId` columns retained on
  CartItem/Order/Review/StoreFollow as audit fields.
- **pending later checkpoint (out of B2B2 scope):** `MessagesController` (OwnerId), `LiveStreamsController`
  + `LiveShoppingHub` (OwnerId + Role). Messages/Notifications/Live are explicitly deferred.
- **safe public behavior:** public store/product/review/reels browsing (no account context).
- **tightening deferred:** make buyer AccountId columns non-nullable + add FKs (SetNull/Restrict) in a
  later migration once all rows proven linked; `AddStoreAccountForeignKey`-style FKs for buyer tables.

## Checkpoint B2A — signup-account, IAccountContext, AccountsController (DONE, verified)
- **Signup gap closed**: signup now atomically creates User + Personal Account + Owner member +
  `LastActiveAccountId` in a transaction; tokens issued only after commit; rollback on any failure
  (`SIGNUP_FAILED`, no exception leak).
- **Shared provisioning**: `AccountProvisioningService` + `UsernameGenerator` are the single source
  of username rules, used by BOTH signup and backfill. Backfill refactored to use them.
- **NormalizedUsername**: added + populated + **unique index** (case-insensitive: "Hamza"/"hamza"
  collide). Migration `20260711205513_AddAccountContext` (AddColumn + Sql populate + unique index; no drops).
- **IAccountContext** (request-scoped) + `AccountContextResolver` (header → LastActiveAccountId →
  active Personal fallback; never an arbitrary membership; header never persists) + `[RequireAccountContext]`
  filter. Membership loaded live every request (no cache) so revocation takes effect immediately.
- **Central permissions**: `IAccountPermissionResolver` (owner⊃admin⊃manager⊃staff⊃viewer). Responses
  echo effective permissions; backend authoritative.
- **AccountsController**: `GET /accounts`, `GET /accounts/active`, `PUT /accounts/active`,
  `POST /accounts`, `GET /accounts/{id}` — DTO-only, standardized error codes, unread counts null (honest).
- **Verified live**: signup→1 personal account (21 owner perms); create creator+business; list=3;
  switch→business (no new token); restart→active persists; valid header 200; unknown 404; foreign 403;
  revoked 403 `ACCOUNT_MEMBERSHIP_INACTIVE`; suspended 403; deleted 410; store owner path intact,
  cross-user store access 404/403. DB invariants all 0-violations. Tests 48/48.
- Clone-tested `AddAccountContext` before real DB (NormalizedUsername populated, unique index enforced).
  Fresh pre-B2A backup retained.

## Dependencies still on legacy authz (documented for later migration)
- **Store.OwnerId** authz still used by: StoresController, ProductsController, MessagesController,
  MerchantAnalyticsController, LiveStreamsController, UsersController(has_store). Preserved intentionally
  (B2A compatibility). Migrate to AccountContext in a later checkpoint; then drop OwnerId unique index.
- **User.Role / ClaimTypes.Role** still used by: StoresController, ProductsController, OrdersController,
  LiveStreamsController (admin/merchant checks). Keep for back-compat; migrate to permissions later.
- **Soft references** `Store.AccountId` / `User.LastActiveAccountId`: still nullable, no FK. Validated at
  service layer + invariant checks (0 orphans). Future additive migration `AddAccountForeignKeys` planned
  (NOT applied in B2A) — requires clone verification + explicit delete-behavior definition first.

## AI feature track — DESIGN ONLY, gated behind B1+B2
All 8 approved corrections are documented in `docs/platform/AI_*.md` (ARCHITECTURE, OWNERSHIP_MATRIX,
MEASUREMENT_MODES, PRODUCT_READINESS, ROOM_COMPATIBILITY, MEDIA_LIFECYCLE, TRYON_BENCHMARK).
No AI code exists. AI Checkpoint 1 (secure media foundation) starts only after B2 passes.

## Checkpoint B1 — Accounts + additive migration + backfill (DONE, verified)
- Entities: `Account`, `AccountMember` (Domain/Entities/Account.cs). Nullable `Store.AccountId`
  and `User.LastActiveAccountId` added as **soft references** (no FK constraints) to keep the
  migration additive and avoid backfill ordering issues. `Store.OwnerId` unique index KEPT
  (dropped only later once authz uses AccountContext).
- Migration `20260711174432_AddAccounts`: 2 CreateTable + 2 AddColumn, **0 drops** in Up().
- Backfill: idempotent `AccountBackfillService` — personal Owner account per user; business
  account per store (owner member + `Store.AccountId` set); unique/reserved-safe usernames. Runs
  at startup after Migrate() only when `IsBackfillNeeded()`.
- Verified: empty-DB migration apply (both migrations); **clone test via a throwaway container of
  the real B1 image** → AddAccounts applied + 6 personal/2 business backfilled, data unchanged,
  all integrity checks 0-violations, idempotent re-run created nothing.
- **Real DB**: recreated commerce-api (B1 image) → AddAccounts applied + 7 personal/3 business
  created; 0 users missing personal acct, 0 stores unlinked, 10/10 unique usernames; runtime
  healthy (signup/users/me 200, create store 201). Throwaway test DBs dropped; real DB never reset.
- Tests: **22/22** (17 prior + 5 backfill).

## KNOWN B1 BOUNDARY (feeds B2)
New signups AFTER the backfill do not get a Personal Account until the next startup backfill run.
**B2 must wire personal-account creation into the signup path / account API** so every new user
has an account immediately. Expected — B1 scope is "backfill existing".

## Checkpoint B0 — EnsureCreated → EF migrations (DONE, verified)
- **DB is shared by two backends**: 46 tables — PascalCase (.NET/EnsureCreated) + snake_case
  (Python/FastAPI). The EF baseline manages ONLY the 23 .NET PascalCase tables; it never
  references the Python tables.
- Backup: `pg_dump -Fc` of `shoofha_db` → scratchpad `db_backups/shoofha_db_pre_migration_20260711_201247.dump`
  (138 KB, sha256 `e809e9ab…`). Restore: `pg_restore -d <db> <file>`.
- Baseline migration `20260711171408_InitialBaseline` (23 CreateTable in Up, 0 drops;
  drops only in Down). Idempotent script: `docs/migration/sql/InitialBaseline_idempotent.sql`
  (0 destructive ops).
- Design-time factory added (`Infrastructure/Data/DesignTimeDbContextFactory.cs`) so
  `dotnet ef` builds the model without booting Program.cs.
- **Empty-DB test**: `database update` → 23 tables + history, migration recorded. PASS.
- **Clone test**: restored backup (6 users/2 stores), marked baseline applied WITHOUT running
  Up(); data unchanged; `has-pending-model-changes` → "No changes". PASS.
- **Real DB**: history initialized the same tested way (data unchanged: 6 users/2 stores).
- `Program.cs`: `EnsureCreated()` → `Migrate()` with fail-fast in non-Development.
- Docker restart on migrated DB: "No migrations were applied. The database is already up to
  date." API healthy; signup/users/me 200, create store 201. Tests 17/17.
- Throwaway test DBs (`shoofha_empty_test`, `shoofha_clone_test`) dropped. Real DB never
  reset; no `down -v` used.

## What is DONE and verified
- **Sprint 1 (.NET auth/users/stores foundation)** — built, unit-tested (17/17),
  and **verified live against Docker** (Postgres + Redis + commerce-api on :8080):
  - signup returns token + role, no `password_hash` leak
  - send-otp returns NO code (`sent_via: dev_log`); resend cooldown → 429
  - users/me: 200 authorized (role/has_store/is_verified), 401 anonymous, no leak
  - create store: 201 DTO, role user→merchant, Arabic name → `store-xxxx` slug,
    verification_status `draft`, no owner/hash leak
  - duplicate store → 400 `STORE_ALREADY_EXISTS`
  - /stores/me/store 404 (no store); /stores/me/analytics 200; list honors `per_page/lat/lng`
- **Runtime bug fixed:** `CloudflareR2StorageService` threw in its ctor without R2
  creds, 500-ing every StoresController request. Now lazy — verified.
- Docker stack currently UP: `shoofha_postgres`, `shoofha_redis`,
  `shoofha_commerce_api` (Sprint 1 image), `shoofha_ai_service`.
- Local `.env` created (git-ignored) aligned to the EXISTING postgres volume
  password (`shoofha_secure_password_2026`) so no data was destroyed. Existing DB
  has 3 users + full .NET schema (created via `EnsureCreated`).

## What is DESIGNED (Phase A) but NOT yet implemented
Multi-account + capability-based commerce. See sibling docs:
`MULTI_ACCOUNT_ARCHITECTURE`, `ACCOUNT_SECURITY_MODEL`, `BUSINESS_ARCHETYPES`,
`BUSINESS_CAPABILITIES`, `OFFER_AND_BOOKING_MODEL`, `UNIFIED_FEED_CONTRACT`,
`UX_SCREEN_SPECIFICATIONS`, `DATA_MIGRATION_PLAN`, `API_CONTRACT_V2`,
`TEST_MATRIX_V2`, `IMPLEMENTATION_ROADMAP`.

## Partially completed / in progress
- None. No half-applied migrations. Build is green. Safe to stop here.

## Migrations created
- `20260711171408_InitialBaseline` — baseline of pre-existing .NET schema (recorded, not re-run).
- `20260711174432_AddAccounts` — additive: Accounts, AccountMembers, Store.AccountId, User.LastActiveAccountId.
- `20260711205513_AddAccountContext` — additive: Account.NormalizedUsername + Sql populate + unique index.
- `20260711212457_AddStoreAccountForeignKey` — FK Store.AccountId→Account (Restrict) + OwnerId index
  unique→non-unique. Applied to real DB. Reversible (Down re-adds unique — caveat if a user gains 2 stores).
- `20260711215740_AddBuyerAccountScoping` — CartItem/Order/Review/StoreFollow AccountId columns +
  order snapshots + AccountSavedProducts/Contents tables; unique indexes User→Account. Applied to real DB.
- `20260712083857_AddCheckoutAndOrderSnapshots` — order/orderitem snapshots + CheckoutSessions + SavedContent CHECK.
- `20260712214918_AddMessagingAccountScoping` — ConversationParticipants + messaging/notification account columns.
- Deferred: buyer/messaging AccountId FKs + non-nullable tightening; `User.LastActiveAccountId` FK (SetNull).

## Commands to reproduce current state
```
docker compose up -d db redis
docker compose build commerce-api && docker compose up -d commerce-api
cd shoofha-dotnet.Tests && dotnet test        # 17/17
```

## Tests passing / failing
- .NET: 17/17 passing. Flutter: analyze clean on Sprint 1 changed files. No failing tests.

## Known blockers
- Production OTP delivery (only DevLogOtpSender exists).
- Firebase admin key rotation (manual owner action).
- `EnsureCreated` → migrations conversion required before Phase B schema changes.
- Firestore open chat rules, payments, reels feed still pending (Sprints 2–4 of old plan, now folded into new roadmap).

## EXACT next task — Checkpoint B2B3 / later (after approval)
Candidates (pick per new checkpoint decision, do not bundle): (a) member-management endpoints
(invite/edit/remove) with role gates + step-up re-auth; (b) migrate Messages/Live to account context;
(c) Reels ownership — add nullable `Reel.AccountId` (additive, clone-tested) and a ReelsController with
reels.* gates (ownership currently derivable via Reel.StoreId→Store.AccountId). Cart/Checkout/Orders
remain a separate later checkpoint. Do NOT start Flutter account-switcher UI, archetypes, uploads, or AI.

## Safe rollback (prefer non-destructive)
- **Code (preferred)**: `git revert <commit>` for a specific change, or branch from a safe tag:
  `git switch -c recover safe/b1-checkpoint`. Hard reset is an EMERGENCY-only option (only after
  confirming no uncommitted work): `git reset --hard safe/b1-checkpoint`.
- **DB**: migrations are reversible — `dotnet ef database update <previous>` steps back
  (`AddAccountContext` → `AddAccounts` → `InitialBaseline`). `AddAccountContext`/`AddAccounts` Down()
  only drop the new columns/tables/index; data in pre-existing tables is untouched.
- **Full restore**: `pg_restore` a retained backup into a fresh DB. Backups in session scratchpad
  `db_backups/`: pre-migration (`…201247`) and pre-B2A (`…pre_b2a…`). Outside the repo, not committed.
