# Authentication and identity — current state, target state, migration

* **Date:** 2026-07-26
* **Status:** code change **done**; live-record cleanup **awaiting owner**
* **Related:** `docs/architecture/CHAT_IDENTITY_ADR.md`,
  `docs/runbooks/ANONYMOUS_PROVIDER_DISABLE_RUNBOOK.md`

---

## 1. Current state (before this branch)

```
                    ┌──────────────────────────────┐
   signup /  ─────► │  .NET API  /auth/signup      │──► PostgreSQL
   login            │            /auth/login       │    Users.PasswordHash
                    └──────────────────────────────┘    ◄── AUTHORITATIVE
                             │
                             │  raw password replayed,
                             │  fire-and-forget, failures swallowed
                             ▼
                    ┌──────────────────────────────┐
                    │  Firebase Auth (email/pw)    │──► SECOND password store
                    │  createUserWithEmail...      │
                    │  signInWithEmail...          │
                    └──────────────────────────────┘

   phone OTP  ─────► Firebase Phone Auth ──► federated identity (no password)
   Google     ─────► Google Sign-In      ──► federated identity (no password)
   guest      ─────► no identity at all
```

### Defects

| # | Defect | Evidence |
| --- | --- | --- |
| 1 | The user's **raw password** was replayed into a second provider | `firebase_auth_service.dart` `mirrorEmailSignup` / `mirrorEmailLogin` |
| 2 | Two independent password stores for one account | same |
| 3 | Every failure swallowed (`catch { debugPrint }`) → stores diverge silently | same |
| 4 | Password change never propagated → Firebase kept a password the user thought they had rotated | no propagation path existed |
| 5 | A **UID was logged** | `debugPrint('Firebase: created email user ${cred.user?.uid}')` |
| 6 | Fire-and-forget: call outlived the screen, no way to surface or retry | `auth_notifier.dart:183,236` |
| 7 | Reason for existing was **cosmetic** — console showing an email instead of "Anonymous" | original doc comment |

---

## 2. Target state (implemented in this branch)

```
                    ┌──────────────────────────────┐
   signup /  ─────► │  .NET API  /auth/signup      │──► PostgreSQL
   login            │            /auth/login       │    Users.PasswordHash
                    └──────────────────────────────┘    ◄── SOLE AUTHORITY
                             │
                             └──► JWT access + refresh (only credential the
                                  client holds for the API)

   phone OTP  ─────► Firebase Phone Auth ──► federated, no password  (UNCHANGED)
   Google     ─────► Google Sign-In      ──► federated, no password  (UNCHANGED)
   guest      ─────► no identity at all                              (UNCHANGED)

   Firebase email/password provider ──► NO LONGER WRITTEN TO BY THE APP
```

**One password, one store.** The .NET API is the only system that ever receives
or stores a password.

### 2.1 Why removal was sufficient

Nothing functional depended on the mirrored identity. Verified per feature:

| Feature | Needs a Firebase email identity? | Why not |
| --- | --- | --- |
| Firestore chat | No | contained; rules deny; `firebaseChatEnabled = false` |
| Storage writes | No | denied by `storage.rules`; uploads go through the .NET endpoint |
| FCM / push | No | needs an FCM registration token, not an Auth session |
| Analytics / Crashlytics | No | no Auth requirement |
| App Check | No | attests the app, not the user |
| Phone OTP | Already federated | never handles a password |
| Google sign-in | Already federated | never handles a password |

So there was no capability to preserve and nothing to re-establish. Custom
tokens were **not** required.

### 2.2 If a Firebase identity is ever needed again

Mint a **.NET custom token** whose `uid` is the backend account UUID (see
`CHAT_IDENTITY_ADR.md` Option A). Never copy the user's password into a second
provider. Note this requires a service-account credential, which is why the ADR
recommends against it.

---

## 3. Account-linking rules

| Situation | Rule |
| --- | --- |
| Same email via password and Google | The **backend** account is the identity. `/auth/google` resolves to the existing row by verified email. Firebase is not consulted. |
| Same phone via OTP and password | Backend account keyed by phone; `/auth/firebase-verify` flips `is_verified` after Admin-side token verification. |
| Two backend accounts, same person | Out of scope; requires a product-level merge decision. |
| Firebase user exists but backend row does not | Firebase user is inert. It grants nothing: rules are fail-closed and the API never trusts a Firebase identity for authorization. |
| Backend row exists but Firebase user does not | Normal and now expected. |

Linking is always **explicit and server-side**, resolved from a
provider-verified email or phone. The client never asserts a link.

---

## 4. Migration strategy

### Stage 1 — code (DONE in this branch)

* `mirrorEmailSignup` / `mirrorEmailLogin` deleted.
* Both call sites removed.
* Guard test `test/security/no_password_mirroring_test.dart` (6 assertions)
  fails if either password API, either helper, or any call site returns, or if
  any log line interpolates a `.uid`.

**Backward compatibility: total.** Nothing read the mirrored identity, so no
client behaviour changes. Login and signup are unaffected — same endpoints, same
tokens, same flows.

### Stage 2 — live records (OWNER GATE, not performed)

Firebase user records created by the old mirror still exist. They are **inert**:
they grant no access, because Firestore/Storage rules are fail-closed and the
.NET API never accepts a Firebase identity as authorization.

Options for the owner:

| Option | Effect | Risk |
| --- | --- | --- |
| **A. Leave them (recommended for now)** | Records persist, unused | None functional. They remain a stale credential store holding old passwords. |
| **B. Delete the mirrored email/password users** | Removes the stale password copies | Must not touch phone/Google users. Requires careful selection by provider. |
| **C. Delete and disable the email/password provider** | Strongest | Only safe once it is certain no flow needs it. |

**Recommendation: A now, B during the same maintenance window as the
service-account rotation**, so all Firebase-side cleanup happens once with one
verification pass.

**Nothing in this branch deletes a Firebase user or revokes a token.**

---

## 5. Rollout and rollback

### Rollout

1. Build the candidate app from this branch.
2. Verify email/password login and signup against the .NET API.
3. Verify Google sign-in.
4. Verify phone OTP end-to-end.
5. Confirm no new Firebase email/password users appear after a signup —
   this is the observable proof the mirror is gone.
6. Confirm existing phone/Google Firebase sessions survive a cold start.

### Rollback

Revert the single commit `fix(auth): remove Firebase password mirroring`.

Rollback is safe but **should not be needed**, and reverting reintroduces the
dual password store. If a Firebase email identity turns out to be required,
implement custom tokens instead of reverting.

There is nothing to roll back on the Firebase side, because Stage 2 was not
executed.

---

## 6. Tests

| Test | Asserts |
| --- | --- |
| `no_password_mirroring_test.dart` × 6 | no `createUserWithEmailAndPassword` / `signInWithEmailAndPassword` in `lib/`; helpers gone; no call sites; no `.uid` in any log call; **and** that `AuthApi.login`/`AuthApi.signup` and the federated phone paths still exist — so the guard cannot be satisfied by deleting authentication itself |
| `no_anonymous_auth_test.dart` × 8 | no `signInAnonymously`; `clearLegacyAnonymousSession` correctly scoped |

`flutter test test/security/`: **42/42 pass**.

---

## 7. Owner decision required

- [ ] Stage 2 option: **A (leave)** / **B (delete mirrored email users)** /
      **C (delete + disable provider)**
- [ ] If B or C: confirm phone and Google users must be preserved (they must)
- [ ] Schedule alongside the service-account rotation? **Yes / No**
