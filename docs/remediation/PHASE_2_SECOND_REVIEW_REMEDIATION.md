# Phase 2 — second independent review, remediation record

* **Branch:** `phase2/identity-api-parity-release-readiness`
* **Starting HEAD:** `09bde3d1b179feec4a1ba3c02dd3cc27188ddedb`
* **Constraint set:** no push, no PR, no deploy, no Firebase Console change, no
  Anonymous-provider change, no rules change, no user deletion, no token
  revocation, card payments stay disabled, COD preserved.
* **Verdict claimed by this pass:** none. It is not APPROVED, and a further
  independent review is required.

---

## 1. The pattern the second review exposed

Three findings from the first remediation pass had been recorded as **FIXED**
while the defect they named was still reachable. They failed the same way:

> The mechanism was built correctly, and was not connected to the path that
> mattered.

* A request hash computed **after** the body had already been consumed.
* A claim row that recorded *intent* and was read as *completion*.
* An upload authorization that guarded a door standing beside an open wall.

In every case the tests written against the mechanism in isolation passed. A
`DefaultHttpContext` has nobody to drain the request body; a single-threaded
test never races a claim; an upload test never asks what the field it protects
will actually accept. **A test that cannot express the failure is not evidence
against it.** That is the standing lesson from this pass, and it is why the new
tests run over real HTTP and a real relational engine.

---

## 2. Merge blockers

| # | Finding | Disposition | Where |
| --- | --- | --- | --- |
| MB1 | `EnableBuffering()` called inside an action filter, after model binding had drained the body → the request hash was the hash of an **empty body** on every real request | **FIXED NOW** | `WebApi/Middleware/IdempotencyMiddleware.cs`, registered after `UseRouting`/`UseAuthentication` and before `MapControllers`. `[Idempotent]` became a plain marker attribute so it reaches endpoint metadata |
| MB2 | The action executed **before** the record was created → two concurrent requests with one key created two orders and decremented inventory twice | **FIXED NOW** | An `in_progress` claim is inserted under the unique index on `(AccountId, Key, Endpoint)` in its own DbContext scope, before the action runs |
| MB3 | A claim with `CompletedAt = null` was treated as permanently processed → a process that died after claiming made every Stripe retry a no-op, forever and silently | **FIXED NOW** | `StripeWebhookController` distinguishes completed / actively-claimed / stale, bounded by a lease on `ClaimedAt`, with atomic reacquisition under a `ClaimToken` concurrency token |

### MB1 — what the hash now covers

Authenticated `AccountId` · HTTP method · normalized route template · concrete
path · query string · exact raw request body, streamed through an incremental
SHA-256 and never materialised as a string. The stream is rewound so MVC binds
the identical bytes — asserted directly, because forgetting that is the mirror
image of the original bug.

Neither the key, the hash material nor the body reaches a log line.

### MB2 — the loser's paths, in order

| Situation | Response |
| --- | --- |
| Different payload | **409 immediately.** Never waits, never reuses |
| Completed | Replay the stored response verbatim, with `Idempotent-Replay: true` |
| Active claim | Bounded wait, then replay; on timeout a typed **retryable 409** with `Retry-After` |
| Expired lease | Reacquired with one conditional UPDATE guarded by `ClaimToken` |

**Retry policy, stated:** only a 2xx pins a key. A non-2xx response or a thrown
action releases the claim, so a transient failure is not converted into a
permanent refusal. An unreleased claim is recovered by the lease rather than
being permanent.

### MB3 — the three states

| State | Meaning | Response |
| --- | --- | --- |
| `CompletedAt` set | Processed | Duplicate-safe **200** |
| `CompletedAt` null, lease unexpired | Another delivery is working on it | **409**, so Stripe retries |
| `CompletedAt` null, lease expired | Abandoned | Reacquire and process |

**Why 409 and not a bare acknowledgement** for an active claim: acknowledging
would be a lie with consequences. If the other delivery then fails it releases
its claim, and nobody retries an event we already told Stripe was handled. A
redelivery costs one HTTP request; a lost payment event does not.

The business change and the completion marker commit **together** inside one
transaction, so "the order changed" and "the event was processed" become true at
the same instant or not at all.

---

## 3. Release-blocking fixes included

| # | Finding | Disposition |
| --- | --- | --- |
| RB1 | Upload rate limit partitioned on `User.Identity.Name` — the **display name** — with a shared constant fallback | **FIXED NOW** — `ClaimTypes.NameIdentifier`, falling back to IP and then to the connection id. Applied to the **global** limiter too, which had the same defect for every endpoint |
| RB2 | `Review.VideoUrl` accepted any string, so the hardened upload endpoint could simply be bypassed | **FIXED NOW** — `UploadReferences` records what each upload was authorized to be; create **and update** accept only a URL that resolves there |
| RB3 | `DELETE /api/v1/upload` had no dedicated rate limit | **FIXED NOW** — `upload-delete` policy, 30/min. Ownership verification unchanged |
| RB4 | Payment status update and stock compensation committed separately | **FIXED NOW** — one transaction; the compensation service joins an ambient transaction explicitly rather than by catching an exception |
| RB5 | Partial refund set `IsPaid = true` unconditionally | **FIXED NOW** — `IsPaid` is left exactly as it was. A partial refund is not evidence an order was ever paid |
| RB6 | No retention for `IdempotencyRecords` / `ProcessedWebhookEvents` | **FIXED NOW** — `PaymentIntegrityRetentionJob`, daily |

### RB1 — why not the account id

The review asked for "AccountId **or** `ClaimTypes.NameIdentifier`". The user id
is the correct choice here and the account id is not available: the rate limiter
runs as middleware, before MVC, and the only account identifier present at that
point is the client-supplied `X-Shoofha-Account-Id` header, which is unvalidated
there. Partitioning on it would let a caller evade the limit by rotating the
header. The user id is at least as strict — one user with several accounts shares
one budget rather than multiplying it.

### RB6 — the three retention windows

| What | Window | Why that one |
| --- | --- | --- |
| Idempotency **response body** | 24h | It is the sensitive part — buyer name, phone snapshot, delivery address, order contents. Dropped first and separately. **The record survives**, so a late retry still cannot re-execute; it gets `IDEMPOTENCY_RESPONSE_UNAVAILABLE` instead of a fabricated response |
| Idempotency **record** | 7d | Beyond any plausible client retry |
| **Webhook event** | 30d | Stripe retries for up to three days. Forgetting early is not a privacy improvement, it is a double-applied refund |

Rows whose outcome nobody established — an in-progress claim, an incomplete
webhook claim — are **never** deleted by age. The first would let a retry run the
action again; the second is the only evidence that an event was lost.

The request body was already reduced to a hash so this table would not become a
second copy of the buyer's data. Keeping the *response* verbatim and forever put
it back by another route: "we only store a hash" was true of one column and
false of the row.

---

## 4. Documentation corrections made

| Claim | Correction |
| --- | --- |
| Idempotency **FIXED** | Restated: the first replacement failed in the real pipeline and under concurrency. Marked fixed only now, with real-HTTP and relational concurrency tests |
| Webhook dedup **complete** | Restated: existence of a claim row was read as completion. Marked complete only now, with stale-claim recovery |
| B7 upload limit "20/min **per account**" | Corrected to per authenticated **user identity**, with the reason it is not per account |
| Review-video authorization "RESOLVED" | Restated in two parts; part two (stored `VideoUrl` validation) was still open when part one was called resolved |
| "checked **before** reading the body" / "before a single byte is read" | Corrected. MVC's form reader has already parsed the multipart body to materialise the `IFormFile`. What is true: no byte is inspected, stored or forwarded to storage before authorization, and the transfer is bounded by `RequestSizeLimit` |
| "59 further payment tests" | Corrected to **96**, itemised per suite from `dotnet test --list-tests`. The old header did not match even its own itemisation (19 + 13 + 8 = 40) |
| `StripeWebhookDedupTests`, `RefundHandlingTests` | Neither class ever existed. Replaced with the real names |
| Firebase rules 53/53 | Re-executed against live emulators on 2026-07-27 (26 Firestore + 27 Storage). Recorded as a re-run, and the rules files are unchanged by this pass |

---

## 5. Tests actually run (2026-07-27)

| Command | Result |
| --- | --- |
| `flutter analyze` | 13 issues, all `info` — 0 warnings, 0 errors |
| `flutter test` | **75 / 75 passed** |
| `flutter test test/security/` | **42 / 42 passed** |
| `cd firebase-tests && npm ci && npm test` | **53 / 53 passed** (26 Firestore + 27 Storage) against live emulators |
| `dotnet build` | Succeeded, 0 errors |
| `dotnet test` | **458 / 459 passed**, 1 failure |

The single .NET failure is
`SignalREndToEndTests.SignalR_Client_HubConnection_Protocol_Negotiation_Test`.
It fails identically to before this pass, for the same reason: it boots the real
`Program.cs` through `WebApplicationFactory`, and Hangfire initialises
PostgreSQL storage at startup. `Npgsql … Connect` fails because no PostgreSQL is
running here. Missing infrastructure, not a regression — release gate B9.

---

## 6. What this pass explicitly does NOT do

* Does not enable card payments. `electronicPaymentsEnabled` stays `false`.
* Does not apply any migration to any database. Three were generated locally
  (`ReshapeIdempotencyRecordForClaims`, `AddWebhookClaimToken`,
  `AddUploadReferences`) — gates B13 and B14.
* Does not verify the relational behaviour on **PostgreSQL**. SQLite is a real
  relational engine and proves the unique constraints, the concurrency-token
  update and the transaction rollback, but it is not the deployment target and
  no PostgreSQL instance or container runtime exists in this environment — gate
  B15.
* Does not change any Firebase rule, Console setting, or the Anonymous provider.
* Does not resolve the review-video **replacement** problem — gate B16.
* Does not convert `double` money columns to `decimal` — gate B6.
* Does not implement EXIF/GPS stripping — gate B11.
* Does not connect push notifications to a provider or a caller — gate B5.
* Does not claim APPROVED.
