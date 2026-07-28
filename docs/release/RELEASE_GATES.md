# Release gates

* **Date:** 2026-07-26
* **Current verdict:** **NOT RELEASABLE** to the public. Releasable to internal
  QA (Group B) once a storage destination is configured.

---

## 1. How to read this

A gate is **BLOCKING** if shipping without it would expose users to a security
issue, take money incorrectly, or present a broken flow as working.

A gate is **NON-BLOCKING** if it is a known limitation with correct,
user-visible containment.

CI (`.github/workflows/validate.yml`) enforces the mechanical gates
automatically. It **never deploys**.

---

## 2. Automated gates (CI-enforced)

| Gate | Command | Current |
| --- | --- | --- |
| Flutter static analysis | `flutter analyze --fatal-warnings` | **PASS** — 13 issues, all `info`, 0 warnings, 0 errors |
| Flutter tests | `flutter test` | **PASS** — 75/75 |
| Flutter security suite | `flutter test test/security/` | **PASS** — 42/42 |
| Firebase rules | `npm ci && npm test` (emulator) | **PASS** — 53/53, executed against live emulators on 2026-07-27 (26 Firestore + 27 Storage). Rules files themselves are unchanged by this pass |
| .NET build | `dotnet build` (net8.0) | **PASS** — 0 errors |
| .NET tests | `dotnet test` | **PASS** — 458/459 (2026-07-27); the one failure is infrastructure, see §5 |
| No tracked credential files | CI | **PASS** |
| No credential in git history | CI | **PASS** |
| No secret literals in source | CI | **PASS** |
| No placeholder secret used as config | CI | **PASS** |
| No `signInAnonymously` in `lib/` | CI | **PASS** |
| No password mirroring in `lib/` | CI | **PASS** |
| Firestore rules still fail closed | CI | **PASS** |
| Storage rules still fail closed | CI | **PASS** |
| Card payments gated off, COD on | CI | **PASS** |
| App Check defaults inert | CI | **PASS** |
| Working tree clean after build | CI | **PASS** |

All 16 security/invariant checks were additionally executed locally against this
repository, not merely authored.

---

## 3. BLOCKING gates for a public release

| # | Gate | Status | Owner action |
| --- | --- | --- | --- |
| B1 | A storage destination is configured for uploads | **BLOCKED** | Choose R2 or Firebase Storage — `UPLOAD_SECURITY_REPORT.md` §3 |
| B2 | Private storage exists for KYC documents | **BLOCKED** | Provision a private bucket/prefix. Until then, store verification is correctly refused |
| B3 | Service-account key rotated (or its need eliminated) | **BLOCKED** | `FIREBASE_SERVICE_ACCOUNT_ROTATION.md` |
| B4 | Anonymous provider disabled **after** a client rollout | **BLOCKED** | `ANONYMOUS_PROVIDER_DISABLE_RUNBOOK.md` |
| B5 | Push notifications actually work, or the feature is removed from the UI | **BLOCKED** | .NET FCM: **fake success logging removed; real push delivery remains unimplemented and unconnected.** The interface now returns a typed `PushResult` so a future caller cannot assume delivery, but there is no credential provider and **no caller** |
| B6 | Money columns are `decimal`, not `double` | **BLOCKED** | Needs an EF migration against a real database. `Order.RefundedMinorUnits` (added 2026-07-27) is exact integer minor units and does **not** add to this debt |
| B7 | Upload rate limiting restored | **PASS** | Dedicated `upload` fixed-window policy (20/min), a concurrency limiter (3 in flight) chained into the global limiter, and a separate `upload-delete` policy (30/min). **CORRECTED 2026-07-27:** this row said "per account". It was not — the partition key was `User.Identity.Name`, i.e. the user's **display name**, so two users with the same name shared a bucket and a missing claim collapsed everyone into one. It is now per authenticated user identity (`ClaimTypes.NameIdentifier`), falling back to IP and then to the connection id, never to a shared constant. Not *per account*: the limiter runs before MVC, where the only account identifier available is an unvalidated client header |
| B8 | Group B manual QA signed off | **PENDING** | `CANDIDATE_APP_GROUP_B_CHECKLIST.md` |
| B9 | SignalR/PostgreSQL test passes in an environment with a database | **PENDING** | See §5 |
| B10 | **Migration `AddPaymentIntegrityAndRefundTracking` applied** | **PENDING — DEPLOYMENT** | Generated locally on 2026-07-27 and **never applied to any database**. Additive only: 2 tables, 2 `Orders` columns with defaults, 1 index. Must run before the code that reads them |
| B11 | **EXIF/GPS stripping on public images** | **BLOCKED** | Uploaded images are stored **byte-for-byte**, so a photo's embedded GPS coordinates and device identifiers are published with it. Server-side re-encode is not implemented. **Upload must not be described as production-ready while this is open** |
| B12 | **Partial-refund restock policy** | **BLOCKED — OWNER** | A partial refund does not say which line items came back. Inferring that from an amount would corrupt inventory, so stock is deliberately **not** restored on partial refunds. Needs an owner policy decision |
| B13 | **Migrations `ReshapeIdempotencyRecordForClaims` and `AddWebhookClaimToken` applied** | **PENDING — DEPLOYMENT** | Generated locally on 2026-07-27 and **never applied to any database**. The idempotency one is additive plus two columns relaxed to nullable, and backfills existing rows as completed. The webhook one adds a claim token and randomises it per row; it deliberately does **not** backfill `CompletedAt`, because a null there is precisely the lost-event case being fixed |
| B14 | **Migration `AddUploadReferences` applied** | **PENDING — DEPLOYMENT** | Adds one table. Until it runs, review video URLs cannot be validated — and because validation is fail-closed, **every** `video_url` would be refused. Must run before the code that reads it |
| B15 | **Relational behaviour confirmed on PostgreSQL** | **PENDING** | The idempotency claim race, the webhook claim race, the concurrency-token reacquisition and the transaction rollback are all proven against **SQLite** in the test suite, because no PostgreSQL instance and no container runtime exist in this environment (Docker is not running). The constructs are ordinary SQL, but "proven on SQLite" is not "proven on the deployment target" |
| B16 | **Replacing a review video after the review exists** | **OPEN — PRODUCT** | The upload endpoint refuses `review_video` once a review already exists for that store+product. Now that the review paths accept only recorded uploads, a buyer cannot upload a **new** video for a review they already wrote — only re-attach one uploaded beforehand. Loosening the upload gate would reopen the storage-abuse vector it closed, so this needs a product decision rather than a quiet relaxation |

---

## 4. Card payment gates — ALL must pass before enabling

`FeatureGates.electronicPaymentsEnabled` **must remain `false`** until every one
is satisfied. See `PAYMENT_READINESS_REPORT.md`.

| # | Gate | Status |
| --- | --- | --- |
| P1 | `/orders/create-payment-intent` contract resolved | **BLOCKED** |
| P2 | Stripe account confirmed able to present **JOD** | **BLOCKED — OWNER** |
| P3 | Total-rounding policy for the multiple-of-10-fils rule | **BLOCKED — PRODUCT** |
| P4 | Owner supplies **test-mode** keys + webhook secret | **BLOCKED — OWNER** |
| P5 | Backend integration tests pass in Stripe test mode | **BLOCKED** on P4 |
| P6 | Webhook tests pass with real signatures | **BLOCKED** on P4 |
| P7 | Flutter payment tests pass | **BLOCKED** on P4 |
| P8 | Money columns migrated to `decimal` | **BLOCKED** (= B6) |
| P9 | Refund/cancellation endpoint implemented | **BLOCKED** | inbound `charge.refunded` is handled; nothing can **initiate** a refund |
| P10 | Owner explicitly approves enabling the gate | **BLOCKED — OWNER** |
| P11 | **Inventory restoration verified end-to-end** | **BLOCKED** | mechanism implemented and unit-tested, but never exercised against a real payment lifecycle (depends on P4) |
| P12 | **Partial-refund restock policy decided** | **BLOCKED — OWNER** | = B12 |
| P13 | **Migration B10 applied to the target database** | **PENDING — DEPLOYMENT** | dedup and refund tracking do not exist until it runs |
| P14 | **`Product.Stock` concurrency control** | **BLOCKED** | Before electronic payments are enabled, `Product.Stock` must have either a PostgreSQL row-level locking strategy (`SELECT ... FOR UPDATE`) or an EF concurrency token / row version, so two concurrent terminal payment events for the same order (e.g. a payment-failure webhook racing a cancellation) cannot each read the same stock value and restore inventory twice. `Order.StockRestoredAt` makes restoration idempotent per order but is itself read-then-written, so it does not close the concurrent-read window on its own. CLAUDE.md already mandates a stock concurrency token. Added 2026-07-28 |
| P15 | **Idempotency claim lease exceeds payment-operation time** | **BLOCKED — OWNER** | Before electronic payments are enabled, `Idempotency:ClaimLeaseSeconds` must exceed the maximum downstream payment-operation timeout. The current default lease is **60 seconds** (`IdempotencyOptions.DefaultClaimLease`) while a Stripe call has no explicit timeout override (readiness row 19) and may run longer — a claim expiring mid-operation lets a retry reacquire the key and execute the payment action a second time. Require an owner-approved value such as **120–180 seconds**, or a shorter enforced Stripe timeout that keeps the lease strictly the larger bound. Added 2026-07-28 |

**Classification of P14 and P15:** neither is a merge blocker while
`electronicPaymentsEnabled` remains `false` — COD does not exercise these paths
at payment-event concurrency. Both are **mandatory blockers before electronic
payment activation**, like every other gate in this table.

### Already satisfied — corrected 2026-07-27

The previous version of this list claimed idempotency and webhook dedup as
satisfied. Both claims were wrong at the time and are restated here against what
now exists:

| Item | Previous claim | Correction |
| --- | --- | --- |
| Idempotency | "idempotency key" — **PASS**, then "request-level, persisted" — **also premature** | Two corrections. (1) The original key was `order_intent_{orderId}`, derived from a row created in the same request, so a client retry produced a **different** key — it deduplicated our own internal retries, not the client double-submit. (2) The replacement was declared fixed while it still failed in the real pipeline: the hash was computed in an MVC **action filter**, which runs after model binding has drained the body, so `EnableBuffering()` captured nothing and every request hashed an **empty body** — two different orders under one key replayed each other's response. It also ran the action **before** creating the record, so two simultaneous requests both executed. **Now** middleware placed before `MapControllers`, hashing the real body; and an `in_progress` claim inserted under the unique index **before** the action runs. Proven by real-HTTP TestServer tests and relational concurrency tests. |
| Webhook dedup | "webhook dedup" — **PASS**, then "PostgreSQL claim" — **also premature** | Two corrections. (1) It was backed by **Redis only**, making a cache the source of truth for whether money had been applied. (2) The PostgreSQL replacement treated the mere **existence** of a claim row as "processed", but the row is written *before* processing — so a process that died mid-event left a tombstone that made every Stripe retry look like a duplicate, and the event was lost permanently and silently. **Now** completed / actively-claimed / stale are three distinct states, bounded by a lease on `ClaimedAt`, with atomic reacquisition under a concurrency token. **Requires migrations B10, B13, B14.** |
| Refund handling | not listed | `charge.refunded` marked **every** refund as full with `IsPaid=false`, including partials. The first fix then set `IsPaid = true` for partials — which overshoots: a partial refund is not evidence an order was ever paid, so a COD or never-settled order would be promoted. **Now** partial and full are distinguished, refunded minor units are persisted, and `IsPaid` is left exactly as it was on a partial. |
| Inventory | not listed | Stock decremented at order creation was **never restored**. **Now** restored on payment failure, cancellation and full refund, idempotently. Partial refund is gate B12. |

Genuinely satisfied: correct currency and minor units, server-side amounts,
webhook signature verification (now including a missing-signature header, which
previously produced an unhandled 500), no placeholder secrets, webhook amount
verification, consistent payment vocabulary, transaction rollback, no fake
success, no client-generated order ids, Arabic errors.

---

## 5. The one failing .NET test — classified

`SignalREndToEndTests.SignalR_Client_HubConnection_Protocol_Negotiation_Test`

```
Npgsql.NpgsqlException : Failed to connect to 127.0.0.1:5432
```

**Classification: missing infrastructure. NOT a code regression.**

It fails while `WebApplicationFactory` is still starting the host, because
`UseHangfireDashboard` (`Program.cs:377`) forces Hangfire's PostgreSQL storage
(`Program.cs:138`) to open a real connection. The test never reaches a SignalR
assertion. Reproducible on any machine without PostgreSQL; identical at baseline
and after every change on this branch — re-confirmed 2026-07-27 with the same
`Npgsql … Connect` stack, so it remains classified as infrastructure rather than
regression.

CI excludes it by filter rather than reporting a red build, and B9 tracks running
it where a database exists.

---

## 6. NON-BLOCKING — contained, with correct UX

| Feature | Containment | User sees |
| --- | --- | --- |
| Chat / messages | Firestore rules deny; `firebaseChatEnabled = false`; no request issued | Arabic "unavailable" state |
| Card payments | Gate closed; exception thrown before any network call | Option visibly unavailable |
| KYC upload | Server refuses with 503 | Arabic explanation |
| Direct Firebase Storage writes | `storage.rules` deny; gate closed | No user-facing path |
| Firestore notifications | Rules deny; client never reads them | Notifications come from the .NET API |

Each is paired with a **server- or rules-side denial**, so a client that ignored
its gate would still be refused.

---

## 7. Release decision matrix

| Audience | Verdict | Conditions |
| --- | --- | --- |
| **Internal QA (Group B)** | **GO**, once B1 is configured | Automated gates green; testers use the checklist; contained features expected unavailable |
| **Closed beta** | **NO-GO** | Needs B1–B5, B7 and B8 |
| **Public release** | **NO-GO** | Needs all of §3 |
| **Public release with card payments** | **NO-GO** | Needs §3 **and** all of §4 |

---

## 8. Recommended order (dependency-ordered)

1. **Decide the storage destination** (B1) — unblocks all upload verification.
2. **Provision private storage** (B2) — unblocks KYC.
3. **Port upload rate limiting** (B7) — small, self-contained.
4. **Decide the chat architecture** (`CHAT_IDENTITY_ADR.md`) — largest remaining
   feature decision; blocks nothing else.
5. **Rotate or eliminate the service-account key** (B3) — check first whether the
   Python Firebase Admin usage can be retired entirely.
6. **Build the candidate app; run Group B QA** (B8).
7. **Disable the Anonymous provider** (B4) — only after step 6.
8. **Migrate money to `decimal`** (B6) — needs a database.
9. **Resolve push notifications** (B5).
10. **Payment work** (§4) — last, and only with owner test credentials.

---

## 9. Standing prohibitions

* CI must never gain a deploy step.
* `electronicPaymentsEnabled` must not be flipped without every §4 gate.
* Firestore/Storage deny rules must not be weakened to make a UI work.
* No placeholder secret may ever be presented as working configuration.
* No feature may report success it did not perform.
