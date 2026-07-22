# CLAUDE.md — Shoofha project guide (read before any change)

This file is the source of truth for architecture decisions. Do not contradict
it in future sessions without an explicit product decision from the owner.

## Official architecture
- **.NET 8 (`shoofha-dotnet/`, port 8080) is the single official backend** for
  ALL commerce and social-commerce functionality: auth, users, stores, products,
  reels, cart, checkout, orders, payments, reviews, messages, notifications,
  merchant management, admin, marketing, live shopping.
- **Python FastAPI (`backend/`) is an AI-only service.** It must not own any of
  the above. It is reached only behind the .NET API via `AIService__Url`
  (`Infrastructure/Services/AIService.cs`). The legacy full route set in
  `backend/app/api/routes/` is the historical contract reference and is being
  retired endpoint-by-endpoint as .NET reaches parity — do not build new
  Flutter features against it.
- **Flutter (`lib/`)** talks only to the .NET commerce API.

## API base paths
- Base path: `/api/v1`.
- Physical Android device: `http://192.168.1.137:8080/api/v1`.
- Emulator default (no dart-define): Android `10.0.2.2:8080`, iOS/desktop `localhost:8080`.
- Swagger: `http://localhost:8080/swagger`. AI service (local): `http://localhost:8001`.
- Run on device: `flutter run -d V2058 --dart-define=API_BASE=http://192.168.1.137:8080/api/v1`

## Contract rules
- Identical paths and snake_case field names Flutter ↔ .NET (enforced by
  `JsonSerializerOptions.PropertyNamingPolicy = SnakeCaseLower` in `Program.cs`).
- **Return typed DTOs only. Never return EF entities or navigation properties**
  (they cause JSON cycles and leak `PasswordHash`/`FcmToken`/IBAN).
- Query-string params that are snake_case on the wire need `[FromQuery(Name="...")]`
  (the JSON policy does NOT rename query binding). Example: `per_page`, `lat`, `lng`.
- Error envelope: `{ "code": "SNAKE_UPPER", "message": "<arabic>", "detail": "<arabic>", "errors": {} }`.
  `detail` is kept for the existing Flutter parser (`_handleResponse` reads
  `detail || message || errors`).
- Pagination: new list endpoints use `{ items, page, page_size, total, has_more }`.
  Existing list endpoints already consumed by Flutter keep their current keys
  (`stores`/`reels`/`orders`, `total`, `page`, `per_page`) — do not rename them.
- Never return frontend-generated ids as real database ids (no fake order numbers).

## Design System & Navigation Status (UX2A PASS — 2026-07-21)
- **Shoofha Design System V2**: Centralized tokens (`AppColors`, `AppTypography` with Arabic `Cairo` & zero negative tracking, `AppMotion` with reduced-motion support, `AppElevations`, `AppRadius`, `AppSpacing`).
- **Shared V2 Widgets (`lib/core/widgets/`)**: `ShoofhaButton`, `ShoofhaIconButton`, `ShoofhaTextField`, `ShoofhaCard`, `ShoofhaBottomSheet`, `ShoofhaDialog`, `ShoofhaChip`, `ShoofhaBadge`, `ShoofhaStateView` (complete states + developer diagnostics), `ShoofhaPageShell`.
- **Main Navigation Redesign (`lib/features/main_shell/`)**: Smooth sliding active tab indicator, `PositionedDirectional` RTL badge support, semantics labels, account switcher entry point discoverability, safe area handling.
- **Strict Glassmorphism Policy**: Restricted `GlassContainer` (`BackdropFilter`) to floating navigation, headers, media controls, and AI hero. Grid cards and form fields use solid non-blur surfaces (`AppColors.surfaceSecondaryDark` / `Light`).

## Security rules (see docs/migration/SECURITY_BLOCKERS.md)
- **Never** return OTP codes, passwords, tokens, Firebase keys, Stripe secrets,
  DB creds, JWT secrets, or internal exception details in responses or logs.
- OTP: code goes only to `IOtpSender`. The only implemented sender logs to the
  server console **in Development only** (`DevLogOtpSender`). Production needs a
  real email/SMS sender. Attempt limit 5, resend cooldown 60s, 5-min TTL.
- All secrets come from env / `.env` (git-ignored). `.env.example` documents them.
  In Production the API fails fast if `JWT:SecretKey` is weak/missing.
- Firebase service-account keys are git-ignored and must be rotated (they were
  distributed in the project folder). Never commit them; load via env/mounted secret.
- Enforce on every endpoint: authentication, role authorization, and resource
  ownership (store owner, order owner, conversation participant, admin).

## Testing commands
- .NET: `cd shoofha-dotnet.Tests && dotnet test`
- .NET build: `cd shoofha-dotnet && dotnet build`
- Flutter: `flutter pub get && flutter analyze && flutter test`
- Docker: `docker compose --env-file .env config && docker compose build commerce-api && docker compose up -d && docker compose ps`

## Migration & DB rules
- Schema evolution is managed exclusively via EF Core Migrations (`context.Database.Migrate()`).
- Money must be `decimal`, not `double`. Add a stock concurrency token.
- Do not run destructive migrations or delete the user's local DB without
  explicit confirmation and a prominent report.

## Definition of done (per endpoint)
Route exists · authorized · request matches Flutter · response matches Flutter ·
no sensitive fields · DB change valid · `dotnet build` + `dotnet test` pass ·
Docker service starts · the real user flow is verified · docs updated · focused commit.

## Prohibited practices
- No fake API success, fake products/orders/payments, or hidden fallback data.
- No claiming a feature works before it is built AND verified.
- No placeholder Stripe keys as a "working" payment path.
- No charging USD when the displayed price is JOD (verify Stripe currency support).
- No blind file edits — understand the existing architecture first.
