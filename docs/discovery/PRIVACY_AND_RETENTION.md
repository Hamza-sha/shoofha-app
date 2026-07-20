# PRIVACY_AND_RETENTION — discovery data governance (SD1)

## Data classification
| Class | Tables | Contents |
|---|---|---|
| Behavioral telemetry | `FeedInteractionEvents` | typed interaction facts (no free text, no contact data) |
| Preference signals | `AccountContentFeedbacks` | hidden / reported / not_interested per account |
| Experiment records | `ExperimentAssignments` | account ↔ variant exposure |
| Operational measurement | `FeedRequestLogs` | per-page latency/counters |

**Sensitive fields are forbidden from events by schema:** no email, phone, name,
token, password, free-text or raw payload column exists; ingest validates against
a closed event-type allowlist and typed columns only. Feed responses are typed
DTOs with a test scanning for forbidden keys (password/fcm/iban/email/phone/…).

## Ownership: Account vs User
Discovery signals belong to the **Account** (acting identity): affinity, feedback,
experiments, feed sessions. `UserId` is stored on events strictly for
security/audit joins. Accounts of the same User are fully isolated (enforced by
eligibility gate + personalization loader + cache keys + tests).

## Purpose limitation
Events exist to (1) rank/diversify the feed, (2) measure the funnel and
performance, (3) analyze experiments. They must not be repurposed (ad targeting,
credit decisions, …) without an explicit product/privacy decision recorded here.

## Retention windows (ENFORCED since SD2A — `Infrastructure/Jobs/FeedDataRetentionJob.cs`)
Hangfire recurring job `feed-data-retention` (daily 04:00). Config
`Retention:Feed:*` (EventsDays 180 / RequestLogsDays 90 / AssignmentsDays 90 /
BatchSize 500 / DryRun). Bounded batches, one short SaveChanges each (no long
transactions), idempotent, safe retry; reports COUNTS only. Deleted accounts:
feedback/assignments/request-logs purged, events tombstoned
(`AccountId`/`UserId` → "deleted", session cleared). Tests cover cutoff
boundaries, dry-run, batching, tombstoning and idempotency.

| Data | Window | Then |
|---|---|---|
| `FeedInteractionEvents` | 180 days | delete (aggregates may be kept anonymized) |
| `FeedRequestLogs` | 90 days | delete |
| `AccountContentFeedbacks` | life of the account | deleted with the account |
| `ExperimentAssignments` | life of the experiment + 90 days | delete |

## Deletion effects
- **Account deleted:** its feedback, assignments and feed sessions are purged;
  its events are anonymized (AccountId → tombstone) or deleted with the account
  per the retention job. Nothing account-scoped may survive re-attribution.
- **User deleted:** all their accounts follow the account path; `UserId` on any
  retained anonymized rows is tombstoned.
- Implementation note: the deletion/anonymization job is NOT yet implemented —
  tracked as an SD1 known gap; windows above are the contract it must meet.

## Open-source & licensing
The discovery design follows **publicly documented architecture patterns**
(multi-stage candidate/rank/rerank pipelines as described in public engineering
posts by Instagram/Meta/Reddit). **No source code was copied** from Meta, Reddit,
or any GitHub repository. Process going forward: any external code import
requires a license review (license file recorded, compatibility with the
project's proprietary license confirmed) before merge; "architecture ideas yes,
proprietary implementation no."
