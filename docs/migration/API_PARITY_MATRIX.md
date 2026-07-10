# API Parity Matrix — Flutter ↔ .NET (verified by line-level inspection)

Legend: **MATCHED** / **PARTIALLY MATCHED** / **MISSING** / **WRONG PATH** / **WRONG REQUEST** / **WRONG RESPONSE** / **SECURITY RISK** / **UNUSED** / **LEGACY PYTHON DEPENDENCY**.
All paths relative to `/api/v1`. Wire format snake_case. Auth = Bearer JWT unless noted.
Status column reflects state **at branch start (7fc4704)**; ✅S1 = fixed in Sprint 1.

## Auth (`lib/core/api/auth_api.dart` → `AuthController`)

| Feature | Method+Path (Flutter) | Request | Flutter reads | Status at start | Sprint |
|---|---|---|---|---|---|
| Signup | POST `/auth/signup` | name, password, phone?, email? | access_token, refresh_token, role, user_id, name | MATCHED | — |
| Login | POST `/auth/login` | phone (identifier), password | same as signup | MATCHED | — |
| Refresh | POST `/auth/refresh` | access_token, refresh_token | new token pair | MATCHED | — |
| Logout | *(not called by Flutter before S1)* | — | — | MISSING (no revocation) | ✅S1 |
| Send OTP | POST `/auth/send-otp` | phone? / email? | sent_via, warning? | **SECURITY RISK** — response contained `code`; no cooldown/attempt-limit; no delivery | ✅S1 |
| Verify OTP | POST `/auth/verify-otp` | phone?/email?, code | status | PARTIALLY MATCHED (no attempt limit) | ✅S1 |
| Firebase verify | POST `/auth/firebase-verify` | id_token, phone? | status | MISSING | ✅S1 |
| Google auth | POST `/auth/google` | id_token, email, name, photo_url? | token payload | MISSING | ✅S1 |
| Password reset | POST `/auth/reset-password` | phone?/email?, code, new_password | status | MISSING | ✅S1 |
| FCM token | POST `/auth/update-fcm-token` | fcm_token | status | MISSING | ✅S1 |
| Admin login | POST `/auth/admin-login` | email, password | token payload | MISSING | Sprint 4 (admin scope) |

## Users (`auth_api.dart` → new `UsersController`)

| Feature | Method+Path | Flutter reads | Status | Sprint |
|---|---|---|---|---|
| Current user | GET `/users/me` | role, name, email, phone (auth_notifier.refreshFromBackend) | MISSING — broke merchant role sync | ✅S1 |
| Interests | PUT `/users/me/interests` | (ignored) | MISSING | ✅S1 |

## Stores (`store_api.dart` → `StoresController`)

| Feature | Method+Path | Notes | Status | Sprint |
|---|---|---|---|---|
| List | GET `/stores?page&per_page&category&search&lat&lng` | .NET bound `perPage`,`userLat`,`userLng` → **WRONG REQUEST** (page size + distance silently wrong) | WRONG REQUEST | ✅S1 |
| Details | GET `/stores/{id}` | — | MATCHED | — |
| Create | POST `/stores` | returned EF entity ⇒ JSON **cycle (500)** + would expose PasswordHash | WRONG RESPONSE / SECURITY RISK | ✅S1 |
| Update | PUT `/stores/{id}` | returned EF entity | WRONG RESPONSE | ✅S1 |
| Follow | POST `/stores/{id}/follow` | toggle | MATCHED | — |
| My store | GET `/stores/me/store` | dashboard reads id, name, category, followers_count, products_count | MISSING | ✅S1 |
| Following | GET `/stores/me/following` | favorites screen; `{stores, total, page, per_page}` | MISSING | ✅S1 |
| Verification status | GET `/stores/me/verification` | verification_status, submitted_at, verified_at, rejection_reason, has_* flags | MISSING | ✅S1 |
| Verification submit | POST `/stores/me/verification/submit` | commercial_register_url, national_id_url, iban, iban_holder_name; JO IBAN check | MISSING (server had different `POST /stores/{id}/verify`) | ✅S1 |
| Analytics | GET `/stores/me/analytics` | store_id, store_name, rating, rating_count, products_count, followers_count, reels_count, total_orders, total_revenue, pending_orders, delivered_orders, reviews_count, total_views, reels_details[] | MISSING (server had `/merchant/analytics/stats`) | ✅S1 |
| Store reviews | POST `/stores/{id}/reviews`, GET `/reviews/store/{id}` | — | WRONG PATH | Sprint 4 |

## Products (`product_api.dart` → `ProductsController`)

| Feature | Path | Status | Sprint |
|---|---|---|---|
| List/details/create/update/delete | `/products…` | MATCHED (ownership enforced); verify query param casing in S2 | Sprint 2 audit |

## Uploads (`upload_api.dart`)

| POST `/upload/image`, `/upload/video` | multipart | **MISSING** — no controller; R2 service unused | Sprint 2 |

## Reels (`reel_api.dart`) — powers the home feed

| GET `/reels`, `/reels/for-you`, `/reels/trending`; POST `/reels`, `/{id}/like`, `/{id}/save`, `/{id}/click` | **MISSING — entire home feed 404s** | Sprint 2 |

## Cart (`cart_api.dart` → `CartController`)

| Feature | Status | Sprint |
|---|---|---|
| GET/POST/PUT/DELETE `/cart…` | PARTIALLY MATCHED — response `product_name/product_price` vs Flutter `name/price`; delete keyed by cart-item id vs Flutter sends product id; quantity updates never synced | Sprint 3 |

## Orders & payments (`order_api.dart` → `OrdersController`)

| Feature | Status | Sprint |
|---|---|---|
| POST `/orders` | PARTIALLY MATCHED — Flutter reads `order_number` (absent → fake local id); delivery fee client-only; `payment_method` values `stripe/cod` vs server `card`; money `double`; stock race | Sprint 3 |
| GET `/orders`, `/orders/{id}` | MATCHED | — |
| GET `/orders/merchant` | MISSING (collides with `/orders/{id}`) | Sprint 3 |
| PUT `/orders/{id}/status?new_status=` | MISSING | Sprint 3 |
| POST `/orders/create-payment-intent` | MISSING | Sprint 3 |
| Stripe webhook `/payments/webhook` | present; signature verification to be re-audited | Sprint 3 |

## Messages / chat (`message_api.dart` → `MessagesController` + Firestore + SignalR)

| GET `/messages/conversations`, GET `/messages/{id}` | MATCHED (shape audit pending) | Sprint 4 |
| POST `/messages/{storeId}/send` | MISSING (server has POST `/messages/conversations`) | Sprint 4 |
| PUT `/messages/{id}/read` | MISSING | Sprint 4 |
| Firestore chat | SECURITY RISK (open rules) | Sprint 4 decision |
| SignalR hubs | UNUSED by client; no WS auth; no membership checks | Sprint 4 decision |

## Marketing (`coupon_api.dart`)

| POST `/coupons/validate`, POST `/coupons/use` | WRONG PATH (server: GET `/marketing/coupons/validate`) | Sprint 4 |

## Live (`live_api.dart`)

| GET `/live/active`, GET `/live/{id}`, POST `/live/start`, POST `/live/end/{id}` | WRONG PATH (server: `/livestreams…`) | Sprint 4 |

## AI (`ai_api.dart` → `AIController` → Python)

| POST `/ai/sizing`, `/ai/fashion-dna`, GET `/ai/products/{id}/dna-match` | MATCHED (payload shape audit in Sprint 2/4) | — |

## Admin (`admin_api.dart`) — 8 endpoints under `/admin/*`

| All | MISSING (LEGACY PYTHON DEPENDENCY) | Sprint 4 / separate admin scope |

## Complaints (`complaint_api.dart`)

| GET/POST `/complaints` | MISSING (LEGACY PYTHON DEPENDENCY) | Sprint 4 |

## Notifications

| Client FCM registration via `/auth/update-fcm-token` | ✅S1 | server-side send on order/message events → Sprint 3/4 |
