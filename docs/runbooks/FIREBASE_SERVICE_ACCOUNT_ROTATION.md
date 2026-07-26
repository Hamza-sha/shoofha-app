# Runbook — Firebase service-account key rotation

* **Date:** 2026-07-26
* **Firebase project:** `shoofha-d4705`
* **Status:** **BLOCKED ON OWNER.** Audit complete; **no key was printed,
  downloaded, copied, rotated, revoked, or deleted.**
* **Executor:** project owner, in Google Cloud Console / Firebase Console

---

## 1. What this audit did and did not do

**Did:** secret-reference audit, git-history scan, configuration inventory, usage
mapping, affected-service list, and this runbook.

**Did not:** read, print, download, copy, rotate, revoke, or delete any
credential. No key material appears anywhere in this document.

---

## 2. Audit findings

### 2.1 Git history — clean

```
git log --all --diff-filter=A --name-only
  | match adminsdk | service.?account | .p12 | .pem
→ NONE FOUND
```

**No service-account JSON was ever committed to this repository.** This is the
single most important finding: the credential is not in git history, so no
history rewrite is required.

### 2.2 The exposure that does exist

`docs/migration/SECURITY_BLOCKERS.md` records that two files —
`backend/firebase-service-account.json` and a
`shoofha-d4705-firebase-adminsdk-*.json` — held a live service-account private
key and were **distributed inside the project folder**.

So the exposure is **out-of-band distribution**, not version control. Anyone who
received a copy of the project folder may hold the key. That is sufficient reason
to rotate.

### 2.3 `.gitignore` coverage — adequate

```
firebase-service-account.json
*firebase-adminsdk*.json
```

Both patterns are present, and no matching file is tracked or currently present
in the working tree.

### 2.4 Consumer map

| Consumer | Uses a service-account key? | Detail |
| --- | --- | --- |
| **Python `backend/app/core/firebase_admin.py`** | **YES — the only real consumer** | Three load paths: `settings.firebase_service_account_path` (default `./firebase-service-account.json`), `FIREBASE_SERVICE_ACCOUNT_PATH`, and `FIREBASE_SERVICE_ACCOUNT_JSON` (inline JSON) |
| Python `backend/app/api/routes/upload.py` | Indirectly | `storage_mode == "firebase"` uses `firebase_admin.storage` |
| **.NET `ExternalTokenVerifier.cs`** | **NO** | Verifies Google/Firebase ID tokens with the providers' **public** x509 certs. No credential needed. |
| **.NET `FirebaseNotificationService.cs`** | **NO (not functional)** | Was a mock with a literal token; now fails closed. Real FCM v1 **would** need an OAuth2 token minted from a service account — deliberately not wired, precisely because that credential is pending rotation. |
| .NET App Check verification | **NO** | Validates against Google's public JWKS. |
| Flutter app | **NO** | Client SDKs use `firebase_options.dart` (public config), never a service account. |
| Firebase rules tests | **NO** | Emulator only, unauthenticated client SDK. |
| `firebase deploy` (rules) | **NO** | Uses owner CLI login, not a service-account key. |

**Blast radius is small: one Python service.** The .NET API — the official
backend for all commerce — does not depend on this credential at all.

### 2.5 Configuration inventory

| Location | Reference | Contains a secret? |
| --- | --- | --- |
| `.env.example:40` | `# GOOGLE_APPLICATION_CREDENTIALS=/run/secrets/firebase-service-account.json` | No — commented template |
| `backend/.env.example:62` | `FIREBASE_SERVICE_ACCOUNT_PATH=./firebase-service-account.json` | No — path only |
| `backend/app/core/config.py:56` | default path | No |
| `docs/migration/SECURITY_BLOCKERS.md` | describes the exposure | No key material |

---

## 3. Rotation procedure — owner only

### Step 1 — Identify every consumer

From §2.4: **only the Python service.** Before starting, confirm nothing new was
added:

```bash
grep -rn "GOOGLE_APPLICATION_CREDENTIALS\|FIREBASE_SERVICE_ACCOUNT" --include=*.py --include=*.cs --include=*.yml .
```

- [ ] Consumer list confirmed still accurate
- [ ] Check any deployment environment for the variable (host env, Docker
      secrets, CI secrets, PaaS config) — these are outside the repo

### Step 2 — Create the replacement credential

Google Cloud Console → **IAM & Admin → Service Accounts** →
`firebase-adminsdk-…@shoofha-d4705.iam.gserviceaccount.com` → **Keys** →
**Add key → Create new key → JSON**.

- [ ] New key created
- [ ] Stored **outside** the repository
- [ ] Placed in a secret manager or a mounted secret — **never** a project folder
- [ ] Note the new key id (id only; never the private key)

> **Strongly preferred alternative:** skip long-lived JSON keys entirely. See §6.

### Step 3 — Update one service at a time

Only one consumer exists, but keep the discipline:

- [ ] Provide the new credential to the Python service via
      `GOOGLE_APPLICATION_CREDENTIALS` (or `FIREBASE_SERVICE_ACCOUNT_JSON`)
- [ ] Restart it
- [ ] **Do not delete the old key yet**

### Step 4 — Verify

- [ ] Python service starts without Firebase Admin initialization errors
- [ ] Any endpoint depending on Firebase Admin works (token verification;
      storage if `storage_mode == "firebase"`)
- [ ] No authentication errors in logs
- [ ] Google Cloud → the service account's **key usage** shows activity on the
      **new** key id

### Step 5 — Revoke the old key ONLY after all consumers are confirmed

Google Cloud Console → Service Accounts → Keys → select the **old** key id →
**Delete**.

- [ ] Every consumer confirmed on the new key first
- [ ] Old key deleted
- [ ] Date and key id recorded

> Deleting the old key is **irreversible**. Any missed consumer fails
> immediately — which is why Step 4 must be complete first.

### Step 6 — Monitor

For at least 24 hours:

- [ ] Python service error rate
- [ ] Firebase Admin authentication failures
- [ ] Google Cloud audit logs for attempted use of the deleted key (that would
      indicate a consumer nobody knew about — or an unauthorised holder)

### Step 7 — Never commit the new key

- [ ] Confirm `.gitignore` still covers `firebase-service-account.json` and
      `*firebase-adminsdk*.json`
- [ ] `git status` clean after the change
- [ ] The key is **not** in the project folder

---

## 4. Post-rotation validation checklist

- [ ] Python service healthy
- [ ] Firebase Admin operations working
- [ ] Old key id no longer listed
- [ ] New key id shows usage
- [ ] No key file inside any checkout
- [ ] `git log --diff-filter=A` still shows no committed credential
- [ ] .NET API unaffected (it never used the key)
- [ ] Flutter app unaffected (never used the key)
- [ ] Firebase rules unaffected (deployed via owner CLI login)

---

## 5. Rollback considerations

**Before Step 5** (old key still live): rollback is trivial — point the consumer
back at the old credential and restart.

**After Step 5** (old key deleted): the old key **cannot be restored**. Rollback
means creating another new key and repeating Steps 2–4. This asymmetry is the
whole reason revocation is last.

**Risk if a consumer was missed:** that service fails to authenticate with
Firebase. It will not fail silently — Firebase Admin raises on initialization —
but it *will* be an outage for that service. Hence Step 1's re-confirmation and
Step 4's per-service verification.

---

## 6. Recommendation — eliminate the long-lived key

A downloadable JSON key is a bearer credential with no expiry. It was already
distributed out of band once. Prefer, in order:

1. **Workload Identity Federation / attached service account.** If the Python
   service runs on Google Cloud (Cloud Run, GKE, Compute Engine), attach the
   service account directly and delete **all** downloadable keys. The default
   credential chain picks it up with no key file and no code change.
2. **A secret manager** (Google Secret Manager, or the platform's own) injecting
   the credential at runtime, with rotation and an audit trail.
3. **Short-lived impersonation** via `iam.serviceAccounts.getAccessToken`.

Only if none is possible should a long-lived JSON key persist — and then with a
documented rotation schedule.

**Additional recommendation:** review whether the Python service still needs
Firebase Admin at all. Per `CLAUDE.md`, Python is an **AI-only** service, and
`.NET` is authoritative for everything else. Its Firebase Admin usage is token
verification (which .NET already does with public certs) and the upload route
(which .NET now replaces). **If both are retired, the credential can be deleted
outright rather than rotated** — the cleanest possible outcome.

---

## 7. Owner decision required

- [ ] Rotate now, or first retire the Python service's Firebase Admin usage
      (which may remove the need for any key)
- [ ] If rotating: workload identity / secret manager / long-lived JSON?
- [ ] Schedule alongside the Anonymous-provider work and the
      `AUTH_IDENTITY_TARGET_STATE.md` Stage 2 cleanup?
- [ ] Confirm whether any deployment environment holds the old key in
      configuration outside this repository

---

## 8. Confirmations for this document

* No key was printed, downloaded, copied, rotated, revoked, or deleted.
* No Google Cloud or Firebase Console setting was changed.
* No key material appears in this document or anywhere in this branch.
* This work is **BLOCKED ON OWNER** for execution.
