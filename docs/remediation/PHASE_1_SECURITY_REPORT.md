# Phase 1 — P0 Security Containment & Release Safety

**Baseline commit:** `3de2096076492a9919ddfa3e04dd8c373fe4f884` (verified before any edit; working tree clean)
**Status: MERGED into `main`** via [PR #1](https://github.com/Hamza-sha/shoofha-app/pull/1) on 2026-07-26, after three review rounds, using a merge commit so the security and review history is preserved.

| | |
|---|---|
| **Approved head before merge** | `0f7a825ed6629a7d70d483f094caebdec282284e` |
| **Merge commit** | `e5e17d53a1597e7678c2247ee3ebea6bd7b4f738` |
| **Branch** | `fix/p0-security-containment-01` — retained, not deleted |

> ### ✅ STATUS UPDATE — the rules ARE now deployed and verified
>
> This document was written **before** the rules were deployed. The rollout has
> since completed. Verified actual state:
>
> | Item | State |
> | --- | --- |
> | Firestore rules | **deployed to `shoofha-d4705`, Console-verified** |
> | Storage rules | **deployed, Console-verified** |
> | Default bucket | **`shoofha-d4705.firebasestorage.app`**; no additional bucket found |
> | Flutter security tests | **36 / 36 passed** |
> | Emulator rules tests | **53 / 53 passed** |
> | Live unprivileged Client SDK smoke tests | **13 / 13 passed** |
> | Public product image reads | still work |
> | Cross-user Firestore reads | denied |
> | Direct Storage writes | denied |
>
> **The exposure described below is CLOSED in the live project.** Deploy
> blockers 1–3 in the runbook are **closed**. The live rules are now security
> controls and must not be weakened.
>
> **Still pending, unchanged:** no application build has been released; the
> **Anonymous Auth provider is still enabled**; no Firebase user was deleted and
> no token revoked; the service-account key is not yet rotated.
>
> Current state: [`../platform/HANDOFF_CURRENT_STATE.md`](../platform/HANDOFF_CURRENT_STATE.md),
> [`PHASE_2_IDENTITY_API_PARITY_REPORT.md`](PHASE_2_IDENTITY_API_PARITY_REPORT.md).

**Review status:** Round 1 REQUEST CHANGES → Round 2 SECURITY CODE PASS (doc fixes) → Round 3 APPROVED FOR MERGE. Round 1 findings are addressed in the `fix(review)` commit; see §11.
**Date:** 2026-07-26
**Companion document:** [`PHASE_1_BASELINE_FINDINGS.md`](PHASE_1_BASELINE_FINDINGS.md) — pre-fix evidence table

## Executive summary

All four reported P0 findings were **confirmed against the code**, and two were broader than the
audit described. The combination was severe: the app performed an **anonymous Firebase sign-in on
every launch** specifically so that **wide-open Firestore and Storage rules** would pass. "Signed in"
therefore meant "anyone who installed the APK". Concretely: `chats`, `conversations`, their
`messages` subcollections and `notifications` were readable **and writable** by any authenticated
session; `users/**` profile documents were **bulk-readable** by any authenticated session, though
profile *writes* were already correctly self-scoped to a matching Firebase UID; and any install
could overwrite any merchant's storefront images.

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
| **P0-SEC-003** | **CONFIRMED** (impact lower) | All Storage writes gated on `isSignedIn()` only, no ownership; `chat/**` had no MIME restriction | **Contained** (fail-closed), including `avatars/**` |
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
- `avatars/**` Storage — all writes denied (review decision; see §11 C-4).
- Placeholder Stripe secrets in .NET — replaced with fail-closed 503s.
- Client-fabricated order numbers — removed.

**Contained only** (needs an owner decision to resolve):
- Firestore chat / messages / notifications — denied outright.
- Firebase Storage writes for stores / products / reels / chat / avatars — denied outright.
- Electronic payments — gated off in the UI and unable to initialize.

---

## 2. Files changed and why

### Security rules

| File | Why |
|---|---|
| `firestore.rules` | Deny `chats/**`, `conversations/**`, `notifications/**`. Restrict `users/{userId}` to self. Header documents *why* participant rules are not expressible and the two routes out. |
| `storage.rules` | Deny **all** writes — `stores/`, `products/`, `reels/`, `avatars/` — and deny `chat/**` entirely. Keep public reads of storefront assets so existing images still render. |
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

`firebase-tests/` (harness, 53 rules tests, README), `test/security/` (3 Dart suites, 36 tests),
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

*Precision (corrected in review):* the blocker is **not** a platform limitation. Storage Rules can
read Firestore via `firestore.get()` / `firestore.exists()`. What is missing is a trustworthy,
**server-managed** mapping document binding a Firebase UID to the backend UUIDs it owns. A lookup is
only as trustworthy as the document it reads, and a client-writable mapping would let a user grant
themselves ownership. With no server-owned binding to consult, there is no trusted basis for an
ownership proof.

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
| `flutter test` | **58/58 passed** — 29 pre-existing + 29 new security tests — *original run; now 65/65 after the review additions, see §11* |
| `flutter test test/security/` | **29/29 passed** (3 anonymous-auth + 13 payment + 13 gates) |
| `cd firebase-tests && npm install` | 130 packages, success |
| `cd firebase-tests && npm test` | **50/50 passed** (26 Firestore + 24 Storage) against live emulators — *this was the original suite; it is now 53/53 after the review additions, see §11* |
| `cd shoofha-dotnet && dotnet build` | **Build succeeded, 0 errors, 1 warning** (`CS8601` at `OrdersController.cs:295` — pre-existing DTO mapping, unrelated, merely shifted by +14 lines) |
| `cd shoofha-dotnet.Tests && dotnet test` | **137 passed, 1 failed, 138 total** |

### Red→green evidence (the tests are not vacuous)

Both new suites were run against the **baseline** code to prove they detect the real defects:

These figures measure the **original Phase 1 suites, before the review additions**. They are
deliberately not restated against the current 53 / 36 totals — the later tests were written after
the fix and were never run against baseline, so folding them in would overstate the measurement.

| Suite (original size) | Against baseline `3de2096` | After fix |
|---|---|---|
| `test/security/no_anonymous_auth_test.dart` (3 tests) | **0 passed / 3 failed** | 3 / 3 pass |
| `firebase-tests` rules suite (50 tests) | **22 passed / 28 failed** | 50 / 50 pass |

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
| Deploying the new rules | Deployment is an owner action and affects the live Firebase project. | `firebase deploy --only firestore:rules,storage --project shoofha-d4705` — but first clear the three blockers in [`PHASE_1_FIREBASE_DEPLOY_RUNBOOK.md`](PHASE_1_FIREBASE_DEPLOY_RUNBOOK.md) |

**Note on the .NET SDK:** the project targets **.NET 8**, but only a **.NET 10 preview SDK**
(`10.0.200-preview`) is installed here. The build succeeded and emitted `NETSDK1057` (preview
warning) and correctly produced `bin/Debug/net8.0/`. The owner should re-run `dotnet build` and
`dotnet test` on a real .NET 8 SDK before release.

---

## 5. Acceptance criteria

| # | Criterion | Result | Evidence |
|---|---|---|---|
| 1 | No Firebase anonymous user created automatically | **PASS** | 3 call sites removed; guard test red→green |
| 2 | No blanket rule letting any signed-in user read all chats | **PASS** | `firestore.rules`; Firestore emulator suite (26 tests) |
| 3 | No blanket rule letting any signed-in user write to another store | **PASS** | `storage.rules`; Storage emulator suite (27 tests) |
| 4 | Non-participant cannot read a conversation or message | **PASS** | Contained for all; verified |
| 5 | User cannot read another user's notification | **PASS** | Denied outright |
| 6 | Store/Product/Reel upload requires proven ownership **or is disabled** | **PASS** (disabled) | All Storage writes denied, avatars included |
| 7 | Emulator tests cover cross-account access | **PASS** | Current suite: **53 tests**. Historical baseline Red-to-Green measurement: **28 failures out of the original 50-test suite** |
| 8 | No `pk_test_placeholder` at startup | **PASS** | `main.dart`; literal-scanner test |
| 9 | Production will not run Stripe without valid config | **PASS** | `canInitializeStripe`; .NET 503s |
| 10 | Incomplete electronic payment clearly disabled | **PASS** | Visa row disabled with Arabic reason |
| 11 | No fake success in modified paths | **PASS** | Typed exceptions replace bare `false`; fake order id removed |
| 12 | `flutter analyze` adds no new errors | **PASS** | 20 before, 20 after, none in changed files |
| 13 | Relevant tests pass | **PASS** | As recorded for Phase 1: Flutter 65/65; rules 53/53; .NET 137/138 (1 pre-existing infra). **Superseded on this branch** — see `RELEASE_GATES.md` §2 for the current run (Flutter 75/75, security 42/42, rules 53/53, .NET 458/459) |
| 14 | No new secrets in git | **PASS** | Scan of changed files returns only doc text and prefix-validators |
| 15 | Phase 1 report complete | **PASS** | This document + baseline findings |
| 16 | Small, comprehensible commits | **PASS** | Small, comprehensible commits grouped by concern |

---

## 6. Remaining risks

1. **Chat is unavailable in-app.** The largest functional cost of Phase 1. Users see an explicit
   Arabic message. Resolving this needs decision **D1**.
2. **The Anonymous provider is probably still enabled in the Firebase console.** Code no longer uses
   it, but until the owner disables it, an anonymous session can still be minted manually. Against
   the reviewed rules such a session no longer reaches the contained P0 paths (chats,
   conversations, notifications, chat attachments, direct Storage writes), though it can still read
   its own Firebase-UID-scoped `users` document, and public storefront assets remain publicly
   readable — so the residual capability is small but not zero. Disabling the provider prevents
   **new** anonymous sign-ins; it does not by itself sign out existing sessions or revoke tokens.
   **Owner action** — sequence it after shipping the app build with `clearLegacyAnonymousSession()`;
   see the runbook §G.
3. ~~**The new rules are not deployed.**~~ → **RESOLVED.** The rules were
   deployed to `shoofha-d4705` and verified in the Firebase Console. Live
   unprivileged Client SDK smoke tests passed **13/13**. The default bucket is
   `shoofha-d4705.firebasestorage.app` and no additional bucket was found.
   **This was the highest-priority item and it is closed.**
4. **Firebase service-account keys still require rotation** (pre-existing, `SECURITY_BLOCKERS.md` #2).
   → Phase 2 completed the **audit**: no key was ever committed to git history,
   and the blast radius is a single Python service. Execution remains
   owner-only: [`../runbooks/FIREBASE_SERVICE_ACCOUNT_ROTATION.md`](../runbooks/FIREBASE_SERVICE_ACCOUNT_ROTATION.md).
5. ~~**Password mirroring into Firebase Auth persists.**~~ → **RESOLVED in
   Phase 2.** `mirrorEmailSignup` / `mirrorEmailLogin` removed; the .NET API is
   the only password store. Guarded by
   `test/security/no_password_mirroring_test.dart`. Note the previously
   *mirrored* Firebase user records still exist and are inert — deleting them is
   an owner decision: [`../architecture/AUTH_IDENTITY_TARGET_STATE.md`](../architecture/AUTH_IDENTITY_TARGET_STATE.md).
6. ~~**App Check is initialized but never enforced.**~~ → **Server-side
   verification implemented in Phase 2** (27 tests) and the client now attaches
   the token. Enforcement is deliberately **off** pending a staged rollout:
   [`APP_CHECK_ENFORCEMENT_PLAN.md`](APP_CHECK_ENFORCEMENT_PLAN.md).
7. ~~**`/upload/*` exists only in the Python service.**~~ → **CONFIRMED and
   addressed in Phase 2.** No .NET upload route existed at all, so every
   merchant upload was hitting a 404. An authorized .NET endpoint now exists
   (43 tests) and Flutter was migrated to it. The storage destination remains an
   owner decision: [`UPLOAD_SECURITY_REPORT.md`](UPLOAD_SECURITY_REPORT.md).
8. **UI containment states were not visually verified on a device** (no device available here).
9. **Pre-existing bug found, not fixed** (out of scope): `_friendlyCheckoutError` returns raw
   localization **keys** (`'store_not_verified'`) while `PremiumSnackBar` renders the string
   verbatim, so users see English snake_case instead of Arabic. Predates this work; flagged for
   Phase 2 rather than changing broad UX strings inside a security phase.

---

## 7. Decisions needed from the owner

| # | Decision | Blocking |
|---|---|---|
| **1** | **Verify and back up the currently deployed live rulesets, then deploy the reviewed rules.** The live rules have not been inspected; **if** they still match the open baseline, the confirmed exposure remains active. | Everything |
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

Plus the review-response commit (see §11).

**Merged into `main` via [PR #1](https://github.com/Hamza-sha/shoofha-app/pull/1) — merge commit
`e5e17d53a1597e7678c2247ee3ebea6bd7b4f738`. Rules deployment and application deployment both remain
PENDING; chat, electronic payment and direct Firebase uploads remain disabled; Phase 2 not started.**

---

## 11. Phase 1 code-review response (2026-07-26)

First review: **REQUEST CHANGES — KEEP AS DRAFT**. Five findings, all addressed in the single commit
`fix(review): address phase-1 security review findings`.

### C-1 — Doc status was stale
`HANDOFF_CURRENT_STATE.md` still said *"Not pushed, no PR, not merged"*. Corrected to state the
branch is pushed and Draft PR #1 is open, while remaining explicit that nothing is merged or
deployed. A duplicated UX2A heading (introduced when the Phase 1 section was inserted) was removed.

### C-2 — "Storage Rules cannot query Firestore" was factually wrong
**The reviewer is correct and I was wrong.** Firebase Storage Rules **do** support `firestore.get()`
and `firestore.exists()`. The claim appeared in `storage.rules` and in the report narrative.

Corrected everywhere to the accurate reasoning: Storage Rules *can* read Firestore, but the project
has no trustworthy, **server-managed** mapping document binding a Firebase UID to backend
user/store/product/conversation UUIDs. A lookup is only as good as the document it reads, and a
client-writable mapping would let a user grant themselves ownership. No trusted source exists, so
ownership still cannot be proven — **the fail-closed decision is unchanged**, but it now rests on
the real reason.

### C-3 — Legacy anonymous sessions were not cleaned up
Removing `signInAnonymously()` prevents **new** anonymous sessions, but Firebase persists the
session token on device: a user upgrading from an older build would keep a valid anonymous identity
indefinitely. Added `FirebaseAuthService.clearLegacyAnonymousSession()`, called after
`Firebase.initializeApp()` and before the services that may read Firebase identity.

Strictly scoped: signs out **only** when `currentUser.isAnonymous` is true; never signs out a real
user; never creates a session; never logs a UID or token; never throws, so startup cannot be
blocked. Returns a `LegacyAnonymousCleanupResult` enum rather than `void`/`bool` so a failure can
never be read as a completed cleanup.

Testability: the function takes an optional `AuthSessionGateway` abstraction exposing only
`currentUserIsAnonymous` and `signOut()` — deliberately **no** sign-in method, so "cleanup cannot
create a session" is a structural guarantee, not a convention. The real `FirebaseAuth` singleton is
resolved lazily, so tests never touch a Firebase project.

### C-4 — Avatar rules were create-only (a dead end)
Review correctly rejected create-only: a user could upload once and then never update or delete.
Chose **Option B — deny all avatar writes**, because re-investigation showed the feature does not
use Firebase Storage at all. `avatar_url` is a backend-owned Postgres column
(`Accounts.AvatarUrl` / `Users.AvatarUrl`, served by `AccountsController` / `UsersController`);
Flutter only reads it and renders it via `NetworkImage`, posting it back as a plain string
(`lib/core/api/account_api.dart:46`). Nothing writes to the `avatars/` Storage path.

Reads stay public so existing objects keep rendering. Any future avatar upload goes through a
backend-owned endpoint. Ten emulator tests now cover owner/non-owner create, update and delete, SVG,
oversize, and continued public readability. The now-unreferenced `isSignedIn` / `isAllowedImage` /
`underSize` helpers were removed rather than left as dead code, with a comment recording the MIME
allowlist and size cap to reinstate alongside any future write rule.

### C-5 — "fails the build" overstated (no CI exists)
The project has no GitHub Actions workflow. The claim in `firebase_auth_service.dart` was corrected
to *"fails when the Flutter test suite is run"*. No CI was added — that belongs to the release phase.

### Verification after the review fixes

| Command | Result |
|---|---|
| `git diff --check` | clean, exit 0 |
| `flutter analyze` | **20 issues — unchanged from baseline, 0 new** |
| `flutter test` | **65 / 65 passed** |
| `flutter test test/security/` | **36 / 36 passed** (was 29; +7 cleanup tests) |
| `cd firebase-tests && npm test` | **53 / 53 passed** (was 50; +3 net avatar tests) |
| `dotnet build` | succeeded — 0 errors, 1 pre-existing warning |
| `dotnet test` | **137 passed / 1 failed** — same pre-existing Postgres-dependent SignalR test |
