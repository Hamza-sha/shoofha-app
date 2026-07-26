# Firebase Security Rules Tests

Emulator-backed tests for `firestore.rules` and `storage.rules`.
They cover the Phase 1 P0 containment findings (**P0-SEC-001**, **P0-SEC-003**).

These tests run entirely against **local emulators**. They never touch the real
`shoofha-d4705` project, need no credentials, and cannot read or modify production data.

## Prerequisites

- Node.js 18+ (verified on v24.12.0)
- Java 11+ — the Firestore and Storage emulators are JVM processes (verified on OpenJDK 21)
- `firebase-tools` — used via `npx`, or install globally:

```bash
npm install -g firebase-tools
```

## Install

```bash
cd firebase-tests && npm install
```

## Run

```bash
cd firebase-tests && npm test
```

This starts the Firestore + Storage emulators, runs the suites, and shuts the emulators
down. Nothing is left running. Ports come from the `emulators` block in the repo-root
`firebase.json` (Firestore `8181`, Storage `9199`) — change them there if they clash locally.

Watch mode while iterating on rules:

```bash
cd firebase-tests && npm run test:watch
```

## Expected result

```
Test Files  2 passed (2)
     Tests  53 passed (53)
```

(26 Firestore + 27 Storage.)

## Why so many tests assert *denial*

The rules are in **fail-closed containment**, not participant-scoping. Chat documents
store backend PostgreSQL UUIDs in `participants`, while `request.auth.uid` is a Firebase
UID from an unrelated namespace, and no mapping exists between them anywhere in the
codebase. A `request.auth.uid in resource.data.participants` rule would compare two
unrelated identifiers — it would look secure while proving nothing.

To be precise about the mechanism: Storage Rules **can** read Firestore via
`firestore.get()` / `firestore.exists()`. What is missing is a trustworthy,
**server-managed** mapping document to read — a client-writable one would let a user
grant themselves ownership. The blocker is the absent identity binding, not the platform.

So Firestore chat/messages/notifications and **all** Storage writes — `stores/`,
`products/`, `reels/`, `chat/` and `avatars/` — are denied for **everyone**, including
genuine participants. One test states this explicitly:

> `a signed-in user cannot read a chat they are a participant of either`

That test is a deliberate tripwire. If it ever starts failing, containment has been
lifted — either intentionally (good, update the test alongside the rules) or by accident
(bad, you have just reopened P0-SEC-001).

`avatars/**` is denied too. That is **not** an ownership check — the avatar feature does
not use Firebase Storage at all. `avatar_url` is a backend-owned Postgres column served by
`AccountsController` / `UsersController`; Flutter only reads and renders it, and nothing
uploads to `avatars/`. Reads stay public so objects already in the bucket keep rendering,
and any future avatar upload must go through a backend-owned endpoint.

## Verified regression value

Measured on the **original Phase 1 rules suite (50 tests), before the review additions**:
run against the pre-fix rules from baseline commit `3de2096`, **28 of those 50 failed**.

```bash
git stash push firestore.rules storage.rules   # revert rules to baseline
cd firebase-tests && npm test                  # 28 failed | 22 passed  (50-test suite)
cd .. && git stash pop                         # restore the fixed rules
```

The suite has since grown to **53** tests (the review added avatar create/update/delete
coverage). The 28/50 figure is the historical red-to-green measurement for the original
suite and is deliberately not restated against the current total.

That is the measured evidence that the baseline rules allowed cross-account chat reads,
message tampering, cross-user notification reads, cross-user profile reads, and
cross-store asset overwrites.

## Deploying rules (owner action — not automated)

```bash
firebase deploy --only firestore:rules,storage
```

Run the tests first. Deploying the contained rules will stop the Firestore-backed chat UI
from loading — that is intended, and the app's capability gate
(`firebaseChatEnabled`) shows an explicit "unavailable" state rather than a spinner.
