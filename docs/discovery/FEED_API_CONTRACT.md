# FEED_API_CONTRACT — GET /api/v1/feed (SD1)

Auth: JWT + `[RequireAccountContext]` — the acting identity is ALWAYS the validated
active account (`X-Shoofha-Account-Id` header → `IAccountContext`). Nothing
identity-related is accepted in the query. Guests: no feed (public browsing keeps
using the public stores/products endpoints).

## Request (query string, snake_case)
| Param | Type | Notes |
|---|---|---|
| `surface` | string | canonical: `home_for_you` \| `home_following` \| `explore` \| `nearby` \| `products` \| `stores` (default `home_for_you`). Legacy aliases `home`/`reels` map to `home_for_you`. Unknown ⇒ 400 `FEED_SURFACE_INVALID`. Per-surface source allowlists: `Feed:SurfaceSources` (home_following is STRICT following-only; products/stores force their item type). |
| `cursor` | string | opaque **signed v2 session token** — see CURSOR_SEMANTICS.md. Omit for a fresh session. Tampered/foreign ⇒ 400 `FEED_CURSOR_INVALID`; TTL/experiment-change/version ⇒ 410 `FEED_CURSOR_EXPIRED` (client refreshes). |
| `limit` | int | clamped 1..50; default `Feed:DefaultPageSize` (20) |
| `locale` | string | reserved (not used in SD1) |
| `lat`, `lng` | double | optional; validated ranges else 400 `FEED_LOCATION_INVALID` |
| `category` | string | optional category filter |
| `content_types` | csv | subset of `reel,product,store`; unknown values ignored |

## Response
```json
{
  "items": [ ... ],
  "next_cursor": "eyJ2IjoxLCJzZWVkIjo…",   // null when exhausted
  "has_more": true,
  "feed_request_id": "uuid",                // join key for events + FeedRequestLog
  "experiment_id": "feed_ranking_v1:control",
  "generated_at": "2026-07-18T09:00:00Z",
  "cache_hint_seconds": 30
}
```

Each item:
```json
{
  "id": "…", "item_type": "reel|product|store",
  "position": 17,
  "candidate_source": "following",
  "reason_code": "FOLLOWING",
  "tracking_token": "opaque-base64url",
  "reel":    { "id", "store_id", "store_name", "store_category", "store_logo_url",
               "video_url", "caption", "likes_count", "views_count", "created_at",
               "is_saved", "is_store_followed" },
  "product": { "id", "store_id", "store_name", "name", "price", "discount_price",
               "category", "image_url", "in_stock", "created_at", "is_saved" },
  "store":   { "id", "name", "slug", "category", "logo_url", "cover_url",
               "rating", "rating_count", "distance_km", "is_followed" }
}
```
Exactly one of `reel|product|store` is set. `is_saved` / `is_followed` are the
ACTIVE account's interaction state.

**Never exposed:** EF entities/navigation graphs, raw ranking feature values or
scores, private User identity (user_id, email, phone), owner ids, IBAN,
verification documents, fraud/integrity internals, secrets. Enforced by typed
DTOs (`Application/DTOs/FeedDtos.cs`) + a test that scans the serialized
response for forbidden keys.

## Anonymous discovery policy (explicit)
Guests never get `/feed` (it is account-scoped by definition). Public browsing
uses the public chronological endpoints: `GET /api/v1/reels` (now real —
`ReelsController`, legacy `reels/total/page/per_page` contract, literal `search`
text match, `following_only` requires an account), `GET /stores`, `GET /products`.
Signed-in surfaces require JWT + `[RequireAccountContext]`.

## Cursor & ordering semantics (summary — full spec in CURSOR_SEMANTICS.md)
- Cursor encodes `(version, session_seed, offset)` — base64url JSON, ≤256 chars,
  server-validated. Corrupt/foreign cursors silently start a fresh session (never
  an error, never another account's data — the cursor carries no identity).
- A request WITHOUT a cursor starts a new assembly session: new seed ⇒ freshly
  assembled, deterministically ranked list (all pipeline tie-breaks and
  exploration sampling are seeded by `session_seed`).
- The ranked id-list is cached per `(account, surface, seed)` for
  `Feed:AssemblyCacheTtlSeconds` (default 120 s), so successive cursor pages
  slice ONE stable ordering: stable pagination, no duplicates, no reshuffle
  mid-scroll. After TTL expiry the same seed re-assembles deterministically —
  identical result if the underlying data hasn't changed; if it has, the client's
  dedupe-by-key guard (and the server's per-page re-gate) keeps the UX correct.
- Page items are ALWAYS re-hydrated and re-gated at serve time: a just-hidden,
  just-deleted or just-sold-out item is dropped even when the ranked list came
  from cache. `has_more`/`next_cursor` advance by `limit` over the ranked list.

## Error envelope
Standard project envelope: `{ "code": "SNAKE_UPPER", "message": "<ar>", "detail": "<ar>", "errors": {} }`.
Account-context failures use the resolver's codes (`ACCOUNT_ACCESS_DENIED`, …).

## POST /api/v1/events
See EVENT_TAXONOMY_V1.md. Response: `{ "accepted": n, "duplicates": n, "rejected": n }`.
