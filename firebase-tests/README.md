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
     Tests  50 passed (50)
```

## Why so many tests assert *denial*

The rules are in **fail-closed containment**, not participant-scoping. Chat documents
store backend PostgreSQL UUIDs in `participants`, while `request.auth.uid` is a Firebase
UID from an unrelated namespace, and no mapping exists between them anywhere in the
codebase. A `request.auth.uid in resource.data.participants` rule would compare two
unrelated identifiers — it would look secure while proving nothing.

So Firestore chat/messages/notifications and Storage writes under
`stores/`, `products/`, `reels/`, `chat/` are denied for **everyone**, including genuine
participants. One test states this explicitly:

> `a signed-in user cannot read a chat they are a participant of either`

That test is a deliberate tripwire. If it ever starts failing, containment has been
lifted — either intentionally (good, update the test alongside the rules) or by accident
(bad, you have just reopened P0-SEC-001).

`avatars/{uid}` is the one path that keeps a real ownership check, because the path
segment *is* the Firebase UID, so the comparison is between matching namespaces.

## Verified regression value

Run against the pre-fix rules from baseline commit `3de2096`, **28 of these 50 tests fail**:

```bash
git stash push firestore.rules storage.rules   # revert rules to baseline
cd firebase-tests && npm test                  # 28 failed | 22 passed
cd .. && git stash pop                         # restore the fixed rules
```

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
