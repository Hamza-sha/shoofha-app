# NOTIFICATION_GOVERNANCE — central policy foundation (SD1, policy-only)

SD1 does NOT redesign notifications. This document is the central policy every
future sender must go through; enforcement lands with the notification checkpoint.

## Principle
No feature may push notifications independently. All pushes route through the
central `INotificationService` pipeline, which will enforce this policy. Adding a
new notification type requires registering it here first.

## Policy (initial values — configuration section `Notifications:*` when implemented)
| Rule | Value |
|---|---|
| Daily budget | ≤ 5 pushes / account / 24 h (transactional order/security messages exempt) |
| Quiet hours | 22:00–09:00 account-local time; non-transactional pushes queue until morning |
| Type diversity | ≤ 2 pushes of the same type per day |
| Same-store repetition cap | ≤ 1 marketing push per store per account per 48 h |
| Fatigue window | 3 consecutive ignored pushes of a type ⇒ that type pauses 7 days |
| Priority classes | `transactional` > `social` > `commerce` > `discovery`; budget pressure drops lowest first |
| Expiry | every push carries `expires_at`; expired pushes are dropped, never delivered late |
| Account-level preferences | per-type opt-out per ACCOUNT (a user may want business pings but quiet personal life) |
| User-level delivery | global device/channel opt-outs and OS permission state live at the User level |

## Event linkage
`notification_received` / `notification_opened` (EVENT_TAXONOMY_V1) provide the
measurement needed for the fatigue rule and budget tuning — ingest is live as of
SD1, so data accumulates before enforcement ships.

## Explicitly out of SD1 scope
Notification ranking, send-time optimization, and any ML-based targeting.
