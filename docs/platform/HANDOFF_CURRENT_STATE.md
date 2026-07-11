# HANDOFF — Current State (Checkpoint B1 complete)

_Last updated: 2026-07-11. Keep this file current after every milestone._

## Branch & commits
- Branch: `claude/dotnet-production-migration`
- **Checkpoint B1 commit: `5936c03`** — current HEAD / latest safe checkpoint (build-green, DB migrated + backfilled, tests 22/22). (Hash line recorded in a tiny follow-up commit.)
- Checkpoint B0 (EF migrations baseline): `7026cfa` (+ `537b236` handoff)
- Sprint 1 runtime fix (R2 lazy init): `28f84a1` · Sprint 1 foundation: `2c331b5`
- Phase A docs: `df8d78f` · Snapshot of original user work: `7fc4704` · Base master: `4f475b7`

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
- `20260711171408_InitialBaseline` — baseline matching the pre-existing .NET schema (recorded, not
  re-run, on the existing DB).
- `20260711174432_AddAccounts` — additive: Accounts, AccountMembers, Store.AccountId,
  User.LastActiveAccountId. Applied to the real DB. Next migration: B2/B3 as needed.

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

## EXACT next task — Checkpoint B2 (after approval)
1. `IAccountContext` + `AccountScopedAttribute` validating `X-Shoofha-Account-Id` against active
   membership (403 on spoof/non-member). 2. Wire personal-account creation into signup (close the
   B1 boundary above). 3. `AccountsController` (list/active/create/get/update/members) + DTOs +
   permission matrix (owner/admin/manager/staff/viewer). 4. Persist `LastActiveAccountId` via
   `PUT /accounts/active`. 5. Security + isolation tests (foreign account id rejected, cross-account
   read blocked, revoked membership, role gates). 6. Commit + report. Do NOT start B3/B4 or AI work.
Acceptance (B2): account switch without logout; foreign/spoofed account id → 403; every new signup
gets a personal account; role permissions enforced server-side; isolation tests pass; 22 tests green.

## Safe rollback
- Code: `git reset --hard <B0 commit>` (build-green, DB already migrated) or `2c331b5` (Sprint 1).
  Snapshot `7fc4704` restores all original uncommitted user work.
- DB: `pg_restore` the pre-migration backup (path above) into a fresh DB. To undo ONLY the
  migration-history init on the real DB: `DELETE FROM "__EFMigrationsHistory" WHERE "MigrationId"='20260711171408_InitialBaseline';`
  and revert Program.cs to `EnsureCreated()` — non-destructive to data either way.
- Backup file retained in the session scratchpad `db_backups/` (outside the repo, not committed).
