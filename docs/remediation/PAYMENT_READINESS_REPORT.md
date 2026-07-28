# Payment readiness report

* **Date:** 2026-07-26, **corrected 2026-07-27** after independent adversarial review
* **Overall status:** **BLOCKED — electronic payments must stay disabled**
* **Gate:** `FeatureGates.electronicPaymentsEnabled = false` (unchanged) — a
  **Flutter** compile-time constant in `lib/core/config/feature_gates.dart:70`.
  There is no `FeatureGates` type in the .NET service; the server-side containment
  is that `Stripe:SecretKey` is unset, which makes `OrdersController` roll the
  order back and return 503.
* **COD:** **working and preserved**

> ### Correction notice
>
> Rows 7 (idempotency) and 12 (webhook reconciliation) were marked **PASS** in the
> original version of this report. Both were wrong, and an independent review
> caught them. Row 21 (refunds) understated a defect that was actively corrupting
> order state. The corrected rows are marked **CORRECTED 2026-07-27** below, with
> what was actually true at the time. Nothing in this report should be read as a
> claim that card payments are closer to ready than the gate list says.

---

## 1. Verdict

Electronic card payment is **not ready** and must remain gated off.

This branch fixed the parts that were *wrong* (so the remaining work is "finish
and verify", not "find the money bugs") but four requirements cannot be satisfied
without owner input, and one needs a database migration.

**COD is unaffected throughout.**

---

## 2. Requirement-by-requirement status

| # | Requirement | Status | Evidence / note |
| --- | --- | --- | --- |
| 1 | `/orders/create-payment-intent` route exists or mismatch resolved | **BLOCKED** | Route does **not** exist in .NET (searched every `.cs`: no match). `StripeService.presentPaymentSheet` posts to it (`stripe_service.dart:92`). The intent is actually created inline by `POST /orders`. Reconciling is a client+server contract decision — see §4.1 |
| 2 | Currency not hardcoded `usd` | **PASS** | `OrdersController` now derives currency and amount from `order.Currency` via `PaymentCurrency` |
| 3 | Processor supports JOD for this account | **BLOCKED — OWNER** | Stripe lists JOD, but whether *this* account/business can present JOD is account-specific and unverifiable from the repo |
| 4 | Integer minor units used correctly | **PASS** | `PaymentCurrency.ToMinorUnits`. **JOD is a 3-decimal currency** (1 JOD = 1000 fils); the old `* 100` undercharged by 10× |
| 5 | Server-side amount calculation only | **PASS** | unit price from DB (`:199`), delivery fee from config (`:164`), total computed server-side (`:220`) |
| 6 | Never trust client price/total | **PASS** | `OrderCreateDto` carries no price fields |
| 7 | Idempotency keys | **PARTIAL — CORRECTED 2026-07-27** | Was marked PASS on the strength of `IdempotencyKey = order_intent_{orderId}`. **That was not idempotency.** The key is derived from a row created earlier in the SAME request, so the case idempotency exists for — the client retries because it never saw a response — creates a second Order with a second id and therefore a second, different key, and Stripe creates a second PaymentIntent. It deduplicated our own internal retries against one order and did nothing about the client-visible double-submit. **Now:** an optional `Idempotency-Key` header is accepted on `POST /orders`, bound to the authenticated account and a SHA-256 of the payload, persisted in `IdempotencyRecords`, and checked before any state is created. Same key + same payload replays the original response; same key + different payload → 409. **Requires migration B10; unverified against real Stripe traffic (gate P4).** |
| 8 | Payment/order state machine | **PARTIAL** | Transitions handled in the webhook (`processing` / `payment_failed` / `refunded`, with out-of-order guards) but there is no explicit state-machine type; `Status` is a free string |
| 9 | Webhook signature verification | **PASS** | `EventUtility.ConstructEvent`; 503 when the secret is missing or contains `placeholder` |
| 10 | No placeholder webhook secret | **PASS** | rejected explicitly |
| 11 | No placeholder secret key | **PASS** | `OrdersController` rolls the order back and returns 503 |
| 12 | Reconciliation of duplicate/delayed/out-of-order webhooks | **PARTIAL — CORRECTED 2026-07-27** | Was marked PASS. Deduplication was backed by **Redis alone**, which made a CACHE the source of truth for whether money had already been applied to an order. Redis is configured here as a cache: it can be evicted under memory pressure, flushed, restarted empty, and the compose file does not guarantee a shared instance across replicas. Each of those turns "already processed" into "never seen", and Stripe retries aggressively — a re-delivered `charge.refunded` would refund twice. **Now:** the event is claimed in PostgreSQL (`ProcessedWebhookEvents`, primary key = Stripe event id) so two concurrent deliveries race on a unique constraint and the database admits exactly one; Redis is only a fast negative path. A failed handler releases the claim so a Stripe retry is not swallowed. The amount/currency verification and out-of-order guards were, and remain, correct. **Requires migration B10; unverified against real Stripe signatures (gate P6).** |
| 13 | Consistent `payment_method` vocabulary | **PASS** | `PaymentMethods` normalises `stripe`/`cod`/`card`/`cash_on_delivery`; unknown → 400 |
| 14 | Transaction rollback rules | **PASS** | order creation is inside a transaction; the card branch rolls back on missing secret or unconvertible amount |
| 15 | No abandoned fake order | **PASS** | rollback prevents an unpaid order that looks like a card order |
| 16 | No fake success | **PASS** | `PaymentUnavailableException` thrown **before** any network call; verified by `payment_containment_test.dart` |
| 17 | No frontend-generated order ID | **PASS** | DB generates it (`OrdersController:187`); guarded by a Flutter security test |
| 18 | Error localization | **PASS** | Arabic messages; `_friendlyCheckoutError` now resolves keys (was leaking raw identifiers) |
| 19 | Timeout and retry behaviour | **PARTIAL** | `ApiClient` has timeout + retry; Stripe SDK calls have no explicit timeout override |
| 20 | Observability without leaking payment data | **PASS** | logs carry order ids and amounts only; no card or customer data; internal exception text never returned |
| 21 | Refund and cancellation design | **PARTIAL — CORRECTED 2026-07-27** | The inbound handler was **wrong**, not merely thin: it set `Status="refunded"` and `IsPaid=false` for every `charge.refunded` event without reading how much was refunded. Stripe emits that event for PARTIAL refunds too, so a 5 JOD refund on a 100 JOD order recorded the whole order as unpaid and fully refunded while 95 JOD was still genuinely captured. **Now:** `Amount` / `AmountRefunded` / `Refunded` are read explicitly; partial → `partially_refunded` with `IsPaid` **true** (part remains captured); full → `refunded`, `IsPaid` false. `Order.RefundedMinorUnits` persists the cumulative figure as exact integer minor units and is monotonic, so repeated and out-of-order deliveries cannot downgrade a full refund. A refund reported in a different currency from the order is refused. **Still: no outbound refund/cancel endpoint exists** (gate P9). |
| 22 | COD unchanged | **PASS** | `PaymentMethods.IsCard("cod")` is false; existing checkout tests pass |
| 24 | **Inventory restoration** — NEW, added 2026-07-27 | **PARTIAL — RELEASE GATE** | `OrdersController.CreateOrder` decrements `Product.Stock` and nothing ever put it back, so a failed payment, cancellation or refund left stock permanently subtracted and the catalogue under-reported availability. **Now:** `StockCompensationService` restores it on payment failure, cancellation and **full** refund, idempotently via `Order.StockRestoredAt` (restoring twice would invent inventory and oversell — worse than not restoring). **Partial-refund restock is NOT implemented:** the event does not say which line items came back, and inferring that from an amount would corrupt inventory. Owner policy decision — gates **B12 / P12**. End-to-end verification is gate **P11**. |

### Additional blocker found during audit

| # | Requirement | Status | Note |
| --- | --- | --- | --- |
| 23 | Money stored as `decimal`, not `double` | **BLOCKED — migration** | `Order.Subtotal/Discount/Tax/DeliveryFee/Total` and `OrderItem.Price/LineTotal` are `double`. `CLAUDE.md` requires `decimal`. `double` cannot represent 0.1 exactly. Fixing needs an EF migration against a real database; **no PostgreSQL is available in this environment**, so it is reported rather than half-done. `PaymentCurrency` takes `decimal` so the conversion boundary is exact even while storage is still `double`. |

---

## 3. The two currency bugs, in detail

The original expression was:

```csharp
Amount   = (long)(order.Total * 100),   // "in cents"
Currency = "usd",
```

on a row written three lines earlier as `Currency = "JOD"`.

**Bug 1 — wrong currency.** A 45.000 JOD total was submitted as **$45.00**.

**Bug 2 — wrong exponent.** Even with the currency corrected, `* 100` is wrong
for JOD. The dinar has **three** decimal places, so 45.000 JOD is **45000 fils**,
not 4500. The old expression **undercharged by a factor of ten**.

Both now come from `PaymentCurrency`, which holds an explicit exponent table and
**throws** for an unknown currency rather than assuming hundredths — a silent
default to 2 is exactly how this class of bug happens.

### 3.1 Stripe's three-decimal rule

Stripe supports JOD but processes three-decimal currencies at two-decimal
granularity: the amount must be a **multiple of 10 minor units**.

* 45.670 JOD → 45670 fils → submittable
* 45.678 JOD → 45678 fils → **not** submittable

`PaymentCurrency.IsStripeSubmittable` checks this before the API call, turning an
opaque processor rejection into a clear local failure. **This has product
consequences:** prices and delivery fees must be constrained so every total lands
on a multiple of 10 fils, or totals must be rounded deliberately at order
creation. That is a product decision, currently unresolved.

---

## 4. Remaining work

### 4.1 The route contract (blocker #1)

Two coherent options — **owner decision**:

**Option 1 — client follows the server (smaller change).**
Flutter stops calling `/orders/create-payment-intent` and instead calls
`POST /orders` with `payment_method: "card"`, reading `client_secret` from the
`OrderResponseDto` it already returns.
*Pro:* no new endpoint; the intent is already created transactionally with the
order. *Con:* an order row exists before the payment sheet is presented, so
abandoned checkouts leave `pending`/`payment_failed` rows needing a sweeper.

**Option 2 — implement the endpoint the client expects.**
Add `POST /orders/create-payment-intent` that creates the intent for an
already-created order, or reserves stock without creating an order.
*Pro:* matches the client. *Con:* a genuine second flow, more state.

**Recommendation: Option 1.** It reuses the existing transactional path,
including stock decrement and rollback, and needs no new server state.

### 4.2 Refund / cancellation endpoint

Inbound `charge.refunded` is handled, but nothing can *initiate* a refund. Needs:
merchant/admin authorization, a partial-refund amount policy, stock restoration
rules, and idempotency.

### 4.3 Money type migration

`double` → `decimal` across `Order` and `OrderItem`, with an EF migration.
Requires a database and a careful, non-destructive migration.

### 4.4 Explicit state machine

Replace free-string `Status` with a validated transition table.

---

## 5. Tests

### Added 2026-07-27 — payment-integrity tests

**COUNT CORRECTED.** The previous version of this section was headed "59 further
payment tests" and then listed 19 + 13 + 8 = **40**. Neither figure was derived
from a run; 59 was carried forward from an earlier draft. The counts below come
from `dotnet test --list-tests` on 2026-07-27.

| Suite | Tests | Covers |
| --- | --- | --- |
| `StripeWebhookTests` | 19 | The **real controller**, over bodies signed with a genuine Stripe HMAC signature computed locally. Zero / partial / full refunds, a refund reaching the charged amount without the `Refunded` flag, repeated partial, partial-then-full, full-then-repeated, a late smaller event after a full refund, wrong currency, unknown order, dedup surviving an empty cache, no-signature, wrong-secret forgery, missing/placeholder signing secret |
| `StripeWebhookClaimRecoveryTests` | 18 | Claim lifecycle over a **relational** database: completed duplicate, concurrent duplicate, crash after claim before processing, stale-claim recovery, two simultaneous recoverers, process restart, handler exception then Stripe retry, partial-refund retry, payment-success retry, the primary-key race, transaction rollback of order state **and** restock together, and partial refunds on unpaid / COD / already-fully-refunded orders |
| `IdempotencyTests` | 23 | Real HTTP through real routing, authentication and model binding: same key + same body, same key + different body, different query, different account, malformed JSON, empty body, abandoned mid-flight, and a client that disconnects after the work completed |
| `IdempotencyConcurrencyTests` | 9 | Simultaneous identical requests, a loser that waits then replays, a loser that times out, different payload refused without waiting, expired-claim reacquisition, a zombie holder that cannot overwrite, and the unique constraint enforced by the database |
| `IdempotencyWiringTests` | 7 | That the mechanism is connected to the endpoint it protects, plus the oversized-response path |
| `StockCompensationTests` | 8 | Restoration, the idempotency marker, repeat and multi-cause restores, unknown order, empty order, a missing product, cancellation |
| `PaymentIntegrityRetentionTests` | 12 | Response bodies expiring before records, records surviving the drop, in-progress claims and incomplete webhook claims never expired by age, dry run, idempotence, batching |
| **Total** | **96** | |

No Stripe key was used or needed — signature verification is symmetric HMAC, so
a locally computed signature is indistinguishable from a real one to the verifier.

**Where these run.** `StripeWebhookClaimRecoveryTests`,
`IdempotencyTests`, `IdempotencyConcurrencyTests` and `IdempotencyWiringTests`
use **SQLite**, a real relational engine that enforces unique indexes and runs
real transactions. PostgreSQL is the deployment target and is **not** what runs
here: no PostgreSQL instance and no container runtime are available in this
environment. See release gate B15.

Four production defects were found **by writing these tests**, not by reading
the code: a webhook body with no `Stripe-Signature` header made
`EventUtility.ConstructEvent` throw `NullReferenceException` (uncaught → an
unhandled 500 from an unauthenticated caller); `Console.WriteLine` in the
payment failure paths bypassed Serilog entirely; the idempotency hash was
computed after model binding had drained the body, so it hashed an empty body on
every real request; and a webhook claim row left behind by a crashed delivery
suppressed every subsequent Stripe retry forever.

### Passing already — 30 pure unit tests

`shoofha-dotnet.Tests/PaymentReadinessTests.cs`: JOD three-decimal handling,
two- and zero-decimal currencies, case-insensitivity, unknown/empty currency,
negative amounts, non-whole minor units, round-trip, the Stripe multiple-of-10
rule, and every payment-method spelling — including explicit assertions that the
historical `"stripe" != "card"` mismatch is fixed and that COD is never mistaken
for card.

Flutter `test/security/payment_containment_test.dart` (part of 42/42): gates
closed, `PaymentUnavailableException` before any network call, Arabic message, no
client-generated order ids.

### Still required before enabling — none of these can run yet

| Test | Blocked on |
| --- | --- |
| End-to-end intent → confirm → webhook → order paid | owner **test-mode** Stripe keys |
| Webhook signature verification against real Stripe signatures | owner webhook signing secret |
| Idempotency under real duplicate submission | owner test keys |
| JOD presentment acceptance | owner Stripe account capability |
| Refund path | endpoint not implemented |
| Multi-instance webhook dedup | shared Redis in a test environment |

---

## 6. Gate conditions — ALL must be true

```
electronicPaymentsEnabled = false   ← current, correct
```

- [ ] `/orders/create-payment-intent` contract resolved (§4.1)
- [ ] Owner confirms the Stripe account can present **JOD**
- [ ] Total-rounding policy decided for the multiple-of-10-fils rule
- [ ] Owner supplies **test-mode** publishable key, secret key, webhook secret
- [ ] Backend integration tests pass against Stripe test mode
- [ ] Webhook tests pass with real signatures
- [ ] Flutter payment tests pass
- [ ] Money columns migrated to `decimal`
- [ ] Refund/cancellation path implemented
- [ ] **Migration `AddPaymentIntegrityAndRefundTracking` applied** — dedup,
      idempotency and refund tracking do not exist until it runs
- [ ] **Partial-refund restock policy decided by the owner**
- [ ] **Inventory restoration verified against a real payment lifecycle**
- [ ] **`Product.Stock` concurrency control** (gate P14, added 2026-07-28) —
      row-level locking (`SELECT ... FOR UPDATE`) or an EF concurrency token /
      row version, so concurrent terminal payment events cannot restore
      inventory twice
- [ ] **Idempotency claim lease exceeds payment-operation time** (gate P15,
      added 2026-07-28) — `Idempotency:ClaimLeaseSeconds` (default **60s**) must
      exceed the longest downstream Stripe operation; approve 120–180s or
      enforce a shorter Stripe timeout
- [ ] Owner explicitly approves enabling the gate

The two 2026-07-28 items are **not merge blockers while electronic payments
remain disabled**; they are **mandatory blockers before electronic payment
activation** — see `RELEASE_GATES.md` §4.

**No key of any kind was requested, printed, or stored while producing this
report. All Stripe configuration comes from environment/secret configuration.**

---

## 7. COD regression statement

COD remains the only supported payment path and is **unchanged**:

* Client sends `cod` → normalises to `cash_on_delivery` → the card branch is not
  entered (`PaymentMethods.IsCard("cod") == false`, asserted by test).
* `POST /orders` remains server-authoritative for pricing and order id.
* Existing `CheckoutAndHardeningTests` and `BuyerScopeTests` pass unchanged.
* `FeatureGates.cashOnDeliveryEnabled = true`, untouched.

Historical note: before this branch, COD worked **by accident** — `"cod"` simply
failed the `== "card"` comparison. It now works by design.
