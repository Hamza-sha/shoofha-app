# HANDOFF — Current State (Checkpoint B0 complete)

_Last updated: 2026-07-11. Keep this file current after every milestone._

## Branch & commits (CORRECTED)
- Branch: `claude/dotnet-production-migration`
- **Actual HEAD before B0 commit: `df8d78f`** (Phase A docs). The Phase A report
  mis-stated HEAD as `28f84a1`; `df8d78f` was committed after it and is the real Phase A tip.
- **Checkpoint B0 commit: `7026cfa`** ← current HEAD / latest safe checkpoint (build-green,
  DB migrated, tests 17/17). (This doc's own hash line was updated in a tiny follow-up commit.)
- Sprint 1 runtime fix (R2 lazy init): `28f84a1`
- Sprint 1 foundation: `2c331b5`
- Pre-migration snapshot of all prior user work: `7fc4704`
- Base master: `4f475b7`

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
- `20260711171408_InitialBaseline` — baseline matching the existing .NET schema. Applied to
  fresh DBs via `Migrate()`; recorded (not re-run) on the existing DB. Next: `AddAccounts` (B1).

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

## EXACT next task — Checkpoint B1
1. Add `Account`, `AccountMember` entities (see MULTI_ACCOUNT_ARCHITECTURE) + `Store.AccountId`
   (nullable), `User.LastActiveAccountId` (nullable). 2. `dotnet ef migrations add AddAccounts`
   (additive only — inspect for 0 drops). 3. Idempotent backfill: Personal Owner account per
   User; Business account per Store (Owner member, set `Store.AccountId`), no duplicates.
   4. Verify on clone before real DB; verify row counts + no data loss. 5. Tests + commit + report.
Acceptance (B1): every User has a Personal Owner account; every Store linked to one Business
account (no dup); `Store.AccountId` populated; migration reversible; 17 tests still green;
backfill idempotent (re-run = no-op).

## Safe rollback
- Code: `git reset --hard <B0 commit>` (build-green, DB already migrated) or `2c331b5` (Sprint 1).
  Snapshot `7fc4704` restores all original uncommitted user work.
- DB: `pg_restore` the pre-migration backup (path above) into a fresh DB. To undo ONLY the
  migration-history init on the real DB: `DELETE FROM "__EFMigrationsHistory" WHERE "MigrationId"='20260711171408_InitialBaseline';`
  and revert Program.cs to `EnsureCreated()` — non-destructive to data either way.
- Backup file retained in the session scratchpad `db_backups/` (outside the repo, not committed).
