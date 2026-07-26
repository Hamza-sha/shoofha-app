# Phase 1 — Baseline Findings (P0 Security Containment)

**Baseline commit:** `3de2096076492a9919ddfa3e04dd8c373fe4f884` (verified — `git rev-parse HEAD` matched the expected baseline, working tree clean)
**Branch:** `fix/p0-security-containment-01` (created from `main`)
**Date:** 2026-07-26
**Scope:** Verification only. No source file was modified before this document was written.

The attached audit was treated as a starting point for investigation, not as fact.
Every finding below was re-derived from the code at the baseline commit.

## Toolchain actually available in this environment

| Tool | Version |
|---|---|
| Flutter | 3.38.3 (stable) |
| Dart | 3.10.1 |
| .NET SDK | 10.0.200-preview.0.26103.119 |
| Docker | 29.6.1 |
| Docker Compose | v5.2.0 |
| Node | v24.12.0 / npm 11.6.2 |
| Java | OpenJDK 21.0.8 LTS |
| firebase-tools | 15.15.0 |

Note: the repo targets **.NET 8**; only a **.NET 10 preview SDK** is installed. This affects
whether `dotnet build` / `dotnet test` can run — recorded in the Phase 1 report.

---

## The finding that determines every other decision

**There is no mapping — anywhere in the repository — between a Firebase Auth UID and a backend user/store UUID.**

Evidence:
- `lib/features/messages/application/messages_controller.dart:61,71-78` — the chat identity is
  `authNotifierProvider.user.id` (backend UUID) or `_myStoreId` (backend store UUID).
- `lib/core/services/firebase_chat_service.dart:68` — `participants: [userId, storeId]`, both backend UUIDs.
- A repo-wide search for `firebase_uid`, `FirebaseUid`, `createCustomToken`, `setCustomUserClaims`,
  `custom_token` returns **zero matches** in Flutter, .NET and Python.
- `firestore.rules:24-26` documents this itself: *"currently it stores backend UUIDs which don't match `request.auth.uid`"*.

**Consequence:** a genuine participant-scoped Firestore rule is **impossible to write today**.
Any `request.auth.uid in resource.data.participants` rule would compare two unrelated id
namespaces and deny every legitimate user while proving nothing about authorization — exactly the
"formal participant rule comparing non-matching identifiers" the task forbids.

**Therefore Phase 1 selects Option B — Fail-Closed Containment** for Firestore chat/messages/
notifications and for Firebase Storage writes.

Two facts make this containment **low-risk rather than feature-destroying**:
- `lib/core/services/firebase_storage_service.dart` has **zero callers** in `lib/` (verified by
  searching for `FirebaseStorageService.`). All real uploads go through the REST `UploadApi`
  (`lib/core/api/upload_api.dart` → `/upload/image`, `/upload/video`).
- The Firestore `notifications` and `users` collections are **never read or written by the Flutter
  client** (the only Firestore call sites in `lib/` are `firebase_chat_service.dart` and
  `messages_controller.dart`, which touch `chats/**` only).

---

## Findings table

### P0-SEC-001 — Firestore open to any signed-in user

| Field | Value |
|---|---|
| **Finding ID** | P0-SEC-001 |
| **Status** | **CONFIRMED** (and broader than reported) |
| **File path** | `firestore.rules` |
| **Exact line / symbol** | `:16` (`users` read), `:29` (`chats`), `:32` (`chats/{id}/messages`), `:37` (`conversations`), `:40` (`conversations/{id}/messages`), `:46` (`notifications`) |
| **Evidence** | `allow read, write: if isSignedIn();` on `chats/{chatId}`, its `messages` subcollection, the legacy `conversations/{convId}` tree, and `notifications/{notifId}`. `users/{userId}` additionally allows `read: if isSignedIn()` for **all** user profiles. |
| **Root cause** | Chat participants are backend UUIDs while `request.auth.uid` is a Firebase UID; no mapping exists, so the author widened the rule to "any signed-in user" as a stopgap (comment at `firestore.rules:24-28`). |
| **Security impact** | Any party who can obtain any Firebase session in the project can read and modify **every** conversation, every message, every notification, and read every user profile document. Combined with P0-SEC-002 ("any signed-in" ≈ anyone with the APK), this is unauthenticated-equivalent full read/write of all private messaging data. Also permits message tampering (`allow write` covers update of other users' messages) and denial-of-service by deletion. |
| **Minimal safe fix** | Deny `chats/**`, `conversations/**`, `notifications/**` outright; restrict `users/{userId}` to self-access only. Rely on the existing .NET `MessagesController` / `NotificationsController` for messaging. |
| **Final target fix** | Owner decision: either (a) issue Firebase **custom tokens** minted by .NET whose UID *is* the backend UUID (or which carry `account_id`/`store_id` custom claims), then write real participant rules; or (b) retire Firestore chat entirely in favour of .NET REST + SignalR. |
| **Required tests** | Emulator: unauthenticated read denied; authenticated non-participant read denied; authenticated non-participant message create denied; participant-shaped access still denied under containment; cross-user notification read denied; legacy `conversations` denied; self-profile read allowed, other-profile read denied. |
| **Rollback risk** | **Medium-High for the chat feature, low for data safety.** Firestore chat UI stops loading. Mitigated by the capability gate showing an explicit "unavailable" state instead of a spinner. Rollback = `git revert` the rules commit + `firebase deploy --only firestore:rules`. |
| **Owner decision required** | **YES** — choose the permanent chat owner (.NET SignalR vs Firebase custom auth). Phase 1 only contains. |

### P0-SEC-002 — Automatic anonymous Firebase sign-in at startup

| Field | Value |
|---|---|
| **Finding ID** | P0-SEC-002 |
| **Status** | **CONFIRMED** (three call sites, not one) |
| **File path** | `lib/main.dart`, `lib/core/services/firebase_auth_service.dart` |
| **Exact line / symbol** | `main.dart:45` — `FirebaseAuthService.ensureSignedIn()` inside the startup `Future.wait`; `firebase_auth_service.dart:16-25` — `ensureSignedIn()` → `signInAnonymously()`; **plus two undocumented fallbacks** at `firebase_auth_service.dart:118` (`mirrorEmailSignup` catch) and `:147` (`mirrorEmailLogin` catch). |
| **Evidence** | `main.dart:45` comment: *"Anonymous sign-in so Storage/Firestore rules pass"*. The catch-block fallbacks carry the comment *"Fallback: ensure signed in anonymously so storage works!"*. |
| **Root cause** | Anonymous auth exists **solely** to satisfy `request.auth != null` in the open rules of P0-SEC-001/003. It serves no product purpose. |
| **Security impact** | Turns the open rules into a fully public data breach: every install silently mints a valid Firebase identity at boot with no user action, so "signed-in only" grants nothing. Also inflates the Firebase user table and provides an anonymous write channel for abuse. |
| **Minimal safe fix** | Delete the startup call; delete the two catch-block fallbacks; delete `ensureSignedIn()` so it cannot be reintroduced by autocomplete. Startup must not be able to fail as a result. |
| **Final target fix** | Same — plus **disable the Anonymous provider in the Firebase console** (owner action; cannot be done from code). |
| **Required tests** | Static assertion test proving `signInAnonymously` / `ensureSignedIn` appear nowhere in `lib/`; confirms the startup path cannot create an anonymous user. |
| **Rollback risk** | **Low.** No feature depends on it once rules are fail-closed (Storage is dead code; chat is contained). |
| **Owner decision required** | Only the console-side provider disable. |

### P0-SEC-003 — Firebase Storage writable by any signed-in user

| Field | Value |
|---|---|
| **Finding ID** | P0-SEC-003 |
| **Status** | **CONFIRMED** (impact lower than audit implies — the code path is dead) |
| **File path** | `storage.rules` |
| **Exact line / symbol** | `:31` (`stores/{storeId}/**`), `:37` (`products/{productId}/**`), `:44-48` (`reels/{storeId}/{fileName}`), `:54-55` (`chat/{conversationId}/**`) |
| **Evidence** | Every write rule is `isSignedIn()` plus a MIME/size check only — no ownership predicate at all. `chat/**` write additionally has **no content-type restriction** (`:55` checks size only), allowing arbitrary file types including HTML/SVG served from a trusted bucket domain. `chat/**` read is any signed-in user. |
| **Root cause** | Same identity gap as P0-SEC-001: `storeId`/`productId`/`conversationId` in the path are backend UUIDs, unverifiable from `request.auth.uid`. |
| **Security impact** | Any signed-in party can overwrite any store's logo, any product's images, and any merchant's reel videos (brand defacement, offensive-content injection into a storefront), read all chat attachments, and upload arbitrary content types under the project's trusted domain. With P0-SEC-002 this is open to anyone with the app. |
| **Minimal safe fix** | Deny all writes to `stores/**`, `products/**`, `reels/**`, `chat/**`. Deny `chat/**` reads. Default-deny everything else. *(Amended after the Phase 1 code review: `avatars/**` writes are denied too — see the correction note below.)* |
| **Final target fix** | Server-issued signed upload URLs from .NET (or continue with the existing authenticated REST upload endpoint), with server-side MIME/size validation and ownership checks. |
| **Required tests** | Emulator: unauthenticated upload denied; non-owner store upload denied; non-owner product upload denied; reel upload denied; invalid MIME denied; oversized image denied; oversized video denied; unauthorized chat attachment denied; avatar create/update/delete denied for owner and non-owner alike; existing avatar objects still publicly readable; unknown path denied. |
| **Rollback risk** | **Very low.** `FirebaseStorageService` has zero callers in `lib/`; real uploads use `UploadApi` → REST. No user-visible behaviour changes. |
| **Owner decision required** | No — containment is safe. Signed-upload design is Phase 2+. |

### P0-PAY-CONTAINMENT — Stripe placeholder keys and a misleading payment path

| Field | Value |
|---|---|
| **Finding ID** | P0-PAY-CONTAINMENT |
| **Status** | **CONFIRMED** (and materially worse than reported) |
| **File path** | `lib/main.dart`, `shoofha-dotnet/WebApi/Controllers/OrdersController.cs`, `shoofha-dotnet/WebApi/Controllers/StripeWebhookController.cs`, `lib/core/services/stripe_service.dart`, `lib/features/commerce/presentation/screens/checkout_screen.dart` |
| **Exact line / symbol** | `main.dart:43` — `StripeService.init('pk_test_placeholder')`; `OrdersController.cs:233` — `_config["Stripe:SecretKey"] ?? "sk_test_placeholder"`; `StripeWebhookController.cs:30` — `_config["Stripe:WebhookSecret"] ?? "whsec_placeholder"`; `checkout_screen.dart:267-279`; `stripe_service.dart:26`. |
| **Evidence** | 1. The publishable key is a hardcoded literal placeholder, applied unconditionally in release builds. 2. `StripeService.presentPaymentSheet` POSTs to `/orders/create-payment-intent`, but `OrdersController` exposes only `[HttpGet]`, `[HttpGet("{id}")]` and `[HttpPost]` — **the route does not exist** (`docs/migration/API_PARITY_MATRIX.md:74` marks it MISSING). 3. The Visa branch therefore always 404s → `stripe_service.dart:65-68` swallows the exception and returns `false` → `checkout_screen.dart:274-278` `break`s → `placedOrderIds` is empty → `:313-317` returns **silently with no error shown to the user**. 4. The .NET intent path (in `POST /orders`) only fires when `payment_method == "card"`, but Flutter sends `"stripe"` (`checkout_screen.dart:288`) — so even if reached, no intent would be created. 5. Currency is hardcoded `"usd"` (`OrdersController.cs:239`) while prices are JOD. 6. The webhook falls back to a placeholder signing secret, so signature verification is not meaningfully enforced when unconfigured. |
| **Additional confirmed defect** | `checkout_screen.dart:291` — `res['order_number'] ?? _generateOrderId()` fabricates a client-side order id `SH-<millis>` (`:130-133`) and shows it on the success screen. This directly violates the CLAUDE.md rule *"Never return frontend-generated ids as real database ids (no fake order numbers)."* |
| **Root cause** | An incomplete Stripe integration was wired into production UI behind placeholder credentials, with `?? "placeholder"` fallbacks masking missing configuration instead of failing fast. |
| **Security impact** | Placeholder secrets in source; a release build initializes a payment SDK with an invalid key; webhook signature verification is defeated when the secret is unset (forged `payment_intent.succeeded` could mark arbitrary orders paid); the user is offered "Visa" as a real option and gets a silent dead end; a fabricated order number can be shown as if it were a real order. |
| **Minimal safe fix** | Remove the literal key; load the publishable key from `--dart-define=STRIPE_PUBLISHABLE_KEY`; skip Stripe init entirely when absent/invalid; hard-disable electronic payment in the checkout UI behind a capability gate with an explicit Arabic "unavailable" message; remove the fake order-id fallback; replace the .NET `??` placeholder fallbacks with fail-closed behaviour (503 / reject) so a missing secret never silently degrades. |
| **Final target fix** | Phase 3: implement the real payment cycle — correct route, JOD currency support verification, idempotency, webhook reconciliation with a verified signing secret, and a consistent `payment_method` vocabulary. |
| **Required tests** | Dart test asserting no `pk_test`/`pk_live` literal in `lib/` and that the gate defaults to disabled in release; .NET test asserting a missing Stripe secret does not fall back to a placeholder. |
| **Rollback risk** | **Low.** The Visa path is already non-functional (404), so disabling it removes a broken option rather than a working one. COD is untouched. |
| **Owner decision required** | **YES** — provide a real publishable key + confirm Stripe JOD support before any re-enable. Phase 1 does not re-enable. |

---

## Additional verified observations (recorded, not all fixed in Phase 1)

| # | Observation | File / line | Status | Phase |
|---|---|---|---|---|
| A-1 | Backend password is mirrored into Firebase Auth in plaintext, creating a second credential store that goes stale. | `firebase_auth_service.dart:96-99,108,135,139` | Confirmed (already known — SECURITY_BLOCKERS #13) | Phase 2 (touches login UX) |
| A-2 | App Check is genuinely activated (Play Integrity / DeviceCheck in release, debug provider in debug) — **not** cosmetic. But no code path enforces an App Check token, and .NET never validates one. | `lib/core/services/app_check_service.dart:12-24` | **Partially false positive** — initialization is real; enforcement is absent | Phase 2 |
| A-3 | `/upload/image` and `/upload/video` exist **only in the Python service** (`backend/app/api/routes/upload.py:11`); no `UploadController` exists in .NET. Flutter's `UploadApi` targets the .NET base URL. | `lib/core/api/upload_api.dart:11,16` | Confirmed parity gap | Phase 2 (API parity) |
| A-4 | `firebase_options.dart` contains `appId: '…:web:placeholder'` and `'…:ios:placeholder'`. These are Firebase **app ids**, not secrets, but web/iOS Firebase init would fail. | `lib/firebase_options.dart:43,60` | Confirmed, non-secret | Phase 2 |
| A-5 | Startup wraps all Firebase init in one `try/catch` that only `debugPrint`s — a failed App Check or Remote Config init is invisible. | `lib/main.dart:32-50` | Confirmed | Partially addressed in Phase 1 |
| A-6 | `firebase.json` declares no emulator configuration, so rules tests have nothing to run against. | `firebase.json` | Confirmed gap | Fixed in Phase 1 |

## Explicitly checked and NOT found (no action)

- No `sk_live`/`pk_live` literal anywhere in the repository.
- No Firebase service-account JSON tracked by git (confirmed previously in SECURITY_BLOCKERS #2; rotation remains an owner action).
- No alternative/legacy Firestore rules file beyond `firestore.rules`.
- No Firestore write to `notifications` or `users` from the Flutter client — those collections are open but unused.

## Correction issued after the Phase 1 code review (2026-07-26)

Two statements in the original version of this document were wrong or became outdated. They are
corrected here rather than silently rewritten, so the record of what changed is preserved.

**C-1 — Storage Rules *can* read Firestore.**
An earlier revision of this document and of `storage.rules` claimed that Firebase Storage Rules
"cannot query Firestore". **That is incorrect.** Storage Rules support `firestore.get()` and
`firestore.exists()`, so a cross-service lookup is technically available.

The corrected reasoning, which does **not** change the fail-closed decision:

> Storage Rules can read Firestore documents, but the project does not currently contain a
> trustworthy, server-managed mapping document linking a Firebase UID to the backend
> user / store / product / conversation UUIDs it owns. A lookup is only as trustworthy as the
> document it reads, and a client-writable mapping would be worthless — a user could simply grant
> themselves ownership. With no server-owned mapping to consult, there is no trusted source on
> which the rules can base an ownership proof, so containment stands.

The same applies to the Firestore rules: the blocker is the **absence of a server-managed identity
binding**, not a platform limitation.

**C-2 — `avatars/**` is now fully contained (Option B).**
The original fix kept a create-only write rule on `avatars/{userId}`, reasoning that the path
segment is a Firebase UID so ownership is genuinely provable there. Review correctly rejected
create-only as a dead end: a user could upload once and then never change or delete their picture.

Re-investigation showed the feature does not use Firebase Storage at all — `avatar_url` is a
backend-owned string column (`Accounts.AvatarUrl` / `Users.AvatarUrl`, served by
`AccountsController` / `UsersController`); Flutter only reads it and renders it via `NetworkImage`,
and posts it back as a plain string (`lib/core/api/account_api.dart:46`). Nothing writes to the
`avatars/` Storage path. **Decision: deny all avatar writes**; reads stay public so any existing
objects keep rendering. Any future avatar upload goes through a backend-owned endpoint.

## Decision recorded before implementation

Firestore and Storage both go to **Option B (Fail-Closed Containment)**, because the Firebase-UID ↔
backend-UUID mapping required for Option A does not exist and cannot be created within Phase 1
scope (it requires a .NET custom-token minting endpoint — an architectural change needing owner
approval). Containment is paired with capability gates so the UI states the feature is unavailable
rather than failing silently.
