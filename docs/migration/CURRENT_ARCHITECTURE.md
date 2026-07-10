# Shoofha — Current Architecture (verified 2026-07-10)

Base master commit: `4f475b7` · Migration branch: `claude/dotnet-production-migration` (snapshot `7fc4704`).

## Services (from docker-compose.yml)

| Service | Tech | Port | Role today |
|---|---|---|---|
| `commerce-api` | .NET 8 (`shoofha-dotnet/`) | **8080** | Target of ALL Flutter API calls (`ApiClient.baseUrl`) |
| `ai-service` | Python FastAPI (`backend/`) | 8001 | Legacy full backend, demoted; still contains the complete legacy route set Flutter was built against |
| `db` | PostgreSQL 16 | 5432 | Shared by both services |
| `redis` | Redis 7 | 6379 | Refresh tokens, OTP, list caches |
| `prometheus`/`grafana` | — | 9090/3000 | Metrics |

**Official decision (this migration): .NET owns ALL commerce/social functionality. Python remains ONLY as an isolated AI service behind the .NET API (`AIService__Url=http://ai-service:8000`, already consumed by `Infrastructure/Services/AIService.cs`).**

## Flutter app (`lib/`, 133 files ≈ 50.9k lines)

- Entry: `lib/main.dart` → Firebase init (Crashlytics, AppCheck, RemoteConfig, Messaging, anonymous FirebaseAuth sign-in), Stripe init (placeholder key), `authNotifier.restore()`, go_router.
- Routing: `lib/app/router/app_router.dart` (go_router, redirect guards for guest/merchant/admin).
- State: Riverpod (cart, feed, settings, messages) + global `AuthNotifier` ChangeNotifier singleton + static `MainShellTabs`.
- API layer: `lib/core/api/*.dart` — static classes over a shared `ApiClient` (http package, secure-storage tokens, single-flight refresh, global 401 → logout).
- Base URL: `--dart-define=API_BASE`, else `10.0.2.2:8080` (Android emu) / `localhost:8080`. Physical device: `http://192.168.1.137:8080/api/v1`.
- Wire format: **snake_case** JSON both directions (matches .NET `JsonNamingPolicy.SnakeCaseLower` in `Program.cs`).

## .NET backend (`shoofha-dotnet/`, net8.0)

- `Program.cs`: EF Core (Npgsql), Redis, JWT bearer, global fixed-window rate limiter (100/min/IP), Serilog, Swagger, Hangfire, Prometheus, health checks, SignalR hubs (`/hubs/chat`, `/hubs/liveshopping` — **no client connects to them**), `EnsureCreated()` (no migrations yet).
- Controllers (before this migration): Auth (signup/login/refresh/send-otp/verify-otp), Cart, Categories, LiveStreams, Marketing, MerchantAnalytics, Messages (partial), Orders (list/get/create), Products (CRUD), Recommendations, Reviews (partial), Stores (partial), StripeWebhook, AI.
- Services: JwtTokenGenerator, RedisCacheService, CloudflareR2StorageService (registered, previously unused), FirebaseNotificationService, PresenceService, AnalyticsService, RecommendationService, AIService (HTTP → Python), FashionDnaService.

## Python legacy (`backend/`)

FastAPI with the complete legacy route set: auth (incl. google, firebase-verify, reset-password, admin-login, fcm token), users, stores (incl. `/me/*`), products, reels, cart, orders, reviews, messages, complaints, coupons, live_stream, upload, admin. **This is the contract reference** — Flutter field names were built against it. It must shrink to AI-only.

## Firebase

- Client: Auth (anonymous at boot + phone OTP + Google + email mirror), Firestore (chat via `firebase_chat_service.dart`), Storage, FCM, Crashlytics, Analytics, Remote Config, App Check.
- Admin key files exist on disk at `backend/firebase-service-account.json` (+duplicate) — **git-ignored, never committed to history (verified via `git log --all`), but must be rotated because they were distributed with the project folder.**
- `firestore.rules`: chat/notification collections readable+writable by ANY signed-in user (anonymous included) — open access, flagged in SECURITY_BLOCKERS.md.

## Payments

Stripe: client placeholder pk in `main.dart`; server placeholder sk fallback; client posts `/orders/create-payment-intent` (route absent); server only creates intents for `payment_method == "card"` while client sends `"stripe"/"cod"`; currency hardcoded `usd`. Full repair scheduled Sprint 3.

## Chat (three competing systems — decision pending Sprint 4)

1. REST `/messages/*` (partially implemented in .NET), 2. Firestore (`firebase_chat_service.dart`), 3. SignalR hubs (server-only, unauthenticatable over WebSocket, no participant checks). Sprint 4 must pick ONE owner.
