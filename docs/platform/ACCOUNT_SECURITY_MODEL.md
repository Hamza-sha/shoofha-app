# Account Security Model

## Threats addressed
Multi-account introduces horizontal-privilege and data-isolation risks. Every one below
must have an automated test (see TEST_MATRIX_V2).

| # | Threat | Control |
|---|---|---|
| 1 | User accesses an account they don't belong to | `IAccountContext` validates active `AccountMember(status=active)`; else 403 |
| 2 | Header spoofing (`X-Shoofha-Account-Id` of someone else's account) | Header is never trusted; membership re-checked against JWT user each request |
| 3 | Staff performs owner-only action | Per-action `MembershipRole` gate (permission matrix below) |
| 4 | Viewer edits business content | Viewer = read-only; write endpoints require ≥ manager |
| 5 | Cross-account message/order/cart read | Every query filters by validated `AccountId`; resource re-checked to belong to it |
| 6 | Merchant edits another merchant's listing/product | Ownership check: resource.Store.AccountId == context.AccountId |
| 7 | Stale cached data after switch | Client account-scoped providers invalidated on switch; server never returns cross-account rows |
| 8 | Revoked membership still works | Membership checked live per request (no long-lived account claim in JWT) |
| 9 | Suspended/deleted account stays active | Context resolver rejects `Account.Status != active` |
| 10 | Sensitive action without recent auth | Step-up: owner transfer / member removal / account deletion require re-auth token issued < N min ago |
| 11 | Invitation replay | Invite tokens single-use, expiring, bound to invited email/phone + account |
| 12 | Client enables capability without authority | Capability mutations require owner/admin + server validation (see BUSINESS_CAPABILITIES) |

## Permission matrix (MembershipRole → action)
| Action | Owner | Admin | Manager | Staff | Viewer |
|---|---|---|---|---|---|
| View account content | ✓ | ✓ | ✓ | ✓ | ✓ |
| Edit products/listings, media | ✓ | ✓ | ✓ | ✓ | — |
| Manage orders / bookings (status) | ✓ | ✓ | ✓ | ✓ | — |
| Edit business profile / capabilities | ✓ | ✓ | ✓ | — | — |
| Invite / remove members | ✓ | ✓ | — | — | — |
| Change member roles | ✓ | ✓ (not to owner) | — | — | — |
| Transfer ownership | ✓ | — | — | — | — |
| Delete / suspend account | ✓ | — | — | — | — |

Owner is unique per account (the `AccountMember` with role `owner`). Admin cannot modify the
owner. Enforced server-side; the client UI mirrors it for UX only.

## Token & session rules (unchanged from Sprint 1, extended)
- JWT authenticates the User; 60-min access, rotating refresh, revoke-on-logout.
- The active account is **not** in the JWT — switching never needs a new token.
- `X-Shoofha-Account-Id` is validated per request; no account claim is cached in the token.
- Step-up re-auth uses a short-lived `auth_time` check (or a fresh password/OTP challenge)
  for the "sensitive actions" row above.

## Data-isolation contract for every account-scoped endpoint
1. Resolve `AccountContext` (403 if invalid).
2. Filter the root query by `AccountId` (never trust an id from the body/route alone).
3. Re-verify any child resource chains back to that `AccountId`.
4. Never serialize cross-account fields or another account's membership list.

## Firestore / SignalR / notifications / uploads
All real-time and side-channel surfaces must respect the same validated account context:
- SignalR hubs: authorize by JWT user AND validate conversation/account membership per hub
  action (fixes the existing ChatHub gap).
- FCM: notifications are addressed to (User, Account) so a device shows the right unread
  counts per account and never another account's content.
- Uploads: bound to the active account; stored keys namespaced by accountId.
- Firestore chat (if retained): rules must key on account membership, not `isSignedIn()`.

## B2A implementation status
- **Permission model IMPLEMENTED**: `IAccountPermissionResolver` (owner ⊃ admin ⊃ manager ⊃ staff ⊃ viewer).
  Admin lacks `account.delete` + `account.transfer_ownership`; Manager lacks member administration;
  Staff lacks `products.delete`; Viewer is read-only. Responses echo effective permissions; backend authoritative.
- **Account-context validation IMPLEMENTED** via `AccountContextResolver` + `[RequireAccountContext]`:
  membership loaded live every request (no cache) → revoked/suspended/deleted fail on the next request.
- **Standard error codes** (all return the `{code,message,detail,errors}` envelope):
  `ACCOUNT_HEADER_INVALID` (400), `ACCOUNT_NOT_FOUND` (404), `ACCOUNT_ACCESS_DENIED` (403),
  `ACCOUNT_MEMBERSHIP_INACTIVE` (403), `ACCOUNT_SUSPENDED` (403), `ACCOUNT_DELETED` (410),
  `ACCOUNT_SWITCH_FAILED`, `ACCOUNT_USERNAME_TAKEN` (409), `ACCOUNT_USERNAME_INVALID` (400),
  `ACCOUNT_TYPE_INVALID` (400), `ACCOUNT_PERMISSION_DENIED`.
- **Deferred to B2B**: applying `[RequireAccountContext]` + permission gates to merchant resources
  (still on Store.OwnerId), member-management endpoints, step-up re-auth, short-TTL membership cache.

## B2B2 buyer-scope status
- Buyer state (cart, orders, reviews, follows, saved) is Account-scoped and isolated across a single
  user's multiple accounts (verified). Author/buyer identity is server-set from IAccountContext — a
  client cannot supply AuthorAccountId/BuyerAccountId.
- Public review/order DTOs expose only safe Account identity (username, display_name, avatar_url,
  account_type, verification) — never User email/phone.
- Spend permissions (checkout.create, purchases.create) restricted to owner/admin on shared business
  accounts. Order history is immutable via snapshots; account deletion never cascades orders.
- New buyer error codes: BUSINESS_ACCOUNT_REQUIRED (reused), INSUFFICIENT_STOCK, REVIEW_* , ORDER_*,
  CART_ITEM_NOT_FOUND, CONTENT_TYPE_INVALID.

## B2B2 hardening (Part A, before B2B3)
- A1 Order snapshots: BuyerPhone, Currency, Subtotal/Discount/Tax/DeliveryFee, OrderItem.ProductImageUrl/LineTotal
  snapshotted at purchase; never recomputed. Separate buyer DTO (full breakdown) vs merchant DTO
  (fulfilment fields only — no buyer account linkage).
- A2 CheckoutSession: server-authoritative totals + cart fingerprint; completion re-validates account
  ownership, fingerprint, stock, prices, store; idempotency key → one order set; expired/completed cannot re-complete.
- A3 AccountSavedContent.ContentType guarded by DB CHECK ('reel','store') — new types via a new migration editing the constraint.
- A4 Follow: idempotent PUT (followed) / DELETE (unfollowed); POST toggle DEPRECATED (Flutter-compat, removal planned).
- A5 Account error semantics: nonexistent account 404 ACCOUNT_NOT_FOUND; member-less 403 ACCOUNT_ACCESS_DENIED;
  inactive 403 ACCOUNT_MEMBERSHIP_INACTIVE — consistent, verified.
- A6 Review eligibility: order must belong to AuthorAccountId + be delivered + settle window
  `Reviews:MinHoursAfterDelivery` (default 1h, configurable, 0 disables) + one review per account per product.
