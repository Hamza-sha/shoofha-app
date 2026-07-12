# Changelog — .NET Production Migration

## Phase 0 / 1 — Discovery & protection
- Created branch `claude/dotnet-production-migration` from master `4f475b7`.
- Snapshot commit `7fc4704` preserving all uncommitted user work.
- Authored `docs/migration/`: CURRENT_ARCHITECTURE, API_PARITY_MATRIX, SECURITY_BLOCKERS, MIGRATION_PLAN, TEST_MATRIX, this changelog.

## Sprint 1 — Secure Auth + Users + Merchant Store foundation

### Security (Phase 3)
- OTP: `code` removed from `send-otp` response entirely; delivered via
  `IOtpSender` (`DevLogOtpSender` logs to console in Development only). Added
  60s resend cooldown, 5-attempt lockout, OTP consumed on success, 5-min TTL.
- Added a stricter `auth` rate-limit policy (15/min/IP) on `AuthController`.
- Externalized ALL docker-compose secrets to `.env` (`${VAR:?}` = required);
  added `.env.example`. Verified compose fails fast when secrets are absent.
- .NET fails fast in Production if `JWT:SecretKey` is weak/missing or the DB
  connection is unset. Access-token lifetime lowered 24h → 60min.
- CORS `AllowAnyOrigin` restricted to a configured allow-list outside Development.
- Hangfire dashboard now requires the admin role outside Development (removed the
  spoofable `Host == localhost` bypass).
- `POST/PUT /stores` now return DTOs (no EF cycle, no `PasswordHash`/`FcmToken` leak).
- Removed the plaintext-password debug print from Flutter `auth_api.signup`.

### Endpoints added / fixed
- Auth: `POST /auth/logout` (revokes refresh token), `POST /auth/update-fcm-token`,
  `POST /auth/reset-password`, `POST /auth/google` (real Google ID-token
  verification), `POST /auth/firebase-verify` (real Firebase ID-token
  verification). `refresh` now rotates via the shared token issuer.
- Users: `GET /users/me` (safe DTO with role/verification/has_store),
  `PUT /users/me/interests`.
- Stores: `GET /stores/me/store`, `/me/following`, `/me/verification`,
  `POST /me/verification/submit`, `GET /me/analytics`; `POST /stores` fixed
  (DTO + role promotion + Arabic slug fallback); `GET /stores` query params now
  bind `per_page`/`lat`/`lng` (distance + page size were silently wrong).

### Flutter contract repairs
- `logOut()` revokes the refresh token via `/auth/logout` before clearing storage.
- After store creation, `refreshFromBackend()` pulls the merchant role promotion
  so router/shell reflect merchant status immediately.

### Verification
- `dotnet build` (net8.0): succeeded, 0 warnings / 0 errors.
- `dotnet test`: 17/17 passed (slug, OTP no-echo, OTP lockout, OTP cooldown,
  OTP consume+verify, signup DTO, users/me authz + safe DTO, store create/dup/
  slug, update-by-non-owner forbidden, interests persist).
- `flutter analyze` on the 4 changed Dart files: 0 errors (pre-existing
  `avoid_print` infos elsewhere untouched; the password-leaking one removed).
- `docker compose config`: parses with env; fails fast without required secrets.

### Not verified in this environment (stated honestly)
- No local Postgres/Redis/Docker run of the API (HTTP integration + live device
  flows deferred to CI/Docker). Controller tests use EF InMemory + fake Redis.
- Google/Firebase verifiers compile and are wired but were not exercised with a
  live provider token (no real token available here) — built, not runtime-verified.

Sprint 1 commit hash: `2c331b5`.

## Phase A — Runtime verification + platform architecture (post product-vision change)
- **Runtime verified Sprint 1 live on Docker** (Postgres+Redis+commerce-api :8080): signup,
  send-otp (no code echo), resend cooldown 429, users/me (+401), create store (201 DTO,
  role→merchant, Arabic slug), duplicate 400, me/store 404, me/analytics 200, list per_page/lat/lng.
- **Fixed** `CloudflareR2StorageService` constructor 500 (lazy S3 client) — commit `28f84a1`.
  This unblocked the whole StoresController; tests remain 17/17.
- The old Sprint 2 (Uploads/Reels) is **superseded** by the new multi-account + capability
  platform vision. Phase A produced `docs/platform/*` (architecture, security, archetypes,
  capabilities, offer/booking model, unified feed, UX specs, data migration, API v2, test
  matrix v2, roadmap, handoff). No schema changes made. Awaiting approval for Phase B.
- Latest safe checkpoint: `28f84a1`.

## Checkpoint B2A — signup-account + IAccountContext + AccountsController
- Signup now creates User + Personal Account + Owner member + LastActiveAccountId atomically
  (transaction; tokens after commit; rollback → SIGNUP_FAILED, no exception leak).
- Shared `AccountProvisioningService` + `UsernameGenerator` (single source of username rules for
  signup AND backfill). `NormalizedUsername` column + Sql populate + unique index (case-insensitive)
  via migration `AddAccountContext` (additive, clone-tested before real DB).
- `IAccountContext` (request-scoped) + `AccountContextResolver` (header → last-active → personal
  fallback; header non-persisting; live membership check) + `[RequireAccountContext]` filter.
- Central `IAccountPermissionResolver` (owner/admin/manager/staff/viewer). Standardized account error
  codes (ACCOUNT_HEADER_INVALID/NOT_FOUND/ACCESS_DENIED/MEMBERSHIP_INACTIVE/SUSPENDED/DELETED/...).
- `AccountsController`: GET /accounts, GET+PUT /accounts/active, POST /accounts, GET /accounts/{id}.
- Verified live on Docker (18-step flow) + DB invariants (0 orphans/dupes) + tests 48/48.
- Legacy still on Store.OwnerId + User.Role (documented in HANDOFF); soft refs kept nullable; FK
  migration deferred to B2B. Latest safe checkpoint: the B2A commit.

## Checkpoint B2B1 — account-scoped business ownership & authorization
- Merchant Store + Product endpoints now authorize by the ACTIVE BUSINESS ACCOUNT
  (`[RequireAccountContext]` + `AccountGuards.RequireBusiness` + `Store.AccountId == ctx.AccountId`),
  not Store.OwnerId/User.Role. Public browsing unchanged. Products return DTOs (fixed raw-entity leak).
- CreateStore attaches Store.AccountId (OwnerId = compat/audit); one store per business account;
  Personal/Creator → 403 BUSINESS_ACCOUNT_REQUIRED. ProductCreateDto.StoreId optional (server-resolved).
- Permissions extended (store.create/delete, reels.*) with B2B1 role mapping; centralized.
- Migration AddStoreAccountForeignKey: FK Store.AccountId→Account (Restrict) + OwnerId index
  unique→non-unique (User↔Store one-to-many; removed unused User.Store nav). Clone-tested; 0 drops.
- Username concurrency: bounded retry on PG 23505 in signup + POST /accounts. Account-creation abuse
  control: rate limit + configurable Accounts:MaxPerUser (default 20).
- Verified live: same-user Personal-vs-Business isolation (403 vs 200/201), foreign-account edit 403,
  OwnerId-alone no longer grants access, public browse 200, restart persistence, FK Restrict. Tests 58/58.
- Remaining legacy (documented): Messages/Orders/Live still on OwnerId/Role (deferred); UsersController
  has_store + MerchantAnalyticsController legacy route = compatibility-only.

## Checkpoint B2B2 — account-scoped buyer commerce & social state
- Buyer state now scoped to the active ACCOUNT (not User): Cart, buyer Orders, Reviews, Follows,
  Saved products/content. Migration AddBuyerAccountScoping (additive): CartItem.AccountId,
  Order.BuyerAccountId + snapshots (BuyerDisplayName/StoreName/OrderItem.ProductName),
  Review.AuthorAccountId, StoreFollow.FollowerAccountId; new AccountSavedProducts/Contents tables;
  cart/follow unique indexes User→Account. Legacy UserId kept as compat/audit. 0 drops. Clone-tested.
- Idempotent buyer-scope backfill → each user's PERSONAL account (never business); order snapshots.
- Controllers [RequireAccountContext]: Cart (cart.view/edit), Orders (orders.view_own buyer /
  orders.view seller via Store.AccountId / purchases.create to buy), Reviews (reviews.create/
  edit_own/delete_own; safe Account author DTO, no email/phone), follow (social.follow, POST toggle +
  DELETE), new SavedController (saved.view/manage). Orders/Reviews now DTO-only.
- Order-history immutability via snapshots; account deletion never cascades orders. Shared-business
  spend policy: checkout/purchases owner/admin only; viewer read-only. verification.view split from submit.
- Verified live: P1/P2/B isolation (cart/follow/save/order), snapshots, cart-clear, 403 cross-account,
  public reads 200, restart persistence. DB invariants 0 missing/dup/orphan. Tests 69/69.

## B2B2 hardening (Part A) — commit c9719f1
Order snapshots (BuyerPhone/Currency/Subtotal/Discount/Tax/DeliveryFee/ProductImageUrl/LineTotal) +
buyer vs merchant DTOs; CheckoutSession (server-authoritative totals, cart fingerprint, idempotent
completion, cross-account denial); AccountSavedContent DB CHECK; idempotent follow PUT/DELETE (POST
toggle deprecated); configurable review settle window (Reviews:MinHoursAfterDelivery).

## Checkpoint B2B3 — messaging, notifications, SignalR account isolation
- Messaging: ConversationParticipant (account-scoped); Conversation/Message gain type/status/
  SenderAccountId. MessagesController [RequireAccountContext] — participation-based access, server-set
  SenderAccountId, safe Account sender DTO, one persistent buyer_store conversation per (buyer,store),
  per-account read state + unread. Permissions messages.view/send/manage/assign/delete_own/moderate.
- Notifications: RecipientAccountId + metadata; NotificationsController (list/unread-count/read/read-all)
  account-scoped; message → notification for the other account (no message text); GET /accounts truthful
  per-account unread_messages/notifications counts.
- SignalR: JWT-over-WebSocket; ChatHub binds one validated active account per connection, joins only
  authorized account/conversation groups, live membership re-validation per method (HubAccountValidator).
- Backfill (idempotent): legacy conversations/messages/notifications → accounts; ambiguous rows reported,
  not guessed. Migration AddMessagingAccountScoping (18 cols + table + 5 indexes, 0 drops). Clone-tested.
- Verified live: full P1/P2/B/Q isolation, notification-to-store-only, independent read state, truthful
  counts, restart persistence, SignalR negotiate auth. DB invariants 0 orphan/dup/missing. Tests 83/83.
  Not scripted: live WebSocket event fan-out (unit-tested validator + verified auth wiring instead).
