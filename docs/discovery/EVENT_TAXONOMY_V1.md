# EVENT_TAXONOMY_V1 — Shoofha interaction & telemetry events

Version: **1** (each event carries `event_version`; breaking field changes bump the
version and get a new doc revision — old versions keep ingesting).

Ingest: `POST /api/v1/events` (batch ≤ 100, `[Authorize]` + `[RequireAccountContext]`).
Storage: `FeedInteractionEvents` table — **typed columns only, no raw payload blob**.
Implementation: `Application/Interfaces/FeedEventTypes.cs`, `WebApi/Controllers/EventsController.cs`.

## Identity model
- `account_id` (server-stamped) — the **active acting identity** (personalization key).
- `user_id` (server-stamped) — the **security/audit identity** (JWT subject).
- The client can NOT send either: the DTO has no such fields; the server stamps both
  from the validated `IAccountContext`. A payload containing them is ignored by binding.

## Event types (closed allowlist — anything else is rejected, never stored)
| Event | Fired when |
|---|---|
| `feed_requested` | client starts a feed page request |
| `feed_page_loaded` | feed page response parsed successfully |
| `item_impression` | item became the active card (see impression semantics) |
| `item_visible_2s` | same item still active 2000 ms after impression |
| `item_opened` | user tapped into the item's detail |
| `video_started` | first frame of playback rendered |
| `video_progress` | playback crossed a quartile (25/50/75%) — `watch_time_ms` set |
| `video_completed` | see video completion semantics |
| `video_replayed` | video looped/restarted after completion |
| `product_opened` / `store_opened` | product / store profile opened from the item |
| `product_saved` / `product_unsaved` | wishlist toggle |
| `add_to_cart` / `remove_from_cart` | cart mutation from a feed context |
| `checkout_started` / `order_created` | commerce funnel milestones |
| `follow_created` / `follow_removed` | store follow toggle |
| `share_clicked` / `comments_opened` | social actions |
| `content_hidden` / `content_reported` / `not_interested` | negative feedback (see below) |
| `notification_received` / `notification_opened` | push lifecycle |
| `perf_metric` | client performance sample (`metric_name` + `metric_value`) |

## Fields
`event_id` (client UUID, idempotency key) · `event_version` · `event_type` ·
`session_id` · `surface` (home/explore/reels/nearby) · `item_id` · `item_type`
(reel/product/store) · `store_id` · `creator_account_id` · `position` ·
`candidate_source` · `reason_code` · `experiment_id` · `feed_request_id` ·
`watch_time_ms` · `metric_name` · `metric_value` · `occurred_at` (client clock) —
plus server-stamped `user_id`, `account_id`, `server_received_at`.

**Forbidden content:** emails, phone numbers, names, tokens, passwords, free-text,
raw payload JSON. The schema physically has nowhere to put them; validation also
rejects unknown event types and oversized/malformed fields per event (not per batch).

## Idempotency
Unique index `(AccountId, EventId)`. Replays (client retry after a lost response)
are counted as `duplicates` and dropped. In-batch duplicates are deduped first.
The same `event_id` under a DIFFERENT account is a separate fact (accounts are
independent actors).

## Clock rules
`occurred_at` is the client clock and is stored as informational context ONLY.
All metrics windows, ordering and retention use `server_received_at` (authoritative).
Client/server skew therefore cannot corrupt metrics; `occurred_at` may be used to
order events *within* one session where skew is constant.

## Impression semantics (precise)
An `item_impression` fires when the item becomes the **active card of the pager**
(vertical reels PageView: page settled on the item). It fires **at most once per
(session_id, feed_request_id, item)** — re-scrolling back does not re-fire within
the session. `item_visible_2s` fires only if the same item is still the active card
2000 ms later (timer cancelled on page change). Owner: `FeedInteractionLogger`
(single construction point — UI never builds events).

## Session boundaries (precise)
`session_id` is a client UUID that rotates when: (a) 30 minutes pass with no
logged interaction, (b) the active account switches (queued events are flushed
under the OLD account first, the remainder is discarded — cross-account
attribution is impossible), or (c) app cold start. Impression dedup state resets
with the session.

## Video completion (precise)
`video_completed` fires when cumulative unique playback ≥ **95 % of duration** or
the player fires its natural end event, whichever first, once per (session, item)
per loop; subsequent loops emit `video_replayed`. (Wiring the player to the logger
is follow-up work — the taxonomy and ingest are live.)

## Wiring status (SD2A)
All taxonomy events are constructed EXCLUSIVELY by `FeedInteractionLogger`.
Wired: feed_requested, feed_page_loaded, item_impression, item_visible_2s,
video_started/progress(quartiles)/completed/replayed, item_opened, store_opened,
product_opened, product_saved/unsaved, add_to_cart/remove_from_cart,
checkout_started, order_created (logged only after the server returned the real
order id), follow_created/removed, share_clicked, content_hidden/not_interested
(share-sheet actions; flushed eagerly so the gate sees them next page),
notification_received (realtime tap), perf_metric. Pending real UI:
comments_opened (no reel comments UI), content_reported (report flow UI),
notification_opened (notifications list is a static placeholder screen).

## Negative feedback → eligibility
`content_hidden` / `content_reported` / `not_interested` additionally upsert an
`AccountContentFeedback` row (unique per account+item+type). `hidden`/`reported`
are **mandatory eligibility gates** (the item — and for a reported/hidden store,
all its content — never re-enters that account's feed). `not_interested` is a
strong scoring penalty, not a gate. All strictly account-scoped.
