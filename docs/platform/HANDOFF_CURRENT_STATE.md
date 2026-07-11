# HANDOFF — Current State (Phase A complete, awaiting approval for Phase B)

_Last updated: 2026-07-11. Keep this file current after every milestone._

## Branch & commits
- Branch: `claude/dotnet-production-migration`
- Safe rollback point (Sprint 1): `2c331b5`
- Sprint 1 runtime fix (R2 lazy init): `28f84a1`  ← **current HEAD / latest safe checkpoint**
- Pre-migration snapshot of all prior user work: `7fc4704`
- Base master: `4f475b7`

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
- None yet. **The DB still uses `EnsureCreated()` — there is no EF migrations
  history.** Phase B step 0 must generate a baseline migration (see DATA_MIGRATION_PLAN).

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

## EXACT next task (Phase B, after approval)
1. Convert DB to EF migrations with a baseline that matches current schema
   (do NOT drop tables). 2. Add `Account`, `AccountMember` entities + additive
   migration. 3. Add `Store.AccountId`, `User.LastActiveAccountId` (nullable).
   4. Backfill Personal Account per User (Owner) and Business Account per Store
   (Owner, link Store.AccountId). 5. `IAccountContext` + `X-Shoofha-Account-Id`
   validation. 6. `/accounts` API. 7. Flutter account model + switcher.
Acceptance: one User owns ≥2 Accounts; switch without logout; stale data cleared;
spoofed/unauthorized account id rejected; active account restored on restart;
migration reversible; 17 existing tests still pass + new account tests pass.

## Safe rollback
`git reset --hard 28f84a1` (current HEAD) or `git reset --hard 2c331b5` (Sprint 1
pre-runtime-fix). Snapshot `7fc4704` restores all original uncommitted user work.
