# App Check enforcement plan

* **Date:** 2026-07-26
* **Status:** verification implemented · **enforcement OFF** · owner approval required to enable
* **Firebase project:** `shoofha-d4705`

---

## 1. What was wrong

App Check was initialized in the client and did nothing.

| Fact | Evidence |
| --- | --- |
| `AppCheckService.initialize()` was called | `main.dart:51` |
| `AppCheckService.getToken()` had **zero callers** | verified across all of `lib/` |
| No token was attached to any request | `ApiClient._headers` sent only `Authorization` and `X-Shoofha-Account-Id` |
| No server-side verification existed | no App Check code in .NET or Python |

Net effect: **no backend protection whatsoever.** Initializing an attestation SDK
without server-side verification only looks like a control.

---

## 2. What was implemented

### Server (.NET)

| Component | Role |
| --- | --- |
| `IAppCheckTokenVerifier` / `AppCheckResult` | typed verification outcome with a specific failure reason |
| `FirebaseAppCheckTokenVerifier` | validates RS256 against Google's JWKS: issuer, audience, lifetime, signature |
| `IAppCheckKeyProvider` / `FirebaseAppCheckKeyProvider` | JWKS fetch + cache, falls back to the last good key set on fetch failure |
| `AppCheckOptions` | configuration, **inert by default** |
| `AppCheckMiddleware` | enforcement point, after `UseAuthentication`, before `UseAuthorization` |

Hardening details:

* `ValidAlgorithms` pinned to RS256 — blocks `alg: none` and HMAC confusion.
* The rejection response is generic (`APP_CHECK_REQUIRED`). The specific failure
  goes to the server log only, so the endpoint cannot be used as an oracle for
  forging tokens.
* Optional single-use enforcement keyed on a **SHA-256 hash** of the token, so a
  cache dump cannot leak a usable credential.
* Production **never** honours the development bypass — that check is on
  `IHostEnvironment`, not on a flag, so a stray `true` in a production config
  cannot become a global bypass.

### Client (Flutter)

* `ApiClient` attaches `X-Firebase-AppCheck` via an **injected callback**
  (`appCheckTokenProvider`, wired in `main.dart`), so `ApiClient` keeps no
  Firebase dependency — `FirebaseAppCheck.instance` throws without an
  initialized app, which would force a Firebase runtime on every unit test that
  touches `ApiClient`.
* `UploadApi` attaches it too: it builds its own multipart request, and uploads
  are the most abusable endpoints.
* Both are **best-effort**. Attestation legitimately fails offline, on
  emulators, and where Play Integrity is unavailable. An attestation problem must
  never stop a user browsing or paying. Never logged.

---

## 3. Current configuration — deliberately inert

```jsonc
"AppCheck": {
  "Enabled": false,                 // middleware is a no-op
  "Enforce": false,                 // even when enabled, rejects nothing
  "ProjectNumber": "",              // owner-supplied; no default
  "RejectReplayedTokens": false
}
```

A test (`Default_options_are_inert`) asserts these defaults, so a flip cannot
land unnoticed.

**Why enforcement must not be enabled yet:** no released build sends an App
Check token. Enabling `Enforce` before a client rollout would reject **every
existing install**.

---

## 4. Exempt paths

| Path prefix | Why |
| --- | --- |
| `/health`, `/metrics` | infrastructure probes, not app traffic |
| `/hangfire`, `/swagger` | operator surfaces |
| `/api/v1/payments/webhook` | **server-to-server**; Stripe cannot attest, and enforcing here would break payment reconciliation |
| `/api/v1/auth` | a client must be able to sign in and recover even if attestation is failing — otherwise an App Check outage becomes a total lockout with no way back |

The auth exemption is a deliberate availability trade-off. Auth endpoints keep
their own rate limiting and OTP attempt limits.

---

## 5. Staged rollout — owner-executed

### Prerequisites

- [ ] Firebase Console → App Check: register the Android app with **Play
      Integrity** and the iOS app with **DeviceCheck/App Attest**
- [ ] Obtain the Firebase **project NUMBER** (not the project id)
- [ ] Decide the debug-token policy for QA devices

### Stage 0 — configure, still inert

```jsonc
"AppCheck": { "Enabled": false, "Enforce": false, "ProjectNumber": "<number>" }
```

Deploy. Confirm no behaviour change.

### Stage 1 — monitor mode

```jsonc
"AppCheck": { "Enabled": true, "Enforce": false, "ProjectNumber": "<number>" }
```

Verification runs; failures are logged; **nothing is rejected**.

Watch for at least one full release cycle:

* rate of `App Check ... (monitor mode — request allowed)` log lines
* the failure mix (`Missing` vs `Expired` vs `WrongAudience`)
* `Missing` should fall as the new client rolls out

**Exit criterion:** `Missing` is confined to the residual population of old
installs, and no unexplained `InvalidSignature` / `WrongAudience` volume.

### Stage 2 — enforce

Only when Stage 1 is clean **and** client adoption is high enough that the
owner accepts cutting off the remainder.

```jsonc
"AppCheck": { "Enabled": true, "Enforce": true, "ProjectNumber": "<number>" }
```

Monitor 401 rates closely. Rollback is a single flag: `Enforce: false`.

### Stage 3 — optional replay protection

```jsonc
"RejectReplayedTokens": true
```

**Do not enable before verifying the client fetches a fresh token per request.**
The current client does not, so enabling this now would break legitimate traffic.

---

## 6. Tests — 27, all passing

`shoofha-dotnet.Tests/AppCheckTests.cs`. **Hermetic**: a locally generated RSA
key stands in for Google's JWKS, so the real verification path runs with no
network, no Firebase project, and no owner credentials.

| Requirement from the brief | Test |
| --- | --- |
| valid token | `Valid_token_is_accepted_and_returns_the_app_id` |
| missing token | `Missing_token_is_reported_as_missing`, `Middleware_rejects_a_missing_token_in_production_when_enforcing` |
| malformed token | `Malformed_token_is_rejected` |
| expired token | `Expired_token_is_rejected` |
| wrong project/audience | `Token_for_a_different_project_is_rejected`, `Token_from_a_wrong_issuer_is_rejected` |
| development override | `Development_may_proceed_without_a_token`, `Production_never_honours_the_development_bypass`, `Development_bypass_does_not_excuse_an_invalid_token` |
| replay | `Replay_is_rejected_only_when_enabled`, `Replay_cache_never_stores_the_raw_token` |

Plus: untrusted signer with a matching `kid` (proving the check is on the
signature, not the key id), no-keys-available, not-configured, monitor mode,
6 exempt paths, non-disclosure of the failure reason, and the inert defaults.

---

## 7. Limits — stated plainly

* App Check **is not authorization**. It answers "did this come from a genuine
  build of our app?", never "who is this user?". `AppCheckResult.AppId` is
  returned for logging only. JWT identity plus per-controller account/ownership
  checks remain the only authorization mechanism.
* It does not stop a determined attacker who extracts a token from a genuine
  device. It raises the cost of scripted abuse.
* The local replay cache is not Google's `consume` API. Its scope is documented
  in the verifier: it catches replays this deployment already accepted, and
  depends on a shared cache across instances.
* Play Integrity has quotas; a quota breach shows up as attestation failures,
  which is another reason monitor mode comes first.

---

## 8. Owner decision required

- [ ] Provide the Firebase **project number**
- [ ] Register Android (Play Integrity) and iOS (DeviceCheck/App Attest)
- [ ] Approve Stage 1 (monitor mode) — **low risk, rejects nothing**
- [ ] Approve Stage 2 (enforce) — only after Stage 1 is clean
- [ ] Confirm the `/api/v1/auth` exemption is acceptable
