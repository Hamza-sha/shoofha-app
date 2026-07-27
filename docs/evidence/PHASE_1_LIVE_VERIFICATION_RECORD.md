# Phase 1 — live verification record

**Purpose.** Several Phase 1 items could only be closed by someone with console
access to the live Firebase project. This file records the verification the
**owner** performed and reported, so those items stop being described as
"unverifiable from the repository" without evidence being written down anywhere.

---

## What this file is, and is not

* It is a **record of owner-reported evidence**, transcribed without embellishment.
* It is **not** an independent verification. Nothing here was observed by tooling
  in this repository. Console state cannot be checked from a checkout, which is
  exactly why these items were blocked in the first place.
* **No timestamps are recorded.** The owner reported outcomes, not times, and
  inventing a time to make the record look more precise would be fabrication.
  Where a date appears below, it is the date of the *test run in this repository*,
  not of the owner's console session.

**Deliberately excluded, and never to be added here:** UIDs, ID tokens, refresh
tokens, App Check tokens, service-account material, API keys, storage object
paths, user emails or phone numbers, IP addresses, or any other personal data.
Only project-level identifiers and pass/fail counts appear.

---

## 1. Owner-reported console verification

| # | Item | Owner-reported outcome |
| --- | --- | --- |
| 1 | Firebase project identity | **`shoofha-d4705`** |
| 2 | Firestore + Storage security rules deployment | **Completed** |
| 3 | Firestore rules visible in the Firebase Console | **Verified** |
| 4 | Storage rules visible in the Firebase Console | **Verified** |
| 5 | Default storage bucket | **Verified as the default bucket for the project** |
| 6 | Additional storage buckets | **None found** |

### 1.1 What item 6 settles

`firebase_options.dart` carries a `…appspot.com` value in its **web** block while
the rest of the app uses `shoofha-d4705.firebasestorage.app`. Two readings were
possible: a second live bucket outside the deployed rules, or a stale
placeholder.

The owner confirming **no additional bucket exists** settles it as a **stale
placeholder**. That matters because a second live bucket would have been outside
the coverage of the deployed `storage.rules` — an unprotected surface. It is not.

### 1.2 What this does NOT establish

* It does not establish that the deployed rules **match** `storage.rules` /
  `firestore.rules` in this repository commit-for-commit. It establishes that
  rules were deployed and are visible.
* It does not cover the Anonymous provider, service-account rotation, or App
  Check registration. Those remain open owner gates (G5, G6, G7) and are
  untouched by this record.

---

## 2. Automated verification run in this repository

These were executed locally on **2026-07-27** against this branch. Unlike §1,
these are reproducible by anyone with the repository.

| Suite | Command | Result |
| --- | --- | --- |
| Flutter security tests | `flutter test test/security/` | **42 passed, 0 failed** |
| Firebase emulator rules tests | `cd firebase-tests && npm ci && npm test` | **53 passed, 0 failed** (2 files) |

### 2.1 A correction about the Flutter security count

The owner's Phase 1 evidence reported **36/36** for the Flutter security suite.
That figure was correct **when the owner ran it**. The suite has since grown; the
run recorded above reports **42/42**.

Both numbers are true of different moments, and neither is being restated as the
other. If a later document cites 36/36 as the current figure, that citation is
stale — **42/42** is the count for this branch.

### 2.2 The emulator suite is not the live project

`firebase-tests` runs against the **local Firebase emulator**, loading the rules
files from this repository. It proves the rules in this commit behave correctly.
It says nothing about what is deployed live — that is §1, and it is owner-reported.

The two together are what closes the item: the rules in the repository are
verified to fail closed (§2), and the owner verified that rules were deployed and
are visible in the console (§1).

---

## 3. Live client SDK smoke tests

| Item | Owner-reported outcome |
| --- | --- |
| Unprivileged Client SDK smoke tests against the live project | **13 passed, 0 failed** |

Reported as run with an **unprivileged client SDK** — i.e. subject to the
deployed security rules, not the Admin SDK, which bypasses rules entirely. That
distinction is the whole value of the result: an Admin SDK run would have proven
nothing about rule enforcement.

No identifiers, paths, or token material from that run are recorded here, and
none were requested.

---

## 4. Standing constraints observed

Recorded because their absence would be material to a reviewer reading this file:

* No Firebase Console setting was changed while producing this record.
* The Anonymous authentication provider was **not** changed.
* No users were deleted and no tokens were revoked.
* `firestore.rules` and `storage.rules` are **unchanged** in this repository.
* No credential was created, requested, printed, or stored.

---

## 5. Items this record does NOT close

| Gate | Status |
| --- | --- |
| G5 — Anonymous provider disable | **OPEN** — requires a client rollout first (`ANONYMOUS_PROVIDER_DISABLE_RUNBOOK.md`) |
| G6 — Service-account key rotation | **OPEN** — the key was previously distributed in the project folder (`FIREBASE_SERVICE_ACCOUNT_ROTATION.md`) |
| G7 — App Check project number, then monitor → enforce | **OPEN** — App Check ships disabled and unenforced |
| G4 — Firebase user cleanup | **OPEN** — owner decision, nothing functional depends on it |
