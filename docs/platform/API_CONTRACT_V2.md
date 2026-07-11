# API Contract v2 (multi-account + capability commerce)

Base `/api/v1`. snake_case both ways. JWT authenticates the User. Account-scoped routes
require a valid `X-Shoofha-Account-Id` header (validated against membership; 403 otherwise).
Error envelope + pagination per CLAUDE.md. All responses are typed DTOs — no EF entities.

## Accounts (identity-scoped; header not required except where noted)

**B2A status:** `GET /accounts`, `GET /accounts/active` (`[RequireAccountContext]`),
`PUT /accounts/active` (persists LastActiveAccountId; no new tokens), `POST /accounts`
(personal/business/creator; Owner membership; no Store; `set_active` optional),
`GET /accounts/{id}` (safe DTO, no member list) are IMPLEMENTED. Member-management rows and
`PUT /accounts/{id}` profile-update are PLANNED (B2B). Active-account resolution:
header (request-only, non-persisting) → `LastActiveAccountId` → active Personal fallback; membership
validated live per request (revocation immediate). Unread counts are `null` until truthfully implemented.

| Method | Path | Auth | Notes |
|---|---|---|---|
| GET | /accounts | user | all accounts the user is an active member of (+ per-account unread) |
| GET | /accounts/active | user + header | resolves current AccountContext |
| POST | /accounts | user | create personal/business/creator account (creator becomes Owner) |
| GET | /accounts/{accountId} | member | account profile DTO |
| PUT | /accounts/{accountId} | admin+ | update profile |
| PUT | /accounts/active | user | set `User.LastActiveAccountId` (body: account_id) |
| GET | /accounts/{accountId}/members | manager+ | member list DTO (no user secrets) |
| POST | /accounts/{accountId}/members/invite | admin+ | invite by email/phone (single-use token) |
| PUT | /accounts/{accountId}/members/{memberId} | admin+ | change role (not owner) |
| DELETE | /accounts/{accountId}/members/{memberId} | admin+ | revoke (step-up re-auth) |

## Business profile & capabilities (account-scoped; owner/admin)
| GET/PUT | /stores/me/capabilities | resolved capabilities + config |
| PUT | /stores/me/archetype | change primary archetype (validated, audited) |
| POST | /stores | create business profile for the ACTIVE business account (replaces one-store-per-user) |

## Offers (account-scoped for writes; public for reads)
| Products | existing `/products*` — now filtered by active account for merchant writes |
| Listings | GET `/listings`, `/listings/{id}`; POST/PUT/DELETE (owner) ; vehicle detail embedded |
| Reservations | GET `/stores/{id}/availability`, POST `/reservations`, PUT `/reservations/{id}/status` |
| Test drives | GET `/listings/{id}/test-drive/availability`, POST `/listings/{id}/test-drive` |
| Transport | GET `/transport/{serviceId}/quote`, POST `/transport/bookings`, PUT `/transport/bookings/{id}/status` |

## Feed
| GET | /feed?cursor=&limit= | account-scoped unified feed (FeedItemDto[] + next_cursor) |

## Account-scoped versions of existing resources
Cart, orders, messages, notifications, merchant dashboard, analytics all gain the
`X-Shoofha-Account-Id` requirement and filter by the validated account. Buyer actions run
under the user's Personal account; merchant actions under the Business account.

## Conflicts with Sprint 1 to reconcile
- `POST /stores` currently keys off `Store.OwnerId` uniqueness (one per user). v2 keys off
  the active Business Account (`Store.AccountId`). Sprint-1 behavior stays working for
  single-account users during migration (their Personal→Business account is auto-created).
- `/users/me` stays (identity). New `/accounts/active` complements it (active workspace).
- `refreshFromBackend()` role sync stays but is superseded by account membership for
  authorization; `User.Role` remains for back-compat only.

## Versioning note
No `/v2` path split — same `/api/v1` base, additive. Existing shipped Flutter screens keep
working; account header is optional on legacy routes until Phase B flips them to required
per the roadmap.

## Buyer commerce & social (B2B2 — IMPLEMENTED, [RequireAccountContext])
All resolve by the ACTIVE account; public reads stay public.
- Cart: `GET /cart`, `POST /cart`, `PUT /cart/{itemId}`, `DELETE /cart/{itemId}`, `DELETE /cart` (cart.view/cart.edit).
- Orders (buyer): `GET /orders`, `GET /orders/{id}` (orders.view_own; seller also via Store.AccountId+orders.view),
  `POST /orders` (purchases.create; buyer=BuyerAccountId; snapshots buyer/store/product names). Card payment unchanged (not productionized).
- Reviews: `POST /reviews` (reviews.create; verified-purchase gate; AuthorAccountId server-set),
  `PUT /reviews/{id}` (reviews.edit_own), `DELETE /reviews/{id}` (reviews.delete_own). Public `GET /reviews` shows SAFE Account author (username/display/type/verified — no email/phone).
- Follows: `POST /stores/{id}/follow` (toggle), `DELETE /stores/{id}/follow` (social.follow); `GET /stores/me/following` account-scoped.
- Saved: `GET /saved/products`, `POST|DELETE /saved/products/{productId}` (saved.view/saved.manage);
  `GET /saved/content`, `POST|DELETE /saved/content/{type}/{id}` (typed: reel|store).
Shared-business spend policy: checkout.create/purchases.create = owner/admin only; operational buyer
actions = staff+; viewer read-only.
