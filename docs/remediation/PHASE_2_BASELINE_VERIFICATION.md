# Phase 2 — Verified Baseline (pre-change)

Recorded **before** any Phase 2 code change, so every later claim can be diffed
against a measured starting point rather than an assumption.

* Branch created: `phase2/identity-api-parity-release-readiness`
* Created from: `2b93c9d4681e70590e115fcae4749f7207152f3a` (`main`, == `origin/main`)
* Working tree at branch creation: clean
* Checkout: `D:\user\Desktop\shoofha-phase1-deploy-clean` (the clean deployment checkout)
* Nothing pushed. No deployment performed. No Firebase Console setting changed.

---

## 1. Repository state verification

| Check | Result |
| --- | --- |
| `git status --short` | clean |
| `git branch --show-current` | `main` → new branch `phase2/identity-api-parity-release-readiness` |
| `git rev-parse HEAD` | `2b93c9d4681e70590e115fcae4749f7207152f3a` |
| `git rev-parse origin/main` | `2b93c9d4681e70590e115fcae4749f7207152f3a` (identical) |
| `git rev-list --left-right --count HEAD...origin/main` | `0  0` — neither ahead nor behind |
| `git remote -v` | `origin  https://github.com/Hamza-sha/shoofha-app.git` |
| Local branches | only `main` (the broken `antigravity/*` refs belong to the other checkout and were not touched) |

### Secret hygiene

| Check | Result |
| --- | --- |
| Tracked files matching `serviceAccount\|credential\|secret\|\.pem\|\.p12\|\.jks\|keystore\|^\.env$` | only `.env.example` and `backend/.env.example` (documentation templates, no values) |
| Service-account JSON in the working tree | none found |
| Local backup copies of rules files | none found |
| `.gitignore` coverage | `.env`, `backend/.env`, `firebase-service-account.json`, `*firebase-adminsdk*.json`, `android/key.properties`, `*.jks`, `*.keystore`, `backend/*.db` — all ignored |

The only non-clean path observed during the session was
`.claude/settings.local.json`, which is Claude Code's own local tool-permission
file, not project code. It is not part of this work.

### Committed rules are still the fail-closed versions

| File | Verified content |
| --- | --- |
| `firestore.rules` | `users/{userId}` self-access only; `chats/**`, `conversations/**`, `notifications/**` → `allow read, write: if false`; default deny `match /{document=**}` |
| `storage.rules` | `stores/**`, `products/**`, `reels/**`, `avatars/**` → `read: if true`, `write: if false`; `chat/**` → `read, write: if false`; default deny |
| `.firebaserc` | `"default": "shoofha-d4705"` |
| `firebase.json` | `storage.rules` + `firestore.rules` wired; emulators firestore `8181`, storage `9199` |

No broad `request.auth != null` read/write rule exists in either file.

---

## 2. Toolchain actually used

| Tool | Version / path |
| --- | --- |
| Flutter | `D:\flutter\bin\flutter.bat` |
| .NET SDK | **`10.0.200-preview.0.26103.119`** — the only SDK installed |
| .NET runtime | `Microsoft.NETCore.App 8.0.23`, `Microsoft.AspNetCore.App 8.0.23` present |
| Target framework | `net8.0` (`shoofha-dotnet/Shoofha.WebApi.csproj`) |
| Node / npm | `C:\Program Files\nodejs` |
| firebase-tools | installed (used only against local emulators) |

**Environment deviation, recorded honestly:** the task asked for a real .NET 8
SDK. No .NET 8 SDK is installed on this machine — only the .NET 10 preview SDK.
The projects still *target* `net8.0` and the .NET 8 runtime packs are present, so
`dotnet build` and `dotnet test` both compiled and ran against `net8.0`
(`Shoofha.Tests.dll (net8.0)` appears in the test output). This is a build-host
difference, not a target-framework change. CI is pinned to .NET 8 so the
authoritative gate does not inherit this deviation.

---

## 3. Baseline test results (all actually executed)

### Flutter

| Command | Exit | Result |
| --- | --- | --- |
| `flutter pub get` | 0 | dependencies resolved; 97 packages have newer versions held back by constraints |
| `flutter analyze` | 1 | **23 issues, 0 errors** (see §3.1) |
| `flutter test` | 0 | **65 / 65 passed** |
| `flutter test test/security/` | 0 | **36 / 36 passed** — confirms the claimed 36/36 |

#### 3.1 `flutter analyze` — 23 issues, none an error

| Severity | Count | Detail |
| --- | --- | --- |
| warning | 4 | 3 × missing asset directory (`assets/brand/`, `assets/images/`, `assets/icons/` — `pubspec.yaml:61-63`); 1 × unused import `shared_preferences` in `lib/core/api/upload_api.dart:5` |
| warning | 2 | unused import `manage_accounts_screen.dart` (`settings_screen.dart:11`); unused import `shoofha_chips_badges.dart` (`test/ux2a_design_system_test.dart:7`) |
| info | 4 | `avoid_print` in `lib/core/api/auth_api.dart:43,49,69,75` |
| info | 7 | `unnecessary_import` of `app_colors.dart` where `design_system.dart` already provides it |
| info | 4 | `use_build_context_synchronously` (`chat_screen.dart:530`, `store_profile_screen.dart:200,215,219`) |
| info | 2 | `unnecessary_underscores` |
| info | 1 | `deprecated_member_use` — `activeColor` → `activeThumbColor` |

There are **zero compile errors**; the non-zero exit code is purely the presence
of lints.

### Firebase rules (emulator)

| Command | Exit | Result |
| --- | --- | --- |
| `npm ci` | 0 | clean install |
| `npm test` | 0 | **53 / 53 passed**, 2 test files — confirms the claimed 53/53 |
| `npm audit` | 1 | 5 vulnerabilities (1 critical, 1 high, 3 moderate) — see §3.2 |

The `PERMISSION_DENIED` lines in the emulator log are the **expected** output of
deny-assertion tests, not failures.

#### 3.2 npm audit classification

All 5 advisories sit in one dependency chain: `esbuild` → `vite` →
`@vitest/mocker` / `vite-node` → `vitest`.

* **Production relevance: none.** `firebase-tests` is a `devDependencies`-only
  test harness for the security rules. It ships in no application artifact —
  not the Flutter app, not the .NET API, not any container image.
* The headline advisory (`GHSA-67mh-4wv8-2f99`, esbuild) is a **dev-server**
  issue: it lets a website send requests to a running esbuild dev server. No
  esbuild dev server is ever started here; `vitest` runs headless against local
  emulators.
* `npm audit fix --force` would install `vitest@4.1.10` — a **breaking major
  bump**, and it is explicitly forbidden by the task rules. Not run.

### .NET

| Command | Exit | Result |
| --- | --- | --- |
| `dotnet build` | 0 | build succeeded |
| `dotnet test` | 1 | **137 passed, 1 failed, 0 skipped, 138 total** |

#### 3.3 The single .NET failure — proven to be missing infrastructure

Failing test: `Shoofha.Tests.SignalREndToEndTests.SignalR_Client_HubConnection_Protocol_Negotiation_Test`

Captured error:

```
Npgsql.NpgsqlException : Failed to connect to 127.0.0.1:5432
---- System.Net.Sockets.SocketException : No connection could be made
     because the target machine actively refused it.
```

Stack path, abbreviated:

```
Hangfire.PostgreSql.PostgreSqlStorage.CreateAndOpenConnection()
  → Program.cs:114   (UsePostgreSqlStorage)
  → Program.cs:324   (UseHangfireDashboard)
  → WebApplicationFactory.EnsureServer()
  → SignalREndToEndTests.cs:399
```

**Classification: missing infrastructure — NOT a code regression.**

The evidence is unambiguous: the test never reaches any SignalR assertion. It
fails while `WebApplicationFactory` is still *starting the host*, because
`UseHangfireDashboard` forces Hangfire's PostgreSQL storage to open a real
connection to `127.0.0.1:5432`, and no PostgreSQL server is running on this
machine. The failure is in host construction, not in hub code, protocol
negotiation, or authorization. The other 137 tests — including
`MessagingTests`, `ProductsAuthzTests`, `CheckoutAndHardeningTests` and
`BuyerScopeTests` — pass without a database because they do not spin up the full
host.

This is a pre-existing environmental limitation, reproducible on any machine
without PostgreSQL, and it is not caused by and not affected by Phase 2 work.

---

## 4. Baseline summary table

| Suite | Baseline result | Classification |
| --- | --- | --- |
| `flutter analyze` | 23 issues, 0 errors | pre-existing lint debt |
| `flutter test` | 65 / 65 pass | green |
| `flutter test test/security/` | 36 / 36 pass | green — matches claim |
| firebase-tests `npm test` | 53 / 53 pass | green — matches claim |
| `npm audit` (firebase-tests) | 5 vulns, dev-only | pre-existing, non-production |
| `dotnet build` | success | green |
| `dotnet test` | 137 / 138 pass | 1 failure = missing PostgreSQL infrastructure |

---

## 5. Verified current-state findings (evidence-based, pre-change)

Each finding below was confirmed by reading the actual runtime path, not by the
presence of a file.

### F-1 — No upload endpoint exists on the .NET API (release blocker)

* `lib/core/api/upload_api.dart:11,16` posts to `/upload/image` and
  `/upload/video` on `ApiClient.baseUrl`, which is the **.NET** API.
* Searching every `.cs` file under `shoofha-dotnet/` for an upload route returns
  **no match**. `OrdersController` aside, the only routes in the project are the
  22 controllers listed in `WebApi/Controllers/`, and none serves `/upload/*`.
* `IStorageService` **is** registered (`Program.cs:68`) and **is** injected into
  `StoresController` (`StoresController.cs:24,30`) — but
  `UploadFileAsync`/`DeleteFileAsync` are **never called anywhere**. The service
  is wired and dead.
* Consequence: every real upload call — merchant add-product
  (`add_product_screen.dart:141`), add-reel (`add_reel_screen.dart:101`), order
  review video (`orders_list_screen.dart:679`) and store verification
  (`store_verification_screen.dart:126,127`) — hits a route that does not exist.

**Authoritative-backend evidence conflict, flagged rather than assumed:** the
only storage implementation in .NET is
`Infrastructure/Services/CloudflareR2StorageService.cs`, which writes to
Cloudflare R2 and returns `CloudflareR2:PublicUrl` (default
`https://cdn.shoofha.com`). The Python service writes to either local disk or
the Firebase bucket. So the repository contains **three** candidate storage
destinations and the task brief names a fourth expectation
(`shoofha-d4705.firebasestorage.app`). This is an owner decision and is
documented in the upload report rather than silently resolved.

### F-2 — Python upload route is the only implementation, and it is unsafe

`backend/app/api/routes/upload.py`:

* `ALLOWED_IMAGE_TYPES` (line 14) and `ALLOWED_VIDEO_TYPES` (line 15) are
  **defined and never used**. There is no MIME allowlist enforcement at all.
* Extension is derived from the **client-supplied** `file.content_type` via
  `mimetypes.guess_extension` (lines 40, 107). No magic-byte / signature check.
* The file is written to disk **in full** (lines 56-57, 123-124) *before* the
  size check (lines 62-66, 129-133) — an unauthenticated-size disk-fill path
  bounded only by the rate limit.
* `blob.make_public()` (lines 74, 180) makes every uploaded object world
  readable. Store-verification uploads carry a **commercial register and a
  national ID** (`store_verification_screen.dart:126,127`), so KYC documents
  would become public objects.
* No ownership check: any authenticated user may upload anything for any store.
* Internal exception text is returned to the client (lines 86, 172, 192:
  `detail=f"...{str(e)}"`), contrary to the `CLAUDE.md` rule against leaking
  internal exception details.

### F-3 — Password mirroring into Firebase Auth is live

* `lib/core/services/firebase_auth_service.dart:166` `mirrorEmailSignup` and
  `:209` `mirrorEmailLogin` send the user's **raw password** to Firebase Auth
  via `createUserWithEmailAndPassword` / `signInWithEmailAndPassword`.
* Callers: `lib/features/auth/application/auth_notifier.dart:183` (login) and
  `:236` (signup).
* Both swallow all failures (`catch (e) { debugPrint(...) }`), so the two
  credential stores can silently diverge.
* `firebase_auth_service.dart:184` logs `cred.user?.uid` —
  **a UID in a log line**, which the Phase 2 rules forbid.

### F-4 — App Check is decorative

* `AppCheckService.initialize()` is called (`main.dart:51`).
* `AppCheckService.getToken()` (`app_check_service.dart:27`) has **zero
  callers** — verified across all of `lib/`.
* No App Check token is attached to any request: `ApiClient` sends only
  `Authorization: Bearer` (`api_client.dart:93`), and `UploadApi` likewise
  (`upload_api.dart:52`).
* No server-side App Check verification exists in .NET or Python.

Net effect: App Check currently provides **no backend protection whatsoever**.

### F-5 — Electronic payment cycle is incomplete in four distinct ways

1. **Missing route.** `StripeService.presentPaymentSheet` posts to
   `/orders/create-payment-intent` (`stripe_service.dart:92`). Searching all
   .NET sources for `create-payment-intent` returns **no match**.
   `OrdersController` exposes only `[HttpGet]`, `[HttpGet("{id}")]` and
   `[HttpPost]`.
2. **Currency mismatch.** `OrdersController.cs:253` hardcodes
   `Currency = "usd"` while the same order row is written with
   `Currency = "JOD"` (line 178) and `Amount = (long)(order.Total * 100)`
   (line 252). A JOD total would be charged as USD cents.
3. **Vocabulary mismatch — three vocabularies.** Flutter sends `'stripe'` or
   `'cod'` (`checkout_screen.dart:291`); `OrdersController.cs:230` branches on
   `== "card"`; `OrderDtos.cs:20` defaults to `"cash_on_delivery"`;
   `CheckoutDtos.cs:26` defaults to `"cod"`.
4. **No idempotency key** on `PaymentIntentCreateOptions`
   (`OrdersController.cs:250-260`), and the webhook
   (`StripeWebhookController.cs`) handles only `payment_intent.succeeded` — no
   failure, refund, dedup-by-event-id, amount verification, or out-of-order
   handling.

**COD is unaffected and safe.** Because Flutter sends `'cod'` and the card
branch requires `"card"`, the Stripe branch is never entered for a COD order.
`POST /orders` is server-authoritative for money: unit price comes from the
database (`OrdersController.cs:199`), the delivery fee from configuration
(line 164, never from the client), and the total is computed server-side
(line 220). The order id is generated by the database
(`await _db.SaveChangesAsync(); // Generates order ID`, line 187).

### F-6 — Checkout error surfaces a raw localization key

`lib/features/commerce/presentation/screens/checkout_screen.dart:373` returns
the bare string `'store_not_verified'`, and line 352 passes
`_friendlyCheckoutError(e)` straight into `PremiumSnackBar.show(...)`. The
translation exists but is never looked up
(`app_localizations.dart:440` → `'هذا المتجر لم يكتمل توثيقه — لا يمكن استلام الطلب الآن'`),
so the user sees the identifier instead of Arabic text.

### F-7 — Confirmed-good behaviours (no change required)

| Behaviour | Evidence |
| --- | --- |
| No anonymous sign-in anywhere in `lib/` | `signInAnonymously` appears only in comments and in the guard test `test/security/no_anonymous_auth_test.dart` |
| Legacy anonymous cleanup runs correctly at startup | `main.dart:46` awaits `clearLegacyAnonymousSession()` after `Firebase.initializeApp` and before other Firebase services |
| Cleanup is correctly scoped | `firebase_auth_service.dart:82-106` signs out only when `isAnonymous == true`; returns `keptAuthenticated` for real users; `noSession` when none; never creates a session; never throws; reports `failed` rather than a false success |
| Card payment is gated closed | `FeatureGates.electronicPaymentsEnabled = false` (`feature_gates.dart:70`); `checkout_screen.dart:793,797` disables the Visa tile; `StripeService.presentPaymentSheet` throws `PaymentUnavailableException` **before** any network call (`stripe_service.dart:84-88`) |
| Webhook refuses placeholder secrets | `StripeWebhookController.cs:36-42` returns 503 when the signing secret is missing or contains `placeholder` |
| Order pricing/ids are server-authoritative | see F-5 |

---

## 6. What this baseline does **not** claim

* It does not re-verify the live Firebase Console state; that was verified in
  Phase 1 and is recorded in the Phase 1 documents. Nothing in Phase 2 has
  re-deployed or altered live rules.
* It does not claim any application build has been released. None has.
* It does not claim the Anonymous provider has been disabled. It is still
  enabled, by instruction.
* No Firebase user was deleted and no token was revoked.
