# Phase 1 — P0 Security Containment & Release Safety

**Baseline commit:** `3de2096076492a9919ddfa3e04dd8c373fe4f884` (verified before any edit; working tree clean)
**Branch:** `fix/p0-security-containment-01` (local only — not pushed, no PR)
**Date:** 2026-07-26
**Companion document:** [`PHASE_1_BASELINE_FINDINGS.md`](PHASE_1_BASELINE_FINDINGS.md) — pre-fix evidence table

## Executive summary

All four reported P0 findings were **confirmed against the code**, and two were broader than the
audit described. The combination was severe: the app performed an **anonymous Firebase sign-in on
every launch** specifically so that **wide-open Firestore and Storage rules** would pass. "Signed in"
therefore meant "anyone who installed the APK", which reduced *every* private conversation, message,
notification and user profile in the project to public read/write, and let any install overwrite any
merchant's storefront images.

Phase 1 closes that exposure. It does **not** build the payment cycle, API parity, chat, live
shopping or AI — those remain for later phases, as instructed.

The single most consequential discovery is architectural: **no mapping exists anywhere in the
repository between a Firebase Auth UID and a backend user/store UUID.** Chat documents store
PostgreSQL UUIDs in `participants`; `request.auth.uid` is a Firebase UID. A
`request.auth.uid in resource.data.participants` rule would compare two unrelated identifier
namespaces — it would look secure and prove nothing. Writing one was explicitly forbidden by the
task and would have been dishonest. **Option B (fail-closed containment) was therefore selected.**

Containment turned out to be far cheaper than expected:
- `FirebaseStorageService` has **zero callers**; all real uploads already go through the
  authenticated REST endpoint. Closing Storage writes changes **no** user-visible behaviour.
- The Firestore `notifications` and `users` collections are **never touched by the Flutter client**.
- The Visa payment path was **already non-functional** (it posts to a route that does not exist), so
  disabling it removes a broken option rather than a working one.

The only real functional cost is the Firestore-backed chat UI, which now states it is unavailable
instead of silently exposing everyone's messages.

---

## 1. Findings

| ID | Status | Summary | Disposition |
|---|---|---|---|
| **P0-SEC-001** | **CONFIRMED** (broader) | `chats/**`, `conversations/**`, `notifications/**` read+write to any signed-in user; `users/**` readable by every signed-in user | **Contained** (fail-closed) |
| **P0-SEC-002** | **CONFIRMED** (3 sites, not 1) | Anonymous sign-in at startup, plus two undocumented catch-block fallbacks | **Fixed permanently** |
| **P0-SEC-003** | **CONFIRMED** (impact lower) | All Storage writes gated on `isSignedIn()` only, no ownership; `chat/**` had no MIME restriction | **Contained** (fail-closed); avatars genuinely fixed |
| **P0-PAY-CONTAINMENT** | **CONFIRMED** (worse) | `pk_test_placeholder` in startup; `sk_test_placeholder` / `whsec_placeholder` server fallbacks; Visa path 404s and is swallowed silently | **Contained**, secrets fail closed |
| **A-2 (App Check)** | **PARTIAL FALSE POSITIVE** | App Check activation is real (Play Integrity / DeviceCheck), not cosmetic — but no token is ever enforced client- or server-side | Phase 2 |
| **A-3 (uploads)** | **CONFIRMED** parity gap | `/upload/image`, `/upload/video` exist only in Python; no `UploadController` in .NET | Phase 2 |
| **New: fake order id** | **CONFIRMED** | `checkout_screen` fabricated `SH-<millis>` order numbers shown to users | **Fixed** |
| **New: users bulk read** | **CONFIRMED** | Every signed-in user could read every profile document | **Fixed** |
| **New: SVG uploads** | **CONFIRMED** | `image/.*` wildcard admitted script-bearing `image/svg+xml` | **Fixed** |

### What was fixed permanently vs. only contained

**Permanently fixed** (no follow-up needed):
- Anonymous Firebase authentication — removed entirely, guarded by test.
- `users/{userId}` Firestore access — now genuine self-access (namespaces match).
- `avatars/{userId}` Storage — genuine ownership check, MIME allowlist, create-only, no delete.
- Placeholder Stripe secrets in .NET — replaced with fail-closed 503s.
- Client-fabricated order numbers — removed.

**Contained only** (needs an owner decision to resolve):
- Firestore chat / messages / notifications — denied outright.
- Firebase Storage writes for stores / products / reels / chat — denied outright.
- Electronic payments — gated off in the UI and unable to initialize.

---

## 2. Files changed and why

### Security rules

| File | Why |
|---|---|
| `firestore.rules` | Deny `chats/**`, `conversations/**`, `notifications/**`. Restrict `users/{userId}` to self. Header documents *why* participant rules are not expressible and the two routes out. |
| `storage.rules` | Deny writes to `stores/`, `products/`, `reels/`; deny `chat/**` entirely. Keep public reads of storefront assets so existing images still render. Harden `avatars/` with a MIME allowlist (no SVG), create-only semantics, no delete. |
| `firebase.json` | Added the `emulators` block — none existed, so rules tests had nothing to run against. |

### Flutter

| File | Why |
|---|---|
| `lib/main.dart` | Removed `FirebaseAuthService.ensureSignedIn()` from startup; `StripeService.init()` no longer receives a key literal. |
| `lib/core/services/firebase_auth_service.dart` | Deleted `ensureSignedIn()` and both catch-block anonymous fallbacks. |
| `lib/core/config/feature_gates.dart` | **New.** Centralized capability gates, closed by default, each documenting its launch condition and its independent server/rules backstop. |
| `lib/core/services/stripe_service.dart` | Key from `--dart-define`; refuses to initialize without a valid publishable key; `presentPaymentSheet` now throws `PaymentUnavailableException` before any network call instead of returning a bare `false`. |
| `lib/features/commerce/presentation/screens/checkout_screen.dart` | Visa row shown as unavailable with an Arabic reason; removed `_generateOrderId()`; a missing server order id is now an error, not a fake. |
| `lib/core/services/firebase_chat_service.dart` | Gate at the single choke point; streams return `Stream.error` (an empty stream would read as "no conversations", a quiet lie). |
| `lib/features/messages/application/messages_controller.dart` | Sets an explicit unavailability message instead of subscribing and spinning. |
| `lib/core/services/firebase_storage_service.dart` | Gate at both write choke points and both delete methods (which swallow their own errors). |

### .NET

| File | Why |
|---|---|
| `WebApi/Controllers/OrdersController.cs` | Removed the `?? "sk_test_placeholder"` fallback. A missing secret now rolls the transaction back and returns 503, so no order row is left behind looking like a card order. |
| `WebApi/Controllers/StripeWebhookController.cs` | Removed the `?? "whsec_placeholder"` fallback. Verifying signatures against a known constant meant a forged `payment_intent.succeeded` could mark arbitrary orders paid. |

### Tests & docs

`firebase-tests/` (harness, 50 rules tests, README), `test/security/` (3 Dart suites, 29 tests),
`docs/remediation/*`, `.gitignore` (node_modules and emulator debug logs).

---

## 3. Architectural decisions

**D1 — Firestore chat: Option B (fail-closed), not Option A (participant rules).**
Forced by the absent UID↔UUID mapping. Writing a participant rule would have been security theatre.
*Reversal path:* .NET mints Firebase custom tokens whose UID is the backend UUID (or carrying
`account_id`/`store_id` claims), **or** chat moves to .NET REST/SignalR. **Owner decision required.**

**D2 — Storage: deny writes rather than build a signed-upload endpoint.**
The task forbids building an incomplete upload endpoint just to pass a test. An authenticated REST
upload path already exists and is what the app actually uses.

**D3 — Gates are compile-time constants, not Remote Config.**
A remotely flippable flag could switch a payment path on without a matching server change. Remote
Config is deliberately not consulted. Every gate is paired with an independent server-side or
rules-side denial; none relies on the client alone.

**D4 — Public read retained for storefront assets.**
`stores/`, `products/`, `reels/`, `avatars/` keep `allow read: if true` — these are public
storefront images and existing objects must keep rendering. Only `chat/**` reads were closed, being
private content.

---

## 4. Tests actually run

All commands below were executed in this environment. Raw results, not summaries.

| Command | Result |
|---|---|
| `flutter pub get` | Success (implicit via test runs) |
| `flutter analyze` | **20 issues — identical to baseline. 0 new.** None in any file changed here. All pre-existing: `avoid_print` in `auth_api.dart`, unused imports, `unnecessary_import`, `use_build_context_synchronously`. |
| `flutter test` | **58/58 passed** — 29 pre-existing + 29 new security tests |
| `flutter test test/security/` | **29/29 passed** (3 anonymous-auth + 13 payment + 13 gates) |
| `cd firebase-tests && npm install` | 130 packages, success |
| `cd firebase-tests && npm test` | **50/50 passed** (26 Firestore + 24 Storage) against live emulators |
| `cd shoofha-dotnet && dotnet build` | **Build succeeded, 0 errors, 1 warning** (`CS8601` at `OrdersController.cs:295` — pre-existing DTO mapping, unrelated, merely shifted by +14 lines) |
| `cd shoofha-dotnet.Tests && dotnet test` | **137 passed, 1 failed, 138 total** |

### Red→green evidence (the tests are not vacuous)

Both new suites were run against the **baseline** code to prove they detect the real defects:

| Suite | Against baseline `3de2096` | After fix |
|---|---|---|
| `test/security/no_anonymous_auth_test.dart` | **0 passed / 3 failed** | 3/3 pass |
| `firebase-tests` (rules) | **22 passed / 28 failed** | 50/50 pass |

Reproduce the rules result:

```bash
git stash push firestore.rules storage.rules && cd firebase-tests && npm test
```

### The one failing .NET test

`SignalREndToEndTests.SignalR_Client_HubConnection_Protocol_Negotiation_Test`

```
Npgsql.NpgsqlException : Failed to connect to 127.0.0.1:5432
```

**Pre-existing and unrelated.** Verified by stashing both changed controllers and re-running the
same test on baseline code — it fails identically. It needs a running PostgreSQL (and Hangfire
storage) that is not available here.

### Not run, and why

| Not run | Reason | How the owner can run it |
|---|---|---|
| Docker compose build/up | Not attempted — outside Phase 1 scope and requires Docker Desktop running plus a populated `.env`. | `docker compose --env-file .env config && docker compose up -d` |
| `dotnet test` full green | Requires PostgreSQL on `127.0.0.1:5432`. | Start Postgres (or `docker compose up -d postgres`), then `cd shoofha-dotnet.Tests && dotnet test` |
| Device / emulator run (V2058) | No device attached in this environment; UI containment states not visually confirmed. | `flutter run -d V2058 --dart-define=API_BASE=http://192.168.1.137:8080/api/v1` |
| Deploying the new rules | Deployment is an owner action and affects the live project. | `firebase deploy --only firestore:rules,storage` (run `firebase-tests` first) |

**Note on the .NET SDK:** the project targets **.NET 8**, but only a **.NET 10 preview SDK**
(`10.0.200-preview`) is installed here. The build succeeded and emitted `NETSDK1057` (preview
warning) and correctly produced `bin/Debug/net8.0/`. The owner should re-run `dotnet build` and
`dotnet test` on a real .NET 8 SDK before release.

---

## 5. Acceptance criteria

| # | Criterion | Result | Evidence |
|---|---|---|---|
| 1 | No Firebase anonymous user created automatically | **PASS** | 3 call sites removed; guard test red→green |
| 2 | No blanket rule letting any signed-in user read all chats | **PASS** | `firestore.rules`; 26 emulator tests |
| 3 | No blanket rule letting any signed-in user write to another store | **PASS** | `storage.rules`; 24 emulator tests |
| 4 | Non-participant cannot read a conversation or message | **PASS** | Contained for all; verified |
| 5 | User cannot read another user's notification | **PASS** | Denied outright |
| 6 | Store/Product/Reel upload requires proven ownership **or is disabled** | **PASS** (disabled) | Writes denied; avatars keep a real check |
| 7 | Emulator tests cover cross-account access | **PASS** | 50 tests, 28 of which fail on baseline |
| 8 | No `pk_test_placeholder` at startup | **PASS** | `main.dart`; literal-scanner test |
| 9 | Production will not run Stripe without valid config | **PASS** | `canInitializeStripe`; .NET 503s |
| 10 | Incomplete electronic payment clearly disabled | **PASS** | Visa row disabled with Arabic reason |
| 11 | No fake success in modified paths | **PASS** | Typed exceptions replace bare `false`; fake order id removed |
| 12 | `flutter analyze` adds no new errors | **PASS** | 20 before, 20 after, none in changed files |
| 13 | Relevant tests pass | **PASS** | Flutter 58/58; rules 50/50; .NET 137/138 (1 pre-existing infra) |
| 14 | No new secrets in git | **PASS** | Scan of changed files returns only doc text and prefix-validators |
| 15 | Phase 1 report complete | **PASS** | This document + baseline findings |
| 16 | Small, comprehensible commits | **PASS** | 8 commits, one concern each |

---

## 6. Remaining risks

1. **Chat is unavailable in-app.** The largest functional cost of Phase 1. Users see an explicit
   Arabic message. Resolving this needs decision **D1**.
2. **The Anonymous provider is probably still enabled in the Firebase console.** Code no longer uses
   it, but until the owner disables it, an attacker could still mint an anonymous session manually.
   Harmless against the new rules, but it should be turned off. **Owner action.**
3. **The new rules are not deployed.** The repository is fixed; the live Firebase project is still
   running the old open rules until `firebase deploy` is run. **Until then the production exposure
   is unchanged.** This is the highest-priority owner action.
4. **Firebase service-account keys still require rotation** (pre-existing, `SECURITY_BLOCKERS.md` #2).
5. **Password mirroring into Firebase Auth persists** — a second credential store holding user
   passwords. Deferred (touches login UX); recommended for Phase 2.
6. **App Check is initialized but never enforced.** No client path attaches a token and .NET never
   validates one, so it currently provides no protection.
7. **`/upload/*` exists only in the Python service**, while Flutter targets the .NET base URL —
   merchant image/video upload is likely broken independently of this work. Phase 2 parity.
8. **UI containment states were not visually verified on a device** (no device available here).
9. **Pre-existing bug found, not fixed** (out of scope): `_friendlyCheckoutError` returns raw
   localization **keys** (`'store_not_verified'`) while `PremiumSnackBar` renders the string
   verbatim, so users see English snake_case instead of Arabic. Predates this work; flagged for
   Phase 2 rather than changing broad UX strings inside a security phase.

---

## 7. Decisions needed from the owner

| # | Decision | Blocking |
|---|---|---|
| **1** | **Deploy the new rules** to the live project. Until this runs, production is still exposed. | Everything |
| **2** | **Permanent chat owner** — .NET custom tokens (keep Firestore) vs. .NET REST/SignalR (retire it). | Re-enabling chat |
| **3** | **Disable the Anonymous provider** in the Firebase console. | Defence in depth |
| **4** | **Stripe:** supply a real publishable key and confirm Stripe supports **JOD** — the server currently hardcodes `usd` while prices are JOD. | Phase 3 payments |
| **5** | **Rotate** the Firebase service-account key (pre-existing). | Release |
| **6** | Confirm Phase 2 scope: API parity (`/upload`, `/orders/create-payment-intent`) before or after payments. | Phase 2 start |

---

## 8. Rollback plan

Nothing has been pushed; `main` is untouched. Rollback is local and per-concern.

| Scope | Command |
|---|---|
| Everything | `git checkout main` (branch can be deleted) |
| Chat containment only | `git revert 0f7aa9f` then redeploy rules |
| Storage containment only | `git revert c121714` then redeploy rules |
| Payment containment only | `git revert c7a3d72 e87c290` |
| Anonymous auth removal | `git revert 111889b` — **not advised**; this is the finding with the largest blast radius |
| Deployed rules | `firebase deploy --only firestore:rules,storage` after reverting the rules files |

**Risk of rolling back:** reverting the rules commits restores public read/write over all chats,
messages and notifications, and cross-store asset overwrite. Rolling back the auth commit restores
automatic anonymous identities. Only the payment revert is low-risk, and it restores a path that
404s anyway.

**Data safety:** no migration was run, no collection deleted, no database touched. Containment is
rules-only and fully reversible.

---

## 9. Proposed next phase

**Phase 2 — Identity & API parity** (in dependency order):

1. Owner decision **D1**, then implement the chosen chat identity path.
2. `UploadController` in .NET with server-side MIME/size validation and ownership checks; point
   Flutter at it (closes A-3 and gives Storage a permanent answer).
3. Remove Firebase password mirroring.
4. Enforce App Check tokens server-side, or drop the pretence.
5. Then **Phase 3 — payment cycle**: real route, JOD currency verification, idempotency, webhook
   reconciliation, and a consistent `payment_method` vocabulary (`stripe` vs `card` mismatch).

---

## 10. Local commits

```
f34cb43  fix(chat,storage): enforce capability gates at service choke points
c7a3d72  fix(payments): disable unsafe Stripe initialization in production
e87c290  feat(config): add centralized production capability gates
5303613  test(firebase): add Firestore and Storage emulator tests
c121714  fix(storage): enforce ownership or disable unsafe direct uploads
0f7aa9f  fix(firebase): fail closed for unauthorized Firestore access
111889b  fix(auth): remove anonymous Firebase startup authentication
1529db1  docs(security): verify phase-1 baseline findings
```

Review the full change set:

```bash
git diff main...fix/p0-security-containment-01
```

**Not pushed. No pull request opened. No merge performed.**
