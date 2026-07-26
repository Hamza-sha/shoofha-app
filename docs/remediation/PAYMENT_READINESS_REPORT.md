# Payment readiness report

* **Date:** 2026-07-26
* **Overall status:** **BLOCKED — electronic payments must stay disabled**
* **Gate:** `FeatureGates.electronicPaymentsEnabled = false` (unchanged)
* **COD:** **working and preserved**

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
| 7 | Idempotency keys | **PASS** | `IdempotencyKey = order_intent_{orderId}` |
| 8 | Payment/order state machine | **PARTIAL** | Transitions handled in the webhook (`processing` / `payment_failed` / `refunded`, with out-of-order guards) but there is no explicit state-machine type; `Status` is a free string |
| 9 | Webhook signature verification | **PASS** | `EventUtility.ConstructEvent`; 503 when the secret is missing or contains `placeholder` |
| 10 | No placeholder webhook secret | **PASS** | rejected explicitly |
| 11 | No placeholder secret key | **PASS** | `OrdersController` rolls the order back and returns 503 |
| 12 | Reconciliation of duplicate/delayed/out-of-order webhooks | **PASS** | dedup by event id; **amount + currency verified before marking paid**; late success cannot resurrect a cancelled/refunded order; late failure cannot un-pay a settled one |
| 13 | Consistent `payment_method` vocabulary | **PASS** | `PaymentMethods` normalises `stripe`/`cod`/`card`/`cash_on_delivery`; unknown → 400 |
| 14 | Transaction rollback rules | **PASS** | order creation is inside a transaction; the card branch rolls back on missing secret or unconvertible amount |
| 15 | No abandoned fake order | **PASS** | rollback prevents an unpaid order that looks like a card order |
| 16 | No fake success | **PASS** | `PaymentUnavailableException` thrown **before** any network call; verified by `payment_containment_test.dart` |
| 17 | No frontend-generated order ID | **PASS** | DB generates it (`OrdersController:187`); guarded by a Flutter security test |
| 18 | Error localization | **PASS** | Arabic messages; `_friendlyCheckoutError` now resolves keys (was leaking raw identifiers) |
| 19 | Timeout and retry behaviour | **PARTIAL** | `ApiClient` has timeout + retry; Stripe SDK calls have no explicit timeout override |
| 20 | Observability without leaking payment data | **PASS** | logs carry order ids and amounts only; no card or customer data; internal exception text never returned |
| 21 | Refund and cancellation design | **PARTIAL** | `charge.refunded` handled inbound; **no outbound refund/cancel endpoint exists** |
| 22 | COD unchanged | **PASS** | `PaymentMethods.IsCard("cod")` is false; existing checkout tests pass |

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

### Passing now — 30 new pure unit tests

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
- [ ] Owner explicitly approves enabling the gate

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
