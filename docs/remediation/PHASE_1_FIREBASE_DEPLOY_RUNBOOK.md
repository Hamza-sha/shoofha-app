# Phase 1 — Firebase Rules Deployment Runbook

## ✅ STATUS: EXECUTED AND COMPLETE — this runbook is now a historical record

**The deployment described in this document has been carried out successfully.**
The "BLOCKED" status and the three preconditions below are **closed**. Every
"has not been verified" / "must clear first" statement in the rest of this
document is **historical** and describes the state *before* the rollout.

| Item | Verified outcome |
| --- | --- |
| Firestore rules | **deployed to `shoofha-d4705`** and **verified in the Firebase Console** |
| Storage rules | **deployed** and **verified in the Firebase Console** |
| Default Storage bucket | **`shoofha-d4705.firebasestorage.app`** — confirmed |
| Additional Storage buckets | **none found** |
| BLOCKER 1 — CLI authentication | **CLOSED** |
| BLOCKER 2 — live rulesets verified/backed up | **CLOSED** |
| BLOCKER 3 — bucket verification | **CLOSED** |
| Flutter security tests | **36 / 36 passed** |
| Emulator rules tests | **53 / 53 passed** |
| Live unprivileged Client SDK smoke tests | **13 / 13 passed** |
| Public product image reads | still work |
| Cross-user Firestore reads | denied |
| Chats / conversations / messages / notifications | contained |
| Direct Storage writes (stores, products, reels, avatars, chat) | denied |

**Because BLOCKER 3 is closed, the `…appspot.com` value in the *web* block of
`firebase_options.dart` is confirmed to be a stale/placeholder entry rather than
a second live bucket.**

Still outstanding, unchanged by the rollout:

* **No application build has been released.**
* **The Anonymous Auth provider is still enabled** — see
  [`../runbooks/ANONYMOUS_PROVIDER_DISABLE_RUNBOOK.md`](../runbooks/ANONYMOUS_PROVIDER_DISABLE_RUNBOOK.md).
* **No Firebase user was deleted and no token was revoked.**
* The service-account key has **not** been rotated.

> The live rules are now **security controls**. Do not weaken them. Re-deploying
> is only appropriate if a newly discovered security defect requires it, and then
> only with explicit owner approval.

---

<details>
<summary><strong>Historical pre-deployment content (retained for the audit trail)</strong></summary>

**Original status at time of writing: BLOCKED — three preconditions must be cleared by the owner before deployment.**
See [§A.1 Blockers](#a1-blockers-must-clear-first). Nothing in this document had been executed at that point.

| | |
|---|---|
| **Prepared** | 2026-07-26 (Phase 1.1 — verification and documentation only) |
| **main merge SHA** | `e5e17d53a1597e7678c2247ee3ebea6bd7b4f738` |
| **Approved head before merge** | `0f7a825ed6629a7d70d483f094caebdec282284e` |
| **Merged PR** | [#1](https://github.com/Hamza-sha/shoofha-app/pull/1) |
| **Firebase CLI** | 15.15.0 |
| **Firebase Project ID** | `shoofha-d4705` |

> **Why this matters:** merging Phase 1 changed the repository, **not** the live Firebase project.
> Phase 1 did not deploy the new rules.
>
> **The currently deployed live rules have not been verified**, because the Firebase CLI is
> unauthenticated and Console access was not used. If the live rules still match the baseline
> repository rules, then the confirmed exposure remains active: `chats`, `conversations`, their
> `messages` subcollections and `notifications` were readable **and writable** by any authenticated
> session, and `users/**` profile documents were **bulk-readable** by any authenticated session
> (profile *writes* were already self-scoped to a matching Firebase UID). Anonymous startup
> authentication made obtaining such a session trivial for anyone with the app.
>
> Verifying and backing up the live rulesets is BLOCKER 2 below and must happen before deploying.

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

**BLOCKER 2 — The live rulesets have not been verified or backed up.**

Phase 1 did not deploy anything, and **what the live Firebase project is currently serving has not
been checked**. The Firebase CLI is unauthenticated (BLOCKER 1) and the Console was not opened, so
any statement about the live rules would be an assumption, not a finding.

This matters in both directions: you must not deploy without knowing what you are replacing, and you
must not claim the exposure is or is not active without looking.

**Owner action — record the answers before deploying:**

1. Open **Firestore → Rules** in the Firebase Console.
2. Record the **last published timestamp / version** of the live ruleset.
3. **Copy the currently published rules to a local backup file.**
4. Open **Storage → Rules** for the actual default bucket (see BLOCKER 3).
5. Record the **bucket name** and its currently published rules.
6. **Compare** both against the baseline repository rules (`3de2096`) and the new rules (`e5e17d5`).
7. Only then decide to deploy — knowing exactly what is being replaced.

If the live rules match the baseline repository rules, the confirmed exposure is still active:
`chats`, `conversations`, their `messages` subcollections and `notifications` readable **and
writable** by any authenticated session, and `users/**` **bulk-readable** by any authenticated
session (profile writes were already self-scoped).

**BLOCKER 3 — The actual default and additional Storage buckets have not been verified.**

Project ID is consistent everywhere (**PASS** — see §A.2). The **bucket name is not**:

| Source | Bucket |
|---|---|
| `android/app/google-services.json` | `shoofha-d4705.firebasestorage.app` |
| `lib/firebase_options.dart` — Android (line 55) | `shoofha-d4705.firebasestorage.app` |
| `lib/firebase_options.dart` — iOS (line 63) | `shoofha-d4705.firebasestorage.app` |
| **`lib/firebase_options.dart` — Web (line 47)** | **`shoofha-d4705.appspot.com`** |

**How Firebase bucket naming actually works — do not shortcut this:**

- Default buckets created under the **older** convention are named `PROJECT_ID.appspot.com`.
- Default buckets created under the **newer** convention are named `PROJECT_ID.firebasestorage.app`.
- **An existing bucket's name does not automatically change to the new convention.** A project
  created under the old scheme keeps its `.appspot.com` default bucket name.
- A Firebase project has **one default bucket** associated with it, and may **additionally** contain
  separate, independent buckets.

Therefore the two names in this repository are **not** interchangeable and must **not** be assumed to
be aliases for the same bucket. What the drift actually tells us is only this: either the **web
config is stale or placeholder** (plausible — the web `appId` is literally `…:web:placeholder`), or
an **additional bucket exists**. **Which of those is true cannot be determined without inspecting the
live project.** The web `appId` being a placeholder is suggestive but is *not* proof that only one
bucket exists, so it cannot be used to skip this check.

This matters operationally because `firebase deploy --only storage` with no bucket target writes
rules to the **default bucket only**. Any additional bucket keeps whatever rules it currently has.

**Owner action:** in **Firebase Console → Storage**, record:

- the **actual default bucket name**;
- **every additional bucket**, if any;
- **which bucket the shipping apps actually use** (cross-check against `google-services.json` and the
  iOS `GoogleService-Info.plist`).

- **One bucket only** → the web entry is stale config drift. Proceed with §B; align
  `firebase_options.dart` in a later, separate task (**not** in this one).
- **More than one bucket needing the same rules** → **stop.** Configure
  [Firebase Storage deploy targets](https://firebase.google.com/docs/cli/targets) in `firebase.json`
  and deploy to each explicitly, so no bucket is silently left on old rules.

`firebase_options.dart` is deliberately **not** modified in this task.

### A.2 Project ID consistency — **PASS**

Verified read-only across every configuration source; all agree on `shoofha-d4705`:

| Source | Project ID |
|---|---|
| `.firebaserc` (`default` alias) | `shoofha-d4705` |
| `android/app/google-services.json` | `shoofha-d4705` |
| `lib/firebase_options.dart` — Android / iOS / Web | `shoofha-d4705` |
| `firebase use` | `shoofha-d4705` |

No second project and no project-level conflict. The bucket drift in BLOCKER 3 is a **bucket**-level
question, not a project-level one, and does not weaken this result.

### A.3 Standard preconditions

- [ ] `main` is at `e5e17d53a1597e7678c2247ee3ebea6bd7b4f738`, verified with
      `git ls-remote origin refs/heads/main`.
- [ ] Working tree clean; deploying from a checkout of that exact commit.
- [ ] Tests green immediately before deploying (§C).
- [ ] **BLOCKER 2 completed** — live Firestore and Storage rulesets inspected, their published
      timestamps recorded, and an explicit local backup copy taken from the Console. The Console
      keeps a ruleset history, but take the copy anyway so nothing depends on the Console UI.
- [ ] Deployer has permission to publish rules on `shoofha-d4705`.
- [ ] Record **who** deploys and the **UTC timestamp** of start and finish, in the table in §H.
- [ ] A second person is available to run the §D Group A smoke tests.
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

Split into two groups because **this deployment ships rules only, not the application.** Group A
validates what the deploy actually changed. Group B validates the merged app build, which is a
*separate* release and is not what any existing user is running.

> ### ⚠️ Old app versions will behave differently
>
> The new Arabic "chat unavailable" state, the disabled Visa row, and the legacy anonymous-session
> cleanup all live in the **merged application build** (`e5e17d5`), which is **not deployed**.
>
> If an older app version is in real use, deploying rules first means users on that build will hit
> raw `permission-denied` behaviour in chat — spinners, generic errors, or whatever the old code did
> — **instead of** the new unavailable message, until the merged app version ships.
>
> That is an expected consequence of a rules-only deployment, not a regression, and **must not be
> "fixed" by re-opening rules.** Weigh it when choosing the deployment window, and consider shipping
> the app build promptly afterwards.

### Group A — LIVE RULES TESTS

Run immediately after the rules deploy, against the live project. These need **no** new app build —
run them through an unprivileged Firebase mobile/web **client** SDK, or an instrumented
candidate/existing client build, using non-admin test identities. **Expected failures are successes
here.**

#### LIVE RULES TESTING REQUIREMENTS

Security Rules are enforced on **client** requests. Privileged access paths bypass them entirely, so
testing through one proves nothing about what a real user can do — and would produce a false pass.

**Must:**

- Use a Firebase **mobile/web client SDK** — not an admin or server library.
- Use **real, unprivileged Firebase Auth test identities**.
- Use **at least two distinct identities**, so self-access and cross-user denial are genuinely
  different subjects (A-6 vs A-7 are meaningless with only one identity).
- Include an **unauthenticated** context as well, where the test calls for it.

**Must not:**

- ❌ **Firebase Admin SDK** — it bypasses Security Rules by design.
- ❌ **Google Cloud server client libraries** (e.g. server-side Firestore/Storage clients).
- ❌ **Service-account credentials** of any kind.
- ❌ Treating **privileged Firebase Console data access** (browsing documents or files in the Console)
  as evidence of a client Security Rules outcome. The Console reads with elevated privilege; seeing
  or not seeing a document there says nothing about whether a client can.

**Rules Playground:** useful as a *supplementary* check and good for quickly localising which rule
matched. It is a simulator, not the live request path — **final verification must be a real
unprivileged client request against the live Firebase project.**

**Logging — record only:**

| Field | Example |
|---|---|
| operation | `read` / `write` / `delete` |
| rule path category | `chats/{id}`, `avatars/{uid}`, `stores/**` — **category, not a real id** |
| auth context type | `unauthenticated` / `authenticated-self` / `authenticated-other` |
| result | `allow` / `deny` |

**Never record** UIDs, tokens, document contents, file contents, real document paths containing
identifiers, conversation IDs, or any personal data — in test output, tickets, or chat.

| # | Check | Expected |
|---|---|---|
| A-1 | Read a chat you are not a participant of, via Firestore | **permission-denied** |
| A-2 | Read *any* chat via Firestore (contained for everyone) | **permission-denied** |
| A-3 | Read a chat `messages` subcollection document | **permission-denied** |
| A-4 | Read a legacy `conversations/**` document | **permission-denied** |
| A-5 | Read another user's `notifications/{id}` document | **permission-denied** |
| A-6 | Read another user's `users/{uid}` document (cross-read) | **permission-denied** |
| A-7 | Read your **own** `users/{uid}` document | **allowed** |
| A-8 | Direct Storage write to `stores/<any>/x.jpg` | **denied** |
| A-9 | Direct Storage write to `products/<any>/x.jpg` | **denied** |
| A-10 | Direct Storage write to `reels/<any>/x.mp4` | **denied** |
| A-11 | Direct Storage write to `avatars/<own uid>/x.jpg` | **denied** |
| A-12 | Read a `chat/` attachment | **denied** |
| A-13 | **Public storefront images still readable** — `stores/`, `products/`, `reels/`, `avatars/` | **readable** |

A-13 is the highest-risk regression in this deployment: it is the only thing the rules change could
break for ordinary users. Check it first.

A-1 … A-12 are already covered by the 53 emulator tests, so treat these as a live spot check, not a
re-derivation.

### Group B — CANDIDATE APP TESTS

Run against a **local or internal-QA build compiled from
`e5e17d53a1597e7678c2247ee3ebea6bd7b4f738`**. These validate the merged application, and **cannot**
be validated by the rules deployment alone.

| # | Check | Expected |
|---|---|---|
| B-1 | App opens as a guest (not signed in) | Public screens load normally |
| B-2 | Real login — phone / email / Google | Succeeds; session persists |
| B-3 | **Legacy anonymous cleanup** — cold start on a device that previously held an anonymous session | Anonymous session signed out; a real signed-in user is **never** signed out; startup not blocked |
| B-4 | Browse, search, cart | Unaffected |
| B-5 | **COD checkout end-to-end** | Order created |
| B-6 | **No fake order id** | Order number comes from the server — never `SH-<digits>` |
| B-7 | Open Messages | Clear Arabic unavailable message — **not** an endless spinner, **not** "no conversations" |
| B-8 | Visa / MasterCard at checkout | Visibly disabled with an Arabic reason; not tappable |
| B-9 | No fake success anywhere | No spinner-then-success; no order created for a failed payment |
| B-10 | Store / product / reel / avatar images | Render |

Group B does **not** gate the rules deployment. It gates the **application** release that should
follow it.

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
Restoring them re-opens P0-SEC-001 and P0-SEC-003 on the live Firebase project. It requires **explicit written owner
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

Firebase Console keeps a ruleset version history and can republish a previous version. Treat that
capability carefully, and reason about it precisely:

- **The known open baseline rules must never be republished automatically**, under any
  circumstances, as part of a rollback procedure.
- **The immediately previous live ruleset is currently unknown** — it has not been inspected
  (BLOCKER 2). It may or may not be the open baseline; assuming either way is unsupported.
- **Inspect and compare it before treating it as any kind of rollback candidate.**
- **If it matches the known open baseline**, restoring it requires **explicit written owner
  approval** and an accepted, documented decision to reinstate the known P0 exposure.
- **If it differs from the baseline**, it is an unreviewed ruleset — review it independently on its
  own merits before using it. "Not the baseline" does not mean "safe".
- **Ruleset history is evidence and recovery material, not automatic authorization to restore a
  version.** Availability in the Console is not permission.

Keep the BLOCKER 2 backup as a record of what the live project was serving. Whether it is ever a
legitimate restore target depends entirely on what the comparison in BLOCKER 2 shows.

---

## G. Anonymous Provider plan — NOT part of this deployment

The Anonymous sign-in provider is **not** disabled here, and nothing in this runbook changes Firebase
Console settings.

### What disabling the provider actually does — be precise

> **Disabling the Anonymous provider prevents new anonymous sign-in operations. It must not be
> described as automatically signing out existing anonymous sessions or revoking their tokens.**
>
> **Shipping the application build containing `clearLegacyAnonymousSession()` first ensures that
> older clients clear persisted anonymous authentication state on startup.**
>
> **Explicit session-token revocation, account disabling, or anonymous-user deletion would be
> separate owner-controlled operations and are not part of this runbook.**

That distinction drives the ordering below: the app build is what clears client-side auth state, and
the Console toggle is what stops new anonymous identities being created. They do different jobs, and
neither one substitutes for the other.

Do **not** claim that disabling the provider on its own signs out current sessions, invalidates
refresh tokens, deletes anonymous users, or leaves tokens "stranded". None of that is established
here, and none of it is required for this rollout.

### Recommended order — a later, separate task

1. **Verify and back up the live rules and buckets** (BLOCKERS 2 and 3).
2. **Deploy the fail-closed rules** (this runbook, §B).
3. **Run the Group A live-rules smoke tests** (§D Group A).
4. **Ship the candidate app build containing `clearLegacyAnonymousSession()`** — this is what clears
   persisted anonymous authentication state on older clients at startup.
5. **Verify real login methods** (phone, email, Google) **and cleanup behaviour** on a real device.
6. **Disable the Anonymous provider separately**, in Firebase Console → Authentication → Sign-in
   method. This blocks *new* anonymous sign-ins; it is not a cleanup mechanism.
7. **Re-test startup and authentication**, including a cold start on a device that previously held an
   anonymous session.

Token revocation and anonymous-user deletion are deliberately **not** steps here. If the owner later
decides either is warranted, that is a separate, owner-controlled decision with its own plan.

### What an anonymous identity can and cannot do under the reviewed rules

State this precisely — **do not claim it grants nothing:**

> Against the reviewed rules, an anonymous identity no longer grants access to the contained P0
> paths: `chats`, `conversations`, `notifications`, chat attachments, or direct Storage writes.
>
> It **may still** access its own Firebase-UID-scoped `users/{request.auth.uid}` document, and
> **public storefront assets remain publicly readable** (`stores/`, `products/`, `reels/`,
> `avatars/` — readable by anyone, authenticated or not).

So the residual capability is small but **not zero**. The reasons to disable the provider later are
therefore hygiene rather than emergency:

- remove an identity type the product does not need or use;
- reduce attack surface and auth-state complexity;
- prevent any future code from quietly depending on an ambient anonymous session.

Step 5 is safe only once step 3 has rolled out widely enough, and since the contained P0 paths are
already closed to anonymous sessions, there is no need to rush it.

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
| Group A (live rules) A-1 … A-13 | |
| Group B (candidate app build) B-1 … B-10 | |
| Live ruleset published timestamp recorded (BLOCKER 2) | |
| Actual default bucket name (BLOCKER 3) | |
| Additional buckets found (BLOCKER 3) | |
| Monitoring start / end (UTC) | |
| Issues observed | |
| Rollback performed? | |

---

## Confirmation of scope

This document is **preparation only**. During Phase 1.1:

- Firebase Rules were **NOT** deployed.
- The application was **NOT** deployed.
- Firebase Console was **NOT** opened and no Console setting was changed.
- The Anonymous provider was **NOT** disabled.
- Phase 2 was **NOT** started.

**What was therefore NOT established:** the live Firestore and Storage rulesets were not inspected,
so this document makes **no verified claim** about what the live Firebase project is currently
serving. Statements about exposure are conditional on the live rules still matching the baseline
repository rules — which is exactly what BLOCKER 2 exists to determine.

</details>

---

## Outcome (post-execution)

The historical section above has been **superseded**. BLOCKER 2 was resolved by
the actual rollout: the live rulesets **were** inspected and verified in the
Firebase Console, and the fail-closed rules are now live in `shoofha-d4705`.
BLOCKER 3 was resolved likewise — the default bucket is
`shoofha-d4705.firebasestorage.app` and no additional bucket exists.

See the status table at the top of this document for the verified outcome.
