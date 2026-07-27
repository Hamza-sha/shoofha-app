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
| Firebase rules | `npm ci && npm test` (emulator) | **PASS** — 53/53 |
| .NET build | `dotnet build` (net8.0) | **PASS** — 0 errors |
| .NET tests | `dotnet test` | **PASS** — 372/373; the one failure is infrastructure, see §5 |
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
| B7 | Upload rate limiting restored | **PASS** | Dedicated `upload` fixed-window policy (20/min per account) **plus** a concurrency limiter (3 in flight per account) chained into the global limiter. The Python route had only a request rate; the concurrency bound is new |
| B8 | Group B manual QA signed off | **PENDING** | `CANDIDATE_APP_GROUP_B_CHECKLIST.md` |
| B9 | SignalR/PostgreSQL test passes in an environment with a database | **PENDING** | See §5 |
| B10 | **Migration `AddPaymentIntegrityAndRefundTracking` applied** | **PENDING — DEPLOYMENT** | Generated locally on 2026-07-27 and **never applied to any database**. Additive only: 2 tables, 2 `Orders` columns with defaults, 1 index. Must run before the code that reads them |
| B11 | **EXIF/GPS stripping on public images** | **BLOCKED** | Uploaded images are stored **byte-for-byte**, so a photo's embedded GPS coordinates and device identifiers are published with it. Server-side re-encode is not implemented. **Upload must not be described as production-ready while this is open** |
| B12 | **Partial-refund restock policy** | **BLOCKED — OWNER** | A partial refund does not say which line items came back. Inferring that from an amount would corrupt inventory, so stock is deliberately **not** restored on partial refunds. Needs an owner policy decision |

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

### Already satisfied — corrected 2026-07-27

The previous version of this list claimed idempotency and webhook dedup as
satisfied. Both claims were wrong at the time and are restated here against what
now exists:

| Item | Previous claim | Correction |
| --- | --- | --- |
| Idempotency | "idempotency key" — **PASS** | The key was `order_intent_{orderId}`, derived from a row created in the same request, so a client retry produced a **different** key. It deduplicated our own internal retries, not the client double-submit. **Now** request-level: `Idempotency-Key` bound to account + payload hash, persisted, checked before any state is created. |
| Webhook dedup | "webhook dedup" — **PASS** | Backed by **Redis only**, making a cache the source of truth for whether money had been applied. An eviction, flush, restart or unshared instance turned "already processed" into "never seen". **Now** claimed in PostgreSQL under a unique key on the Stripe event id, inside the request transaction; Redis is an optional cache. **Requires migration B10.** |
| Refund handling | not listed | `charge.refunded` marked **every** refund as full with `IsPaid=false`, including partials. **Now** partial and full are distinguished and the refunded minor units persisted. |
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
`UseHangfireDashboard` (`Program.cs:324`) forces Hangfire's PostgreSQL storage
(`Program.cs:114`) to open a real connection. The test never reaches a SignalR
assertion. Reproducible on any machine without PostgreSQL; identical at baseline
and after every change on this branch.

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
