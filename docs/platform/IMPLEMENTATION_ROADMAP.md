# Implementation Roadmap

Each phase is independently committed, build-green, tested, and runtime-verified before the
next. HANDOFF_CURRENT_STATE.md is updated after every phase.

## Phase A — Architecture & runtime check ✅ (this deliverable)
- Verified Sprint 1 live on Docker (auth/users/stores). Fixed R2 ctor 500 (`28f84a1`).
- Produced all platform docs. No schema changes. **Stop for approval before Phase B.**

## Phase B — Multi-account foundation (next, after approval)
Order:
1. EnsureCreated → EF migrations baseline (DATA_MIGRATION_PLAN step 0). Verify on throwaway DB.
2. `Account` + `AccountMember` entities + `AddAccounts` migration; `Store.AccountId`,
   `User.LastActiveAccountId` (nullable).
3. Idempotent backfill (personal per user, business per store, no dup).
4. `IAccountContext` + `AccountScopedAttribute` (validates `X-Shoofha-Account-Id`).
5. `AccountsController` + DTOs; active-account persistence.
6. Flutter: account model, `account_api`, account controller, `X-Shoofha-Account-Id` header,
   account switcher + management + create screens; account-scoped provider invalidation.
7. Tests (multi-account rows) + live Docker + physical device.
8. Step 3 constraints (drop OwnerId unique, add AccountId unique) AFTER backfill verified.
Acceptance: one user owns ≥2 accounts; switch without logout; stale data cleared; foreign
account id rejected; active account restored on restart; migration reversible; all tests green.
Commit independently.

## Phase C — Archetypes & capabilities
Archetype on Store; `StoreCapability` table + validation; capability→CTA resolution; adaptive
onboarding foundation; seed existing stores as product_commerce; tests. Commit.

## Phase D — Offer & booking foundations
Listing/VehicleListingDetails; AvailabilityRule/Reservation/TestDriveBooking;
TransportService/TransportBooking; decimal money migration + RowVersion; ownership + concurrency
+ status-transition guards; tests per TEST_MATRIX_V2. Commit per domain.

## Phase E — Unified feed & premium UX
FeedItemDto contract; wrap existing reels as product_reel; per-content-type cards + correct CTAs;
no fake/cart-on-noncart actions; feed pagination; tests. Commit.

## Phase F — Production hardening
Security tests (all ACCOUNT_SECURITY_MODEL rows), account-scoped notifications/messages,
performance profiling, media caching, a11y pass, integration + device tests, migration safety
review, docs. Commit.

## Cross-cutting (carried from the migration audit, still owed)
Real OTP sender; Firebase key rotation; Firestore chat decision; payments unification;
reels feed via .NET. Folded into the relevant phases (chat/notifications → F, payments → D
for paid bookings + existing orders).

## Risk-ordered principles
- No destructive migration without backup + prominent report.
- Never claim a feature works before build + test + runtime verification.
- Keep build green at every checkpoint; commit small; update handoff frequently.
