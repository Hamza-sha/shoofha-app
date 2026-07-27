# Phase 2 — adversarial review remediation plan

* **Branch:** `phase2/identity-api-parity-release-readiness`
* **Starting HEAD:** `41bcb003a7ec6028a7c5debdae4ec9bcd831daa2`
* **Independent review verdict being answered:** REQUEST CHANGES
* **Constraint set for this pass:** no push, no PR, no deploy, no Firebase Console
  change, no Anonymous-provider change, no rules change, no user deletion, no
  token revocation, card payments stay disabled, COD preserved.

This plan is written **before** any code change so that each review finding has a
declared disposition that can be checked against the commits that follow.

---

## Disposition legend

| Code | Meaning |
| --- | --- |
| **FIX NOW** | Corrected in this pass, with tests. |
| **BLOCKED** | Cannot be completed safely here; recorded as BLOCKED (not PASS) and added to a release gate. |
| **DEFER + GATE** | Deliberately not done now; an explicit release gate blocks the dependent feature. |

---

## 1. Merge-blocking findings

| # | Finding | Disposition | Where |
| --- | --- | --- | --- |
| M1.1 | `review_video` requires neither business nor store ownership and is not tied to a delivered order | **FIX NOW** | `UploadController` — new `RequiresDeliveredOrder` purpose rule + `EnsureDeliveredOrderAsync` |
| M1.2 | Client-supplied `account_id` / `store_id` / `product_id` / `order_id` trusted | **FIX NOW** | every identifier re-resolved from PostgreSQL against `_ctx.AccountId`; the account segment of the object key stays server-generated |
| M1.3 | No dedicated upload rate-limit policy | **FIX NOW** | named `upload` fixed-window policy. **CORRECTION 2026-07-27:** "partitioned per account" was wrong — it partitioned on the user's **display name**. Now partitioned on `ClaimTypes.NameIdentifier` |
| M1.4 | No upload concurrency limit | **FIX NOW** | chained concurrency limiter on upload paths in `Program.cs` |
| M1.5 | Whole 50 MB video buffered into `MemoryStream` | **FIX NOW** | seekable `IFormFile` stream passed straight through; non-seekable input spools to a bounded `DeleteOnClose` temp file, never to memory |
| M1.6 | `CancellationToken` not threaded through DB/storage | **FIX NOW** | all ownership queries and storage calls take the request token |
| M1.7 | Review-video authorization tests missing | **FIX NOW** | `ReviewVideoAuthorizationTests`. **INCOMPLETE — see the second review:** those tests covered the UPLOAD endpoint only. Nothing checked what could be stored in `Review.VideoUrl`, which was the field the authorization was protecting. Closed by `ReviewVideoBindingTests` |
| M2.1 | `charge.refunded` marks every order fully refunded and `IsPaid=false`, including partial refunds | **FIX NOW** | `HandleRefundedAsync` reads `Amount` / `AmountRefunded` / `Refunded`; partial → `partially_refunded`, `IsPaid` stays true |
| M2.2 | Refunded amount not persisted | **FIX NOW** | `Order.RefundedMinorUnits` (+ EF migration, **not** applied to any live database) |
| M2.3 | Repeated / out-of-order refund events | **FIX NOW** | monotonic `RefundedMinorUnits`; a full refund is never downgraded back to partial |
| M2.4 | Refund tests missing | **FIX NOW** | **CORRECTION 2026-07-27:** no class named `RefundHandlingTests` was ever created. Refund coverage lives in `StripeWebhookTests` (19 tests) and `StripeWebhookClaimRecoveryTests` (18) |

**Money-type note.** `Order.Total` remains `double` in this pass. Converting the
whole money surface to `decimal` is a separate, larger migration already recorded
as blocker #23 in the payment readiness report. The **new** monetary field added
here (`RefundedMinorUnits`) is an exact integer of minor units, so it introduces
no new floating-point money. This is called out rather than silently narrowed.

---

## 2. Payment release gates

| # | Finding | Disposition | Note |
| --- | --- | --- | --- |
| P1 | Webhook dedup is Redis-only (not source of truth) | **FIX NOW** | `ProcessedWebhookEvents` table, unique index on the Stripe event id; Redis demoted to an optional fast-path cache. **THIS DISPOSITION WAS PREMATURE — see the second review.** The mere existence of a claim row was treated as "processed", but the row is written *before* processing, so a crashed delivery left a tombstone that suppressed every Stripe retry forever. Corrected in the follow-up pass |
| P2 | No `StripeWebhookController` tests | **FIX NOW** | **CORRECTION 2026-07-27:** no class named `StripeWebhookDedupTests` was ever created. The real classes are `StripeWebhookTests` and `StripeWebhookClaimRecoveryTests` |
| P3 | HTTP idempotency derived from a newly created Order ID | **FIX NOW** | `Idempotency-Key` header accepted, bound to account + payload hash, persisted in `IdempotencyRecords`. **THIS DISPOSITION WAS PREMATURE — see the second review.** The hash ran in an MVC action filter, i.e. after model binding had drained the body, so on a real request it hashed an **empty body**; and the action executed **before** the record was created, so two simultaneous requests both ran. Both are corrected in the follow-up pass |
| P4 | Inventory not restored on payment failure / cancellation / refund | **FIX NOW (mechanism) + DEFER (policy)** | `StockCompensation` service, transactional and idempotent via `Order.StockRestoredAt`. Applied on payment failure and on **full** refund. **Partial-refund restock is a business policy the owner has not set — it stays a release gate.** |
| P5 | Card payments | **UNCHANGED — remain disabled** | `electronicPaymentsEnabled = false` |
| P6 | End-to-end Stripe verification | **BLOCKED — OWNER** | needs owner test-mode keys; cannot be self-supplied |

---

## 3. Notification truthfulness

| # | Finding | Disposition |
| --- | --- | --- |
| N1 | `SendPushNotificationAsync` returns `Task`, so a caller cannot detect non-delivery | **FIX NOW** — returns typed `PushResult` |
| N2 | Returning normally after a non-send implies success | **FIX NOW** — every non-send path returns a failure-valued `PushResult` |
| N3 | Static Google OAuth access token in configuration | **FIX NOW** — the static-token path is removed; the service refuses to send and returns `NotConfigured` |
| N4 | Credential strategy undocumented | **FIX NOW** — documented (workload identity / minted short-lived token, no key in git) |
| N5 | Feature status | **BLOCKED** — stays UNIMPLEMENTED; there is still no real provider and no caller |
| N6 | Unit tests | **FIX NOW** — `PushDeliveryTests` |
| N7 | Real credentials | **NOT REQUESTED, NOT CREATED** |

---

## 4. Medium corrections

| # | Finding | Disposition |
| --- | --- | --- |
| C1 | `CancellationToken` throughout upload | **FIX NOW** |
| C2 | App Check exemption prefix matching (`/auth` exempting `/authx`) | **FIX NOW** — segment-safe matching |
| C3 | Unknown `kid` does not trigger a JWKS refresh | **FIX NOW** — rate-limited forced refresh |
| C4 | Unsafe cache state reads in the key provider | **FIX NOW** — key set and timestamp read as one immutable snapshot |
| C5 | `alg:none` / HS256 confusion tests missing | **FIX NOW** |
| C6 | App Check must stay off | **UNCHANGED** — `Enabled=false`, `Enforce=false` |
| C7 | Dead allowlist sets in `UploadContentInspector` | **FIX NOW** — `DetectFormat` now derives from them; tests assert effective behaviour |
| C8 | No integration test proving upload 401 for unauthenticated callers | **FIX NOW** |
| C9 | Flutter multipart upload has no timeout | **FIX NOW** |
| C10 | Non-standard status 499 | **FIX NOW** — replaced with 400 `UPLOAD_CANCELLED` (documented) |
| C11 | Raw exception text in `OrdersController` payment path | **FIX NOW** — structured logger, exception type only, never returned to the client |
| C12 | EXIF/GPS stripping | **DEFER + GATE** — no server-side re-encode in this pass; upload is **not** claimed production-ready and a release gate is added |

---

## 5. Documentation corrections

All of these are **FIX NOW**:

1. F-8 restated as "fake success logging removed; real push delivery remains
   unimplemented and unconnected".
2. Payment readiness: idempotency and webhook dedup restated against what now
   exists; partial refunds represented accurately; inventory restoration promoted
   to a release gate.
3. The non-existent .NET `FeatureGates` reference replaced with the real .NET
   configuration switch it should have named.
4. Stale Flutter comments claiming `usd` is hardcoded and the card/stripe
   mismatch is unfixed — corrected, because the code no longer has those defects.
5. Test count recalculated from the actual run, not carried forward.
6. Upload report: no claim of `CancellationToken` throughout, no rollback-cleanup
   claim where objects can be orphaned, no replace-endpoint claim.
7. App Check: implemented / disabled by default / not enforced live stated as
   three separate facts.
8. `docs/evidence/PHASE_1_LIVE_VERIFICATION_RECORD.md` added, containing only the
   non-sensitive evidence the owner already supplied. No fabricated timestamps.

---

## 6. What this pass explicitly does NOT do

* Does not enable card payments.
* Does not apply any migration to a live database.
* Does not implement outbound refund initiation.
* Does not convert `double` money columns to `decimal`.
* Does not implement server-side EXIF stripping.
* Does not connect push notifications to a real provider or a caller.
* Does not claim APPROVED.

---

## 7. Follow-up — second independent review

A second adversarial review re-examined this pass and found that three of the
dispositions above were recorded as done while the defect they named was still
reachable (P1, P3, and the review-video half of M1.7). Those, and the
release-blocking items it raised, are tracked in
`PHASE_2_SECOND_REVIEW_REMEDIATION.md`.

The pattern is worth naming: in each case the *mechanism* was built correctly
and was not *connected* to the path that mattered — a hash computed after the
body was gone, a claim row that recorded intent and was read as completion, an
upload check that guarded a door beside an open wall. Tests written against the
mechanism in isolation passed in every case.
