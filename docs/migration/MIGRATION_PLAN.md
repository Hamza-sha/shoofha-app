# .NET Production Migration Plan

**Decision:** .NET (`shoofha-dotnet`, port 8080) is the single official commerce/social backend. Python (`backend/`) becomes an AI-only service behind .NET. Existing Flutter UI is preserved; Flutter changes only where the official contract requires them.

## Official contract (Phase 2)
- Base path `/api/v1`; physical device `http://192.168.1.137:8080/api/v1`; Swagger `http://localhost:8080/swagger`; AI `http://localhost:8001`.
- Identical paths + snake_case request/response field names Flutter↔.NET.
- Typed DTOs only; never serialize EF entities or navigation properties.
- Standard error envelope: `{ "code": "SNAKE_UPPER", "message": "<arabic-friendly>", "errors": {} }` (also keeps top-level `detail` for backward-compat with existing Flutter `_handleResponse`, which reads `detail || message || errors`).
- Standard pagination: `{ "items": [], "page": 1, "page_size": 20, "total": 0, "has_more": false }`. **Exception:** existing list endpoints already consumed by Flutter keep their current keys (`stores`, `reels`, `orders`, `total`, `page`, `per_page`) to avoid breaking shipped screens; new list endpoints use the standard shape. Documented per-endpoint.

## Sprints
- **Sprint 1 (this delivery):** critical security + Auth + Users + Stores foundation (create/update/me/following/verification/analytics), role sync, safe DTOs.
- **Sprint 2:** Uploads (R2 + dev-safe), Products audit, Reels (home feed).
- **Sprint 3:** Cart contract, server-authoritative checkout, orders + real order numbers + status pipeline, stock concurrency, decimal money, Stripe flow.
- **Sprint 4:** Reviews, single chat architecture, notifications send, live shopping path alignment, marketing, admin/complaints decision.
- **Phase 5 (parallel, starts Sprint 3):** EF migrations baseline, decimal columns, concurrency token, indexes.
- **Phase 6:** Flutter contract repair per sprint.

## Definition of done (per endpoint)
Route exists · authorized · request matches Flutter · response matches Flutter · no sensitive fields · DB valid · build passes · tests pass · Docker starts · flow verified · docs updated · focused commit.

## Verification commands
- .NET: `dotnet restore && dotnet build && dotnet test`
- Flutter: `flutter pub get && flutter analyze && flutter test`
- Docker: `docker compose config && docker compose build commerce-api && docker compose up -d && docker compose ps`
- Device: `flutter run -d V2058 --dart-define=API_BASE=http://192.168.1.137:8080/api/v1`

## Environment note
This audit/dev workstation has the .NET 10 preview SDK installed and **no local Docker/Postgres/Redis running**. The .csproj targets net8.0. Where full `dotnet build`/`dotnet test`/`docker` execution is not possible in this environment, it is stated explicitly in each sprint report rather than claimed as passing.
