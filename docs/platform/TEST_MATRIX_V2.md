# Test Matrix v2

Status: PLANNED unless noted. Sprint 1 tests (17) remain green and must stay green.

## Multi-account (Phase B)
| Test | Type |
|---|---|
| Create account (personal/business/creator) | integration |
| List accounts returns only active memberships | authz |
| Switch active account (PUT /accounts/active) persists | integration |
| Invalid/foreign `X-Shoofha-Account-Id` → 403 | security |
| Active account restored after app restart | flutter/integration |
| Owner/admin/manager/staff/viewer permission matrix | authz (per row) |
| Revoked membership → immediate 403 | security |
| Suspended/deleted account cannot be active | security |
| Cross-account data isolation: cart/orders/messages/notifications | security (per resource) |
| Header spoof does not leak another account's rows | security |
| Backfill: each existing user has a Personal Owner account | migration |
| Backfill: each existing store linked to one Business account (no dup) | migration |
| Sprint-1 flows still pass after schema change | regression |

## Capabilities (Phase C)
| Valid capability combo accepted | logic |
| Invalid combo (e.g. cart_checkout without catalog_sales) → 422 | logic |
| CTA resolved from capabilities, not category | contract |
| Capability mutation by non-owner/admin → 403 | authz |
| Draft vs approved store visibility | logic |

## Venue booking (Phase D)
| Availability query returns open slots | logic |
| Reservation creation | integration |
| Double-booking prevented under concurrency | concurrency |
| Cancellation + status transition validation | logic |

## Vehicle (Phase D)
| Listing creation; owner-only edit | authz |
| Listing feed item never emits add_to_cart | contract |
| Test-drive availability + authoritative fee | logic |
| Test-drive double-booking prevented | concurrency |

## Transport (Phase D)
| Quote request returns server-authoritative price | logic |
| Scheduled booking creation | integration |
| Client-sent price ignored | security |
| Provider ownership enforced | authz |
| Status transition validation | logic |

## Flutter (Phases B/E)
| Account switcher renders accounts + active checkmark | widget |
| Active-account state drives header/profile | widget |
| No stale cart/profile/messages after switch | widget/integration |
| CTA mapping by content_type (feed) | widget |
| RTL correctness on new screens | widget |
| Loading + failure rollback on switch | widget |

## Execution notes
- .NET logic/authz tests: xUnit + EF InMemory + fakes (as in Sprint 1) where DB-independent;
  concurrency + migration + true HTTP isolation tests need the Testcontainers/Docker Postgres
  path — run in CI and against the local compose stack, not InMemory (InMemory ignores unique
  indexes and has no row locking).
- Every security row must be an automated test, not manual.
