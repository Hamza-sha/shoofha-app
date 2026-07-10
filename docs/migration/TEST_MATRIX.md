# Test Matrix

Status keys: PLANNED / IMPLEMENTED / PASSED / FAILED / BLOCKED(env).

## Sprint 1 — Auth / Users / Stores

| # | Test | Type | Status |
|---|---|---|---|
| A1 | Signup returns token pair + role, no password_hash in body | contract | IMPLEMENTED (unit, `AuthDtoTests`) |
| A2 | send-otp response never contains `code` | security | IMPLEMENTED |
| A3 | verify-otp fails after 5 wrong attempts | security | IMPLEMENTED |
| A4 | verify-otp invalidates OTP after success | security | IMPLEMENTED |
| A5 | resend cooldown enforced (60s) | security | IMPLEMENTED |
| U1 | GET /users/me requires auth (401 anon) | authz | IMPLEMENTED |
| U2 | GET /users/me returns role/verification/store-setup flags, no password_hash | contract | IMPLEMENTED |
| S1 | POST /stores returns StoreResponseDto (no cycle, no password_hash) | contract | IMPLEMENTED |
| S2 | second POST /stores by same owner → 400 STORE_ALREADY_EXISTS | logic | IMPLEMENTED |
| S3 | create store promotes user role → merchant | logic | IMPLEMENTED |
| S4 | GET /stores/me/store not captured by /stores/{id} | routing | IMPLEMENTED |
| S5 | PUT /stores/{id} by non-owner → 403 | authz | IMPLEMENTED |
| S6 | Arabic-only store name yields a valid non-empty unique slug | logic | IMPLEMENTED |
| S7 | list stores honors `per_page` + `lat`/`lng` query names | contract | IMPLEMENTED |

**Execution note:** unit tests target pure logic (slug generation, OTP attempt/cooldown state machine, DTO mapping) so they run without Postgres/Redis. Full HTTP integration tests (WebApplicationFactory + Testcontainers) are PLANNED for Sprint 3 when a DB is available in CI. On this workstation `dotnet test` execution against net8.0 is BLOCKED(env) — only the net8 SDK for running is absent (SDK 10 preview present); results will be re-run in CI/Docker.

## Later sprints — placeholders
- S2: upload MIME/size rejection, reel feed pagination, product ownership.
- S3: order-total server calc, stock concurrency (parallel orders), order authorization, webhook signature.
- S4: chat participant authorization, review duplicate prevention.
