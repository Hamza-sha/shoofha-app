# Data Migration Plan

**Non-negotiable:** do not reset/destroy the existing database (3 users + full schema + any
dev data live in the `postgres_data` volume). All changes additive and staged; no column is
dropped until data is migrated and compatibility verified.

## Step 0 — Convert EnsureCreated → EF migrations (prerequisite)
The DB was created by `EnsureCreated()`, so there is **no `__EFMigrationsHistory`**. Mixing
`EnsureCreated` with migrations fails. Procedure:
1. Generate an **initial baseline migration** from the CURRENT model:
   `dotnet ef migrations add InitialBaseline`.
2. On the existing populated DB, DO NOT run `Up()` (tables already exist). Instead mark it
   applied: `dotnet ef migrations add`… then `INSERT` the baseline row into
   `__EFMigrationsHistory` (or `migrations bundle` with `--no-build` after scripting only the
   delta). Documented command sequence lives in this file's "Runbook" section.
3. Replace `context.Database.EnsureCreated()` in `Program.cs` with
   `context.Database.Migrate()`.
4. Verify: app boots, `__EFMigrationsHistory` has baseline, no schema diff
   (`dotnet ef migrations has-pending-model-changes` → none).
5. On a FRESH DB, `Migrate()` builds everything from the baseline — verified in a throwaway
   Postgres container before touching the real volume.

## Step 1 — Additive account schema (migration `AddAccounts`)
- Create `Accounts`, `AccountMembers` tables (indexes per architecture doc).
- Add nullable `Stores.AccountId` (FK), `Users.LastActiveAccountId` (FK, nullable).
- No drops. Reversible `Down()`.

## Step 2 — Backfill (idempotent data migration; SQL or a one-shot hosted service)
- For each `User` with no personal account: create `Account(type=personal, username=<derived
  unique handle>, display_name=User.Name, avatar=User.AvatarUrl)` + `AccountMember(owner,
  active)`. Set `User.LastActiveAccountId` to it.
- For each `Store`: create `Account(type=business, display_name=Store.Name, username=<slug-
  derived unique>)`, add the store's `OwnerId` user as `AccountMember(owner, active)`, set
  `Store.AccountId`. **Do not duplicate stores.** Idempotent: skip stores that already have
  `AccountId`.
- Username collisions resolved with numeric suffixes; all handles unique.

## Step 3 — Enforce new invariants (migration `StoreAccountConstraints`, AFTER backfill verified)
- Make `Stores.AccountId` non-nullable.
- **Drop `UNIQUE(Stores.OwnerId)`**; add `UNIQUE(Stores.AccountId)`.
- Keep `Stores.OwnerId` column (now "created_by"); do not drop yet.

## Step 4 — Capabilities & offers (Phases C/D, additive migrations)
- `StoreCapability`; seed each existing store from its archetype defaults (product stores →
  catalog_sales/cart_checkout/... ). Existing stores default to `product_commerce` archetype
  to preserve today's behavior.
- `Listing`, `VehicleListingDetails`, `AvailabilityRule`, `Reservation`, `TestDriveBooking`,
  `TransportService`, `TransportBooking`.
- Money columns: migrate `Order.Total`, `Product.Price/DiscountPrice`, etc. from `double`
  → `decimal(18,2)` (widening, safe) in a dedicated migration; add `RowVersion` to
  `Product` and booking tables.

## Safety
- Every migration reviewed for a working `Down()`; destructive ones (Step 3 index drop)
  flagged prominently and run only after Step 2 verification on a copy.
- Backups: `pg_dump` before Steps 1–3 (documented), stored outside the repo.
- Rollback: `dotnet ef database update <previous>` per stage; app pinned to matching commit.

## Runbook (commands, filled in when executed)
```
# baseline
dotnet ef migrations add InitialBaseline -p shoofha-dotnet -s shoofha-dotnet
# mark applied on existing DB (script-only), then:
# switch Program.cs to Migrate(); redeploy
# additive:
dotnet ef migrations add AddAccounts
dotnet ef database update
# backfill runs as a guarded hosted service or SQL script (idempotent)
```
