# Runbook — disabling the Firebase Anonymous Auth provider

* **Date:** 2026-07-26
* **Firebase project:** `shoofha-d4705`
* **Status:** **NOT EXECUTED.** Owner-only. The Anonymous provider is still enabled.
* **Executor:** project owner, in the Firebase Console

---

## 1. Exact semantics — read before acting

Misunderstanding these four points is the main risk in this procedure.

Disabling the Anonymous provider:

1. **Prevents new anonymous sign-ins.** `signInAnonymously()` starts failing.
2. **Does NOT delete existing anonymous users.** Those records remain.
3. **Does NOT revoke existing tokens.** An already-issued anonymous ID token
   stays valid until it expires; the refresh token keeps working unless
   separately revoked.
4. **Does NOT sign out persisted clients.** A device holding an anonymous
   session keeps it.

**Therefore disabling the provider alone does not remove the existing anonymous
population.** User deletion and token revocation are **separate owner
decisions**, each with its own risk, and neither is covered by this runbook's
happy path.

The mitigation for points 2–4 is client-side: `clearLegacyAnonymousSession()`
signs out a leftover anonymous session on the next cold start. That is why the
client rollout must come **first**.

---

## 2. Current verified state

| Fact | Evidence |
| --- | --- |
| No anonymous sign-in anywhere in the app | `signInAnonymously` appears only in comments and in the guard test; `test/security/no_anonymous_auth_test.dart` fails if it returns |
| Cleanup runs at startup | `main.dart:46` awaits `clearLegacyAnonymousSession()` after `Firebase.initializeApp`, before other Firebase services |
| Cleanup is correctly scoped | signs out **only** when `isAnonymous == true`; returns `keptAuthenticated` for real users; `noSession` when none; never creates a session; never throws; reports `failed` rather than a false success |
| Rules no longer need an ambient identity | Firestore/Storage are fail-closed; 53/53 emulator tests |
| Anonymous provider | **still enabled** |
| Anonymous users | **none deleted**; **no token revoked** |
| App release | **none yet** |

---

## 3. Prerequisite

**A candidate app containing `clearLegacyAnonymousSession()` must be released
and adopted first.** Disabling the provider before that is harmless to new
installs but leaves existing anonymous sessions alive on device with no cleanup
path.

---

## 4. Procedure

### Step 1 — Build the release candidate

Build from a branch containing `clearLegacyAnonymousSession()` (present since
Phase 1).

Confirm before shipping:
- [ ] `flutter test test/security/` passes (currently **42/42**)
- [ ] `flutter analyze` shows no errors

### Step 2 — Test cold start on a device holding an OLD anonymous session

This is the critical test and it **cannot be skipped**. It needs a device (or
emulator) that still carries an anonymous session from a pre-Phase-1 build.

1. Install the **old** build; launch it; confirm an anonymous user exists
   (Firebase Console → Authentication → Users shows an Anonymous row).
2. Install the **candidate** build over it (upgrade, do **not** uninstall —
   uninstalling clears the session and invalidates the test).
3. Cold start.

- [ ] App starts normally, no crash, no hang
- [ ] Public browsing works
- [ ] The anonymous session is gone (log line
      `[auth] cleared a legacy anonymous Firebase session`)

### Step 3 — Confirm the anonymous session was signed out

- [ ] `FirebaseAuth.instance.currentUser` is null after cold start
- [ ] No new anonymous user is created on subsequent launches

### Step 4 — Confirm real sessions are PRESERVED

Repeat Step 2's upgrade path for each real identity type:

- [ ] Email/password session survives the upgrade and cold start
- [ ] Google session survives
- [ ] Phone session survives

> If any real session is lost, **stop**. `clearLegacyAnonymousSession()` must
> only sign out anonymous users. Investigate before proceeding.

### Step 5 — Verify real login methods still work

- [ ] Email/password login
- [ ] Email/password signup (then confirm **no** new Firebase email/password user
      appears — password mirroring was removed)
- [ ] Google sign-in
- [ ] Phone OTP send + verify
- [ ] COD checkout end-to-end

### Step 6 — Disable the Anonymous provider (OWNER, Console)

Only after Steps 2–5 pass.

1. Firebase Console → project `shoofha-d4705`
2. **Authentication → Sign-in method**
3. Locate **Anonymous** → **Disable** → Save

Record the date and who performed it.

### Step 7 — Re-test startup and authentication

- [ ] Fresh install starts and browses (guest, no identity)
- [ ] Email/password login works
- [ ] Google works
- [ ] Phone OTP works
- [ ] Existing real sessions survive a cold start
- [ ] No `admin-restricted-operation` / anonymous-provider errors in logs

### Step 8 — Monitor

For at least 48 hours:

- [ ] Authentication failure rate in Firebase Console
- [ ] Crashlytics for auth-related crashes
- [ ] Any spike in `[auth] legacy anonymous session cleanup failed`
- [ ] Support reports of unexpected logouts

**Rollback:** re-enable the Anonymous provider in the Console. It is a single
toggle and takes effect immediately. Note that re-enabling does **not** restore
any session already signed out by the client cleanup — those users simply
continue as guests, which is the intended end state anyway.

---

## 5. Separate, later decisions — NOT part of this runbook

### 5.1 Deleting anonymous users

Removes the records. Consider first:

* Is any data keyed by an anonymous UID? **Audit before deleting.** Current
  evidence says no — Firestore paths are denied and the .NET API never keys on a
  Firebase UID — but this must be confirmed against live data, not assumed.
* Deletion is irreversible.
* Do it in batches, with counts recorded before and after.

### 5.2 Revoking tokens

Forces re-authentication. Only relevant if a leaked anonymous token is suspected.
It does not improve the security posture on its own, because the rules are already
fail-closed and an anonymous identity grants nothing.

**Neither action was performed. Both remain open owner decisions.**

---

## 6. Confirmations for this document

* No Firebase Console setting was changed.
* The Anonymous provider was **not** disabled.
* No Firebase user was deleted.
* No token was revoked.
* No application build was released.
