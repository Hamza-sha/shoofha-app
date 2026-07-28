# ADR — Chat identity and the authoritative chat data store

* **Status:** Proposed — **awaiting owner decision**
* **Date:** 2026-07-26
* **Supersedes:** nothing. First formal decision record for chat.
* **Related:** `docs/remediation/PHASE_1_SECURITY_REPORT.md`,
  `docs/architecture/AUTH_IDENTITY_TARGET_STATE.md`

> **This ADR is the owner approval gate for Workstream 2.** No chat
> implementation work has been performed beyond containment. Nothing in this
> branch commits the project to either option.

---

## 1. Context

Chat is currently **secure but non-functional**. Phase 1 closed the Firestore
`chats/`, `conversations/` and `notifications/` paths fail-closed, because chat
documents store `participants: [<backend user UUID>, <backend store UUID>]`
while `request.auth.uid` is a Firebase Auth UID from an unrelated namespace,
with no mapping between the two anywhere in the repository.

A rule like `request.auth.uid in resource.data.participants` would compare two
unrelated identifier spaces. It would look secure, deny every legitimate user,
and prove nothing.

### 1.1 What actually exists today (verified, not assumed)

| Component | State | Evidence |
| --- | --- | --- |
| Firestore chat rules | deny all | `firestore.rules` — `chats/`, `conversations/`, `notifications/` → `if false`; 53/53 emulator tests confirm |
| Storage `chat/**` | deny read **and** write | `storage.rules` |
| `FeatureGates.firebaseChatEnabled` | `false` | `lib/core/config/feature_gates.dart:90` |
| Flutter chat implementation | **Firestore only** | `messages_controller.dart:127,144,189,219,233` all call `FirebaseChatService`; `chat_screen.dart:453,551` likewise |
| Containment UX | correct | `messages_controller.dart:82` Arabic message, `isLoading: false`, and **no Firestore call is issued** |
| **.NET REST messaging** | **complete** | `MessagesController.cs` — 8 endpoints, all `[Authorize]` + `[RequireAccountContext]` |
| **.NET SignalR hub** | **exists and is authorized** | `ChatHub.cs` — `[Authorize]`, server-authorized groups only, `SendMessage`, `JoinConversation`, `SendTyping` |
| `NotificationsController` | exists | 93 lines |
| Backend identity model | account UUIDs in PostgreSQL | `IAccountContext` (`AccountId`, `UserId`, `HasPermission`) |
| **`lib/core/api/message_api.dart`** | **DEAD CODE, and wrong** | zero callers outside itself; see 1.2 |
| **Flutter SignalR client** | hand-rolled, partial | see 1.3 |

### 1.2 The existing Flutter REST message client does not match the .NET API

`MessagesController` is mounted at `[Route("api/v1")]` with method-level paths,
so its real routes are:

```
GET    /api/v1/conversations
POST   /api/v1/conversations
GET    /api/v1/conversations/{id}
GET    /api/v1/conversations/{id}/messages     (page, per_page)
POST   /api/v1/conversations/{id}/messages
PUT    /api/v1/conversations/{id}/read
DELETE /api/v1/messages/{id}
```

`lib/core/api/message_api.dart` calls:

```
GET  /messages/conversations          → /api/v1/messages/conversations   ✗
GET  /messages/{conversationId}       → wrong shape                      ✗
POST /messages/{storeId}/send         → wrong shape                      ✗
PUT  /messages/{conversationId}/read  → wrong shape                      ✗
```

Only the first is even close, and it is still wrong. **`MessageApi` has no
callers anywhere in `lib/`** — it is a leftover Python-era client. So "chat
already works over REST in Flutter" is false; the client half does not exist.

### 1.3 The Flutter realtime client is a partial hand-rolled SignalR implementation

`lib/core/services/realtime_service.dart` opens a raw `WebSocketChannel` to
`/hubs/chat?access_token=…&account_id=…` and manually writes the SignalR JSON
handshake (`{"protocol":"json","version":1}`, line 42) and splits frames
on the record separator. It is wired into `active_account_notifier.dart`.

It works for *receiving* invocations, but it is not a SignalR client: no
`/negotiate`, no keep-alive/ping response, no automatic reconnection, no
invocation-result correlation. Whatever option is chosen, this needs work.

---

## 2. Decision drivers

1. **A single authoritative identity.** Two identity namespaces is the root
   cause of the current containment.
2. **A single authoritative data store.** Two chat stores means two
   authorization models and a permanent reconciliation problem.
3. **Authorization must be expressible.** Rules that cannot express ownership
   are not rules.
4. **No security theatre.**
5. Cost, operational complexity, and how much already-working code is reused.

---

## 3. Option A — Firebase custom tokens

.NET mints a Firebase custom token whose `uid` **is** the backend account UUID
(or which carries `account_id` / `store_id` custom claims). Firestore rules then
express real participant checks.

### Required work

1. `.NET` gains a custom-token minting endpoint. This requires the Firebase
   Admin SDK and a **service-account credential** — the same credential class
   currently pending rotation (`docs/runbooks/FIREBASE_SERVICE_ACCOUNT_ROTATION.md`).
2. Flutter exchanges its backend JWT for a custom token and calls
   `signInWithCustomToken`, with refresh handling on expiry (1 hour).
3. Firestore rules rewritten to participant rules, plus emulator tests.
4. A second authorization model is written and maintained in the rules
   language, duplicating what `MessagesController` already enforces.
5. Storage `chat/**` rules reworked for attachments.
6. Migration of any existing Firestore chat data.

### Assessment

**Pros**

* Realtime and offline persistence come free from the Firestore SDK.
* Reuses the existing Flutter chat UI, which is already written against
  `FirebaseChatService`.

**Cons**

* **Introduces a hard dependency on a long-lived service-account key**, at
  precisely the moment the project is trying to reduce that exposure.
* **Two authorization models, permanently.** Every future rule (moderation,
  blocking, retention) must be implemented twice and kept in agreement.
* **Two data stores.** Messages live in Firestore; orders, accounts and stores
  live in PostgreSQL. No foreign keys, no joins, no transactional consistency
  between a message and the order it refers to. Chat already references
  products and orders (`chat_screen.dart` shares products and creates orders).
* Makes the *existing, complete, tested* `MessagesController` and `ChatHub`
  dead code.
* Firestore read/write costs scale per message and per listener.

---

## 4. Option B — .NET REST + SignalR as the authoritative chat system

Retire Firestore chat. Serve chat from the existing `MessagesController` and
`ChatHub`.

### Required work

1. Rewrite `lib/core/api/message_api.dart` against the real .NET routes (§1.2).
2. Rewire `messages_controller.dart` and `chat_screen.dart` from
   `FirebaseChatService` to the REST client.
3. Harden the realtime client (§1.3): negotiation, keep-alive, reconnection with
   backoff, resubscribe on reconnect. Prefer a maintained SignalR Dart client
   over the hand-rolled one.
4. Attachments through the new authorized upload endpoint
   (`docs/remediation/UPLOAD_SECURITY_REPORT.md`), with a **private**
   destination — chat attachments must not be world-readable.
5. Local cache for offline/history (`sqflite` is already a dependency).
6. Delete `FirebaseChatService`; keep the Firestore deny rules permanently.

### Assessment

**Pros**

* **One identity** — the backend account UUID, already resolved per request by
  `IAccountContext`.
* **One authorization model** — `[Authorize]` + `[RequireAccountContext]` +
  `Permissions.Messages*`, enforced against the same database that issued the
  UUIDs. Already implemented and already covered by `MessagingTests`.
* **One data store.** Messages sit alongside orders, products and accounts, so
  a message referencing an order is a real relation.
* **No new credential.** Needs no service-account key at all.
* Reuses the larger and more security-critical half of the work — the server.
* Cost is the existing PostgreSQL/Redis footprint.

**Cons**

* Realtime, offline and retry semantics must be built rather than inherited
  from the Firestore SDK. This is the genuine cost of this option.
* Flutter chat UI needs rewiring.
* `ChatHub` scaling beyond one instance needs a Redis backplane (Redis is
  already deployed).

---

## 5. Recommendation

**Option B — .NET REST + SignalR is the authoritative chat system.**

Reasoning, in order of weight:

1. **Option A does not remove the two-namespace problem; it bridges it.** It
   keeps two identity systems in play and adds a token-exchange path that must
   stay correct forever. Option B removes the second namespace from chat.
2. **Option A requires a long-lived service-account key** to mint custom
   tokens, directly contradicting the in-flight effort to eliminate exactly
   that credential.
3. **Option A permanently duplicates the authorization model.** The .NET side
   already enforces participant and account ownership correctly and is tested.
   Duplicating that in the rules language is the expensive kind of duplication:
   silent divergence, and every future rule written twice.
4. **The data belongs together.** Chat already references products and orders.
5. **Option B reuses the harder half.** `MessagesController` (8 authorized
   endpoints) and `ChatHub` (server-authorized groups) already exist. Option A
   discards them.

The honest cost: Option B means building realtime/offline behaviour the
Firestore SDK gives away. That work is bounded and well understood, and the
partial client in `realtime_service.dart` needs replacing under either option.

### 5.1 What must NOT be done

* Do **not** re-open Firestore chat rules to make the current UI work. That
  restores the P0 finding.
* Do **not** maintain both stores. There is no migration requirement that
  justifies it — Firestore chat data is inaccessible today and no user-visible
  feature depends on it.

---

## 6. Security, data and operations (for the recommended option)

**Security model.** Transport TLS; identity from the backend JWT; authorization
by `[Authorize]` + `[RequireAccountContext]` + `Permissions.MessagesView` /
`MessagesSend` / `MessagesDeleteOwn`; participant membership checked against
PostgreSQL. Firestore chat paths stay denied forever as defence in depth.

**Identity model.** One namespace: the backend account UUID. No Firebase
identity is involved in chat at all.

**Data ownership.** PostgreSQL is authoritative for conversations and messages.
Attachments live in object storage under a **private** prefix, referenced by URL
from the message row.

**Migration.** Firestore chat data is currently unreadable by clients (rules
deny). If the owner wants history preserved, it must be exported with the Admin
SDK **before** the Firestore collections are deleted — an owner-run, one-off
task. Otherwise chat starts empty, which is acceptable because no released
build has working chat.

**Realtime.** SignalR over WebSocket, groups keyed by account and conversation,
joined only after a server-side authorization check (already implemented).

**Offline/reconnect.** Local cache of the last N messages per conversation;
exponential backoff reconnect; resubscribe and fetch-since-last-id on
reconnect; optimistic send with an explicit failed state — never a silent drop.

**Deployment complexity.** No new infrastructure. Redis backplane for
`ChatHub` when scaling past one instance.

**Operational cost.** Absorbed by existing PostgreSQL/Redis. No per-message
Firestore billing.

**Testing plan.** Participant authorization (non-participant read/write/delete
denied); cross-account isolation; pagination; unread counters; hub group
authorization; reconnect/resubscribe; attachment ownership and MIME validation;
Flutter controller tests against a faked API.

**Rollback plan.** Chat is already non-functional, so the rollback target is
"contained", not "previous working chat". Ship behind a
`FeatureGates.dotnetChatEnabled` flag; flipping it false returns the app to the
current Arabic unavailable state. The Firestore deny rules are never touched, so
rollback cannot re-open a security hole.

---

## 7. Owner decision required

- [ ] **Option B (recommended)** — .NET REST + SignalR authoritative; delete
      Firestore chat; keep deny rules permanently.
- [ ] **Option A** — Firebase custom tokens; accepts a service-account
      dependency and two authorization models.
- [ ] **Defer** — chat stays contained. Nothing breaks; the app ships without
      messaging.

Also required if history matters:

- [ ] Export existing Firestore chat data before deletion? **Yes / No**

Until a box is ticked, chat remains contained and no chat implementation work
will start.
