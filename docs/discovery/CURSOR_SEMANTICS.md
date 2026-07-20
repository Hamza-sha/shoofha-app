# CURSOR_SEMANTICS — hardened feed pagination (SD2A)

Implementation: `Infrastructure/Feed/FeedCursorProtector.cs` (+ `FeedAssemblyService`).
SD1's unsigned cursor + 120 s cache is replaced by a **signed, versioned session
token**; the assembly cache is now an optimization, not the only stability
mechanism.

## Format (v2)
`base64url(json).base64url(hmac_sha256(body))` — payload:
`{ v: 2, s: seed, o: offset, a: account_id, sf: surface, e: experiment_id, g: generated_at_unix }`
Key: SHA-256 derived from `JWT:SecretKey` (server-only). The cursor carries no
data its owner doesn't already know about itself; `feed_request_id` is returned
per page in the response body (each page has its own request id for
measurement — the SESSION identity is `(account, surface, seed, g)`).

## Validation matrix
| Condition | Result | HTTP |
|---|---|---|
| No cursor | fresh session (new seed, offset 0) | 200 |
| Signature mismatch / malformed / garbage | `FEED_CURSOR_INVALID` | 400 |
| Account in cursor ≠ ACTIVE account | `FEED_CURSOR_INVALID` (P2 can never ride P1's session) | 400 |
| Surface mismatch | `FEED_CURSOR_INVALID` | 400 |
| Experiment id ≠ current variant | `FEED_CURSOR_EXPIRED` (never silently mixes two assemblies) | 410 |
| Older/newer version (incl. SD1 v1 payloads) | `FEED_CURSOR_EXPIRED` | 410 |
| Age > `Feed:CursorTtlSeconds` (900 s) | `FEED_CURSOR_EXPIRED` | 410 |

`g` is carried through re-encoding — TTL runs from the FIRST page; paging cannot
keep a session alive forever.

## Stability guarantees
- Ordering: score desc → **ordinal item key** (stable tiebreak for equal scores);
  the whole pipeline is deterministic for (data, account, surface, seed).
- The ranked id-list is pinned in Redis for max(`AssemblyCacheTtlSeconds`,
  `CursorTtlSeconds`) — within a live session, pages slice ONE ordering: no
  duplicates, no skips. If Redis evicts, deterministic re-assembly reproduces the
  list on unchanged data; on changed data the client's dedupe-by-key guard and
  the per-page eligibility re-gate keep the UX correct (documented residual).
- Offsets advance by `limit` even when the re-gate drops an item from a page
  (dropped ≠ skipped: it became ineligible).

## Client recovery (Flutter)
`DiscoveryFeedController` treats HTTP 410 as "session over": ONE automatic
full refresh (guarded against loops), never an append — two assemblies are
never mixed. 400 `FEED_CURSOR_INVALID` is surfaced as an error (our client
cannot produce it honestly).

## Versioning
`v` is inside the signed body. Unknown versions → `FEED_CURSOR_EXPIRED`, so any
future format change degrades to a clean refresh for stale clients.
