# Phase 1 — Firebase Rules Deployment Runbook

**Status: BLOCKED — two preconditions must be cleared by the owner before deployment.**
See [§A.1 Blockers](#a1-blockers-must-clear-first). Nothing in this document has been executed.

| | |
|---|---|
| **Prepared** | 2026-07-26 (Phase 1.1 — verification and documentation only) |
| **main merge SHA** | `e5e17d53a1597e7678c2247ee3ebea6bd7b4f738` |
| **Approved head before merge** | `0f7a825ed6629a7d70d483f094caebdec282284e` |
| **Merged PR** | [#1](https://github.com/Hamza-sha/shoofha-app/pull/1) |
| **Firebase CLI** | 15.15.0 |
| **Firebase Project ID** | `shoofha-d4705` |

> **Why this matters:** merging Phase 1 changed the repository, **not** the live Firebase project.
> Until the command in §B is run, the production project is still serving the **old open rules**, and
> every conversation, message, notification and user profile remains publicly readable and writable.
> The repository being fixed is not the same as production being fixed.

---

## A. Preconditions

### A.1 Blockers (must clear first)

**BLOCKER 1 — Firebase CLI is not authenticated.**

```
$ firebase login:list
!  No authorized accounts, run "firebase login"

$ firebase projects:list
Error: Failed to list Firebase projects.
```

Deployment cannot run at all in this state. Only the owner can resolve this — signing in requires
their credentials, and an agent must never perform that step.

```bash
firebase login
```

Then confirm the account has the **Firebase Rules Admin** (or Editor/Owner) role on `shoofha-d4705`,
and that `firebase projects:list` shows the project.

**BLOCKER 2 — Storage bucket naming drift must be resolved.**

The project ID is consistent everywhere, but the **storage bucket name is not**:

| Source | Bucket |
|---|---|
| `android/app/google-services.json` | `shoofha-d4705.firebasestorage.app` |
| `lib/firebase_options.dart` — Android (line 55) | `shoofha-d4705.firebasestorage.app` |
| `lib/firebase_options.dart` — iOS (line 63) | `shoofha-d4705.firebasestorage.app` |
| **`lib/firebase_options.dart` — Web (line 47)** | **`shoofha-d4705.appspot.com`** |

Firebase renamed the default bucket convention from `<project>.appspot.com` to
`<project>.firebasestorage.app`. In most projects both names resolve to the **same** default bucket,
in which case this is cosmetic. But they *can* be two distinct buckets — and
`firebase deploy --only storage` with no bucket target writes rules to the **default bucket only**.
If a second bucket exists, it would keep whatever rules it has now.

**Owner action:** in Firebase Console → Storage, confirm how many buckets exist and which is default.

- **One bucket** → cosmetic drift. Proceed; optionally align the web entry in a later cleanup.
- **Two buckets** → **stop.** Decide the intended target and extend `firebase.json` with explicit
  bucket targets before deploying, so no bucket is silently left on old rules.

Note the web Firebase app is non-functional regardless (`appId: '…:web:placeholder'`), so this does
not affect any shipping client today — but it must not be used to *infer* that one bucket exists.

### A.2 Standard preconditions

- [ ] `main` is at `e5e17d53a1597e7678c2247ee3ebea6bd7b4f738`, verified with
      `git ls-remote origin refs/heads/main`.
- [ ] Working tree clean; deploying from a checkout of that exact commit.
- [ ] Tests green immediately before deploying (§C).
- [ ] **Manual backup of the currently-published rules taken from Firebase Console** — Firestore →
      Rules → copy the live ruleset to a local file; Storage → Rules → same. The Console keeps a
      ruleset history, but take an explicit copy anyway so rollback never depends on the Console UI.
- [ ] Deployer has permission to publish rules on `shoofha-d4705`.
- [ ] Record **who** deploys and the **UTC timestamp** of start and finish, in the table in §H.
- [ ] A second person is available to run the §D smoke tests.
- [ ] Deploy during low traffic — chat and direct uploads stop working the moment rules land.

---

## B. Exact deployment scope

Rules only. Nothing else.

```bash
firebase deploy --only firestore:rules,storage --project shoofha-d4705
```

The `--project shoofha-d4705` flag is **mandatory**, not optional. `.firebaserc` does set
`default → shoofha-d4705`, but a default alias is ambient state that can be changed by an earlier
`firebase use` in the same shell or by another checkout. Naming the project explicitly means the
command targets the same project no matter what the local alias happens to be.

**Never run:**

```bash
firebase deploy        # ← FORBIDDEN
```

Without `--only`, this deploys **every** configured product. It is the difference between shipping a
rules change and shipping an unreviewed release.

`firebase.json` currently configures only `firestore` (rules + indexes), `storage` (rules), and local
`emulators` — no `hosting` or `functions` blocks. That limits today's blast radius but is not a
safeguard: adding a `hosting` block later would silently widen a bare `firebase deploy`. Always use
`--only`.

---

## C. Pre-deployment checks

Run from a clean checkout of `e5e17d5`, in this order.

**1. Confirm the target project — read it aloud before continuing.**

```bash
firebase use
```

Expected: `shoofha-d4705`. If anything else appears, stop.

**2. Confirm exactly what will be published.**

`firebase.json` maps:
- `firestore.rules` → Firestore rules
- `firestore.indexes.json` → Firestore indexes
- `storage.rules` → Storage rules (default bucket)

**Note:** `--only firestore:rules` publishes rules only, *not* indexes. This is intentional — Phase 1
changed no indexes.

**3. Confirm no application deploy is bundled.** There must be no `hosting`, `functions`, or
`remoteconfig` block in `firebase.json`, and `--only` must list exactly `firestore:rules,storage`.

**4. Run the tests immediately before deploying** — not "earlier today".

```bash
flutter test test/security/
```
Expected: **36/36 passed**

```bash
cd firebase-tests && npm test
```
Expected: **53/53 passed** (26 Firestore + 27 Storage)

If either differs, **do not deploy.**

**5. Confirm the rules being published are the contained versions.** Comments are not evidence —
check effective statements:

```bash
grep -v '^\s*//' firestore.rules | grep -E 'match |allow '
grep -v '^\s*//' storage.rules   | grep -E 'match |allow '
```

Expected effective rules (verified at `e5e17d5`):

*Firestore* — `users/{userId}` read+write scoped to `request.auth.uid == userId`; `chats`,
`chats/{id}/messages`, `conversations`, `conversations/{id}/messages`, `notifications`, and the
`{document=**}` catch-all all `if false`.

*Storage* — `stores/`, `products/`, `reels/`, `avatars/` are `read: if true` / `write: if false`;
`chat/` is `read, write: if false`; `{allPaths=**}` catch-all `if false`.

**Rules combine with OR, not AND** — a single over-broad `allow` anywhere grants access regardless of
other denies. Verified at `e5e17d5`: the only `allow ... if true` statements are the four intended
public-read paths, each scoped to its own prefix. There is **no** catch-all public read.

---

## D. Post-deployment smoke tests

Run all of these. Record pass/fail in §H. **Expected failures are successes here** — several tests
pass only when access is *denied*.

### Must still work

| # | Check | Expected |
|---|---|---|
| D-1 | App opens as a guest (not signed in) | Public screens load normally |
| D-2 | Real login (phone / email / Google) | Succeeds; session persists |
| D-3 | Store logos and cover images | Render |
| D-4 | Product images | Render |
| D-5 | Reel videos and thumbnails | Play / render |
| D-6 | Avatar images already in the bucket | Render |
| D-7 | Browse, search, cart | Unaffected |
| D-8 | **COD checkout end-to-end** | Order created with a **real server order id** — never `SH-<digits>` |

### Must now fail (this is the fix working)

| # | Check | Expected |
|---|---|---|
| D-9 | Read a chat you are not a participant of, via Firestore | **permission-denied** |
| D-10 | Read *any* chat via Firestore (contained for everyone) | **permission-denied** |
| D-11 | Read another user's notification document | **permission-denied** |
| D-12 | Read another user's `users/{uid}` document | **permission-denied** |
| D-13 | Direct Firebase write to `stores/<any>/x.jpg` | **denied** |
| D-14 | Direct Firebase write to `products/<any>/x.jpg` | **denied** |
| D-15 | Direct Firebase write to `reels/<any>/x.mp4` | **denied** |
| D-16 | Direct Firebase write to `avatars/<own uid>/x.jpg` | **denied** |
| D-17 | Read a `chat/` attachment | **denied** |

### UI honesty

| # | Check | Expected |
|---|---|---|
| D-18 | Open Messages | Clear Arabic unavailable message — **not** an endless spinner, **not** "no conversations" |
| D-19 | Visa / MasterCard at checkout | Visibly disabled with an Arabic reason; not tappable |
| D-20 | No fake success anywhere | No spinner-then-success; no order created for a failed payment; no fabricated order number |

D-9 … D-17 are already covered by the 53 emulator tests, so they should be re-confirmed against the
live project only as a spot check, not re-derived.

---

## E. Monitoring

Start when the deploy finishes. Minimum **60 minutes** active, then review again at **24 hours**.

Watch:
- **Crashlytics** — new crashes, especially around chat, storage and startup.
- **`permission-denied` rate** — a rise is *expected* for chat and direct uploads. Investigate
  permission-denied on anything else, particularly public image reads.
- **Public image load failures** — the highest-risk regression. Any spike means a public read path
  broke; go to §F.
- **Login success rate** — must be unchanged. A drop suggests the auth path was disturbed.
- **COD order creation rate** — must be unchanged.

Record monitoring start and end times in §H.

**Do not paste personal data, conversation IDs, user IDs, document paths containing identifiers,
tokens, or raw log lines into tickets or chat.** Report counts, rates and rule paths only.

---

## F. Safe rollback

**Republishing the old open rules is NOT an approved rollback.** Those rules are the vulnerability —
they expose every conversation, message and notification, and allow cross-store asset overwrite.
Restoring them re-opens P0-SEC-001 and P0-SEC-003 in production. It requires **explicit written owner
approval**, and must be treated as accepting a known active data breach, not as a safe revert.

### If public reads break (most likely regression)

1. Identify the exact failing path (`stores/`, `products/`, `reels/`, `avatars/`).
2. Fix **only** the affected public **read** rule.
3. Do **not** re-open any `write`.
4. Do **not** re-open chat, messages, or notification read/write.
5. Add or update an emulator test covering the case.
6. Run `cd firebase-tests && npm test` — must be green.
7. Redeploy with the §B command.

### If chat is reported "broken"

That is expected, not a regression. Chat is intentionally contained; the app shows an explicit
unavailable message. Do not "fix" it by re-opening rules — the resolution is the pending
architectural decision (custom tokens vs .NET REST/SignalR).

### Rollback of the code (not the rules)

The application is unchanged by this deployment, so no application rollback applies. If the merged
code itself needs reverting, that is a separate PR against `main`; do not force-push and do not
delete `fix/p0-security-containment-01`, which is retained for reference.

### Ruleset history

Firebase Console keeps a ruleset version history and can republish a previous version. **Treat this
as a loaded weapon:** the previous version is the open ruleset. Availability in the Console is not
authorisation to use it. Keep the §A.2 manual backup purely as a record of what production was
serving, not as a restore target.

---

## G. Anonymous Provider plan — NOT part of this deployment

The Anonymous sign-in provider is **not** disabled here, and nothing in this runbook changes Firebase
Console settings. Recommended order for a later, separate task:

1. **Deploy the fail-closed rules** (this runbook).
2. **Smoke test** (§D).
3. **Ship the application version containing `clearLegacyAnonymousSession()`.** This must come *after*
   the rules and *before* disabling the provider — it is what signs out anonymous sessions already
   persisted on users' devices. Disabling the provider first would leave those tokens stranded
   instead of cleanly signed out.
4. **Verify real login methods** (phone, email, Google) on a real device.
5. **Disable the Anonymous provider** in Firebase Console → Authentication → Sign-in method.
6. **Re-test login and app startup**, including a cold start on a device that previously held an
   anonymous session.

Step 5 is safe only once step 3 has rolled out widely enough. Until then the provider is harmless
against the new rules — an anonymous identity grants nothing — so there is no urgency to rush it.

---

## H. Execution record — fill in during deployment

| Field | Value |
|---|---|
| Deployed by | |
| Date / time started (UTC) | |
| Date / time finished (UTC) | |
| Project ID used | `shoofha-d4705` |
| Exact command run | |
| `firebase use` output before deploy | |
| `flutter test test/security/` result | ___ / 36 |
| `firebase-tests` result | ___ / 53 |
| Console backup of previous rules taken? | ☐ Firestore ☐ Storage |
| Smoke tests D-1 … D-20 | |
| Monitoring start / end (UTC) | |
| Issues observed | |
| Rollback performed? | |

---

## Confirmation of scope

This document is **preparation only**. During Phase 1.1:

- Firebase Rules were **NOT** deployed.
- The application was **NOT** deployed.
- Firebase Console settings were **NOT** changed.
- The Anonymous provider was **NOT** disabled.
- Phase 2 was **NOT** started.
