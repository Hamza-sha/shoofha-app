# Phase 2 — Identity, API parity and release readiness

* **Date:** 2026-07-26
* **Branch:** `phase2/identity-api-parity-release-readiness` (from `2b93c9d` == `origin/main`)
* **Status:** local only — **nothing pushed, merged, released or deployed**

---

## 1. Executive summary

Phase 1 closed the Firebase exposure and the rules are now **deployed and
Console-verified**. Phase 2 addressed the functional and security debt behind
that containment.

**Three findings changed the picture materially:**

1. **No upload endpoint existed on the .NET API at all.** Not a mismatch — a
   404. `IStorageService` was registered and injected but never called. Every
   merchant upload (product images, reels, review videos, KYC documents) was
   broken.
2. **App Check protected nothing.** `getToken()` had zero callers, no request
   carried a token, and no server verified one.
3. **The .NET push-notification sender was a mock that reported success**, using
   a literal `"mock_fcm_access_token_via_oauth"` bearer token.

Plus two money bugs in a single expression, and a payment-method vocabulary
mismatch that made COD work *by accident*.

**Resolved:** upload endpoint + client migration, password mirroring removal,
App Check verification, payment correctness, push-notification honesty, checkout
localization, asset/lint hygiene, CI, and the full documentation set.

**Contained but not solved:** chat (owner ADR), card payments (10 gates), KYC
upload (needs private storage), push notifications (needs a credential).

**Blocked on owner:** storage destination, service-account rotation, Anonymous
provider disable, Stripe test credentials, App Check project number.

---

## 2. Baseline vs final

| Suite | Baseline | Final | Δ |
| --- | --- | --- | --- |
| `flutter analyze` | 23 issues (4 warnings) | **13 issues, 0 warnings, 0 errors** | −10 |
| `flutter test` | 65 / 65 | **75 / 75** | +10 |
| `flutter test test/security/` | 36 / 36 | **42 / 42** | +6 |
| firebase-tests `npm test` | 53 / 53 | **53 / 53** | — |
| `dotnet build` | success | **success** | no new warnings |
| `dotnet test` | 137 / 138 | **237 / 238** | +100 |

**Total new automated tests: 116** (10 Flutter + 106 .NET).

The single .NET failure is the same one throughout:
`SignalREndToEndTests.SignalR_Client_HubConnection_Protocol_Negotiation_Test`,
which dies in host startup at Hangfire's `UsePostgreSqlStorage` with
`Failed to connect to 127.0.0.1:5432`. **Missing infrastructure, not a code
regression** — it never reaches a SignalR assertion.

---

## 3. Findings and disposition

| ID | Finding | Disposition |
| --- | --- | --- |
| F-1 | No .NET upload route; `IStorageService` wired and dead | **FIXED** — `UploadController` + 43 tests |
| F-2 | Python upload unsafe (no MIME allowlist enforced, client-controlled extension, disk write before size check, `make_public()` on KYC, no ownership, leaked exceptions) | **REPLACED** by the .NET endpoint. Python route should now be retired |
| F-3 | Password mirroring into Firebase Auth; UID logged | **FIXED** — removed + 6 guard tests |
| F-4 | App Check decorative | **FIXED** — verification + client attachment + 27 tests; enforcement off |
| F-5 | Payment: missing route, `usd` hardcoded, 3 vocabularies, no idempotency, thin webhook | **PARTLY FIXED** — currency/vocabulary/idempotency/webhook fixed; route contract and 9 other gates open |
| F-6 | Checkout showed raw localization keys | **FIXED** + 4 tests |
| F-7 | Confirmed-good behaviours (no anon sign-in, cleanup scoped, gates closed, server-authoritative pricing/ids) | **VERIFIED, unchanged** |
| **F-8** | **NEW: .NET FCM sender was a mock reporting success** | **FIXED** — now fails honestly; still unimplemented |
| **F-9** | **NEW: money stored as `double`, not `decimal`** | **REPORTED** — needs an EF migration; no database available |
| **F-10** | **NEW: `message_api.dart` is dead code and its routes don't match .NET** | **DOCUMENTED** in the chat ADR |
| **F-11** | **NEW: `realtime_service.dart` is a partial hand-rolled SignalR client** | **DOCUMENTED** in the chat ADR |
| **F-12** | **NEW: upload rate limiting not ported from Python** | **REPORTED** — release gate B7 |

---

## 4. Firebase platform configuration

Because Phase 1's bucket verification is closed, the `firebase_options.dart`
question is now answerable:

* Default bucket: **`shoofha-d4705.firebasestorage.app`**, confirmed.
* **No additional bucket exists.**
* Therefore the `…appspot.com` value in the **web** block is a **stale /
  placeholder** entry, not a second live bucket.

**No Firebase configuration value was invented.** Web and iOS platform
registration, if those platforms are ever targeted, is owner work: the real app
IDs must come from the Firebase Console. The app currently ships Android-first
(`google-services.json` present and consistent).

---

## 5. npm vulnerability triage (firebase-tests)

5 advisories (1 critical, 1 high, 3 moderate), all in one chain:
`esbuild → vite → @vitest/mocker` / `vite-node → vitest`.

* **Production relevance: none.** `firebase-tests` is a `devDependencies`-only
  harness that ships in no artifact — not the Flutter app, not the .NET API, not
  any container image.
* The headline advisory (esbuild, `GHSA-67mh-4wv8-2f99`) is a **dev-server**
  issue. No esbuild dev server is ever started; `vitest` runs headless against
  local emulators.
* `npm audit fix --force` would install **`vitest@4` (breaking major)** and is
  explicitly forbidden. **Not run.**
* **Decision: accept and report.** CI uploads the audit as an artifact and never
  fails on it. Rules tests stay green at 53/53.

Upgrading `vitest` to v4 is a discretionary future task, and it must be verified
against the emulator suite because it is a breaking change.

---

## 6. Owner approval gates

| # | Gate | Blocks |
| --- | --- | --- |
| G1 | **Storage destination** — R2 vs Firebase Storage | All upload verification |
| G2 | **Private storage** for KYC and chat attachments | Store verification flow |
| G3 | **Chat architecture** — ADR Option A vs B vs defer | All chat work |
| G4 | **Firebase user cleanup** — delete inert mirrored users? | Nothing functional |
| G5 | **Anonymous provider disable** — after a client rollout | Auth cleanup completion |
| G6 | **Service-account rotation** (or eliminating the need) | Credential hygiene |
| G7 | **App Check** — project number, then monitor → enforce | App Check value |
| G8 | **Stripe test credentials + JOD capability + rounding policy** | Card payments |

---

## 7. Explicit confirmations

* **No deployment performed.**
* **No Firebase Console setting changed.**
* **No Anonymous provider change** — still enabled.
* **No Firebase user deleted.**
* **No token revoked.**
* **No secret created, requested, printed or exposed.**
* **No push, merge, PR, GitHub comment or release.**
* **No live rule weakened** — `firestore.rules` and `storage.rules` are
  byte-identical to `origin/main`.
* **COD preserved and verified.**
* **Card payments remained disabled** — `electronicPaymentsEnabled = false`,
  CI-enforced.
* The older checkout `D:\user\Desktop\shoofhaclaudeversion` was **not touched**;
  its broken `antigravity/*` refs were not deleted, repaired, reset or altered.
