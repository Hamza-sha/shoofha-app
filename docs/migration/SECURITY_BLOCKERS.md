# Security Blockers (verified findings — no secret values reproduced here)

## CRITICAL

### 1. OTP code returned in API response — FIXED IN SPRINT 1
`AuthController.SendOtp` returned `code` in the JSON body and had no cooldown, no attempt limit, and no real delivery channel. Anyone could verify any phone/email.
**Fix (S1):** code removed from response in all environments; `[DEV OTP] identifier=<id> otp=<code>` written to server logs **only** in Development; 5-minute expiry (existing); 60s resend cooldown per identifier; max 5 verification attempts then invalidation; per-identifier+IP rate limiting; OTP deleted after successful verification; `/auth/*` endpoints get a stricter rate-limit policy.
**Remaining:** production SMS/email provider integration (an `IOtpSender` abstraction exists; only a Development log sender is implemented — production deployment is blocked until a real sender is configured).

### 2. Firebase Admin private keys on disk — ROTATION REQUIRED (manual)
`backend/firebase-service-account.json` and `backend/shoofha-d4705-firebase-adminsdk-fbsvc-92bd74c02c.json` hold a live service-account private key.
Verified: both files are **git-ignored and have never been committed to git history** (`git log --all -- <paths>` is empty). They have, however, existed in the shared project folder, so treat them as compromised.
**Action required by owner (cannot be automated here):**
1. Google Cloud Console → IAM & Admin → Service Accounts → `firebase-adminsdk-fbsvc@shoofha-d4705…` → Keys → delete key id `92bd74c0…`.
2. Generate a new key; store it OUTSIDE the repo; provide via `GOOGLE_APPLICATION_CREDENTIALS` env var / mounted secret.
3. Note: removing a file from a future commit does **not** remove it from history — in this repo the keys were never in history, so no history rewrite is needed; rotation is still mandatory.

### 3. Firestore rules give every signed-in user access to all chats/notifications
`firestore.rules` allows read/write on `chats/**`, `conversations/**`, `notifications/**` for any authenticated user, and `main.dart` performs **anonymous sign-in at boot**, so "authenticated" ≈ anyone with the app installed.
**Decision needed in Sprint 4:** single chat owner (.NET REST/SignalR vs Firestore). Until then this is an open data-exposure risk in any deployed Firebase project. Interim mitigation options: disable anonymous sign-in provider in Firebase console, or deploy participant-scoped rules.

### 4. Hardcoded secrets in `docker-compose.yml` and source fallbacks — FIXED IN SPRINT 1 (values externalized), ROTATION REQUIRED
Was hardcoded: Postgres password, JWT signing key, Python admin password, Grafana admin password; plus fallback JWT secret + DB password literals in `Program.cs` and `JwtTokenGenerator.cs`.
**Fix (S1):** compose now reads `${…}` from a git-ignored `.env`; `.env.example` added with placeholders; .NET now **fails fast at startup in Production** when `JWT__SecretKey` or the connection string is missing, and only auto-generates an ephemeral dev key in Development.
**Action required by owner:** rotate the Postgres password and JWT key (all previously issued tokens become invalid — expected), change Grafana/admin passwords.

## HIGH

5. **CORS `AllowAnyOrigin`** — S1: restricted to configured origins outside Development.
6. **Hangfire dashboard auth trusts `Host == localhost`** (spoofable header) — S1: dashboard now requires the admin role in non-Development environments.
7. **No refresh-token revocation on logout** — S1: `POST /auth/logout` revokes the Redis entry; Flutter calls it during `logOut()`.
8. **Store entity serialization leak** — `POST/PUT /stores` returned EF entities (JSON cycle → 500; would expose `PasswordHash`, `FcmToken`, IBAN). S1: DTO-only responses.
9. **`OrdersController` returns `ex.Message` to clients** — Sprint 3 (orders scope) will standardize error responses.
10. **ChatHub: no participant authorization; JWT unusable over WebSocket** — Sprint 4 (chat decision).
11. **24h access tokens** — S1: default lowered to 60 min (config `JWT:AccessExpiryMinutes`); refresh flow already client-implemented.

## MEDIUM

12. Plaintext password included in Flutter debug prints (`auth_api.dart` signup payload log) — S1: removed.
13. Password mirrored into Firebase Auth (`mirrorEmailSignup/Login`) — duplicate identity store; goes stale on reset. Documented; removal deferred (touches login UX) — recommend removal in Sprint 4 alongside chat/identity decision.
14. `ASPNETCORE_ENVIRONMENT=Development` and `DEBUG=True` in compose — parameterized in S1 via `.env` (`ASPNETCORE_ENVIRONMENT` defaults to Development for local work; production compose must override).
15. SQLite DBs/backups tracked in repo (`backend/shoofha.db*`) — contain seeded/dev data; recommend removal from tracking (kept for now to avoid destroying user data without confirmation).
16. Upload validation — no server-side MIME/size enforcement yet (upload controller lands Sprint 2 with validation).

## LOW

17. Verbose `print`/`debugPrint` across Flutter (55 call sites) — sensitive ones removed in S1; sweep in Sprint 6 (Flutter contract repair).
18. Stripe webhook signature handling — re-audit in Sprint 3.
