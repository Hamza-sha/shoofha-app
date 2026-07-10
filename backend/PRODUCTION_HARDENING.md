# Shoofha — Production Hardening Checklist

This file tracks the gap between "works on my machine" and "safe to expose to the
internet". Items are ordered by **risk × ease**; do them top-down.

---

## ✅ Already done (Sprint 4 so far)

- [x] Backend verifies Firebase Phone Auth ID tokens server-side
      (`/auth/firebase-verify`) — phone claim is now untamperable.
- [x] OTP codes have a 5-minute TTL + 5-attempt cap (no more
      forever-valid / brute-forceable codes).
- [x] `/auth/send-otp` rate-limited:
      5 sends/hour per email-or-phone, 20 sends/hour per source IP.
- [x] `debug_code` removed from the HTTP response (was leaking the live
      OTP to anyone who could call `/auth/send-otp`). It now only goes
      to the server log when `DEBUG=true`.
- [x] `.env.example` rewritten with safe defaults + setup notes.
- [x] `.env` flipped to `DEBUG=false`.

---

## 🚧 Before first public deploy

### 1. Rotate every secret currently in `.env`

The development `.env` has been seen by anyone who cloned the repo. Treat
all of these as **burned** and reissue:

- `SMTP_PASSWORD` — revoke the Gmail App Password, generate a new one.
- `ADMIN_PASSWORD` — change after first admin login.
- `SECRET_KEY` — regenerate (`python -c "import secrets; print(secrets.token_urlsafe(64))"`)
  and set in production `.env`. Note: rotating this invalidates every
  existing access/refresh token, so all users get logged out — schedule it.
- `STRIPE_SECRET_KEY` (if you ever pasted a live key locally).

Move secrets out of `.env` once you have a host:
- **Render / Fly / Railway:** use the dashboard's "Environment" tab.
- **AWS:** use Secrets Manager + IAM role (no key on disk).
- **Self-hosted:** systemd `EnvironmentFile=` with `chmod 600`.

### 2. Migrate from SQLite → PostgreSQL

SQLite locks the whole DB on every write — fine for dev, breaks at
~50 concurrent writers. Switch before launch.

```bash
# 1. Provision Postgres (managed: Neon / Supabase / RDS / Render Postgres).
# 2. Update .env:
DATABASE_URL=postgresql+asyncpg://user:pass@host:5432/shoofha_db

# 3. Run Alembic migrations against the new DB:
cd backend
alembic upgrade head

# 4. (Optional) one-time data migration from SQLite:
#    Use pgloader: https://pgloader.io/
pgloader sqlite:///shoofha.db postgresql://user:pass@host:5432/shoofha_db
```

Verify: `psql $DATABASE_URL -c "\dt"` should list every model.

### 3. Move the OTP store + rate limiter to Redis

Current code uses in-process dicts (`_otp_store`, `_otp_send_log`). That's
fine for **one** uvicorn worker but breaks the moment you scale to 2+ workers
or behind a load balancer — each worker has its own dict, so an OTP issued
by worker A can't be verified by worker B.

The schema in `auth.py` was chosen so the swap is mechanical:

```python
# Replace this:
_otp_store[identifier] = (code, expires_at, attempts)

# With this (Redis with TTL):
redis.setex(f"otp:{identifier}", _OTP_TTL_SECONDS, json.dumps([code, attempts]))
```

`redis==5.1.0` is already in `requirements.txt`. Use `redis.asyncio` for
the async client.

### 4. Enable Firebase App Check

Stops attackers from calling your backend with stolen API keys from a
non-Shoofha app. Setup:

1. Firebase Console → App Check → register the Android app with
   **Play Integrity** (not the deprecated SafetyNet).
2. iOS uses **DeviceCheck** or **App Attest** (defer until iOS sprint).
3. Enable enforcement on Authentication, Firestore, Storage.
4. Add the App Check token to backend requests and verify with
   `firebase_admin.app_check.verify_token(...)`.

### 5. Generate a release keystore + register its SHA fingerprints

The current `google-services.json` only has the **debug** SHA-1
(`1aa9e1bbd05889746064aae4562300e7ab482add`). Phone Auth will fail in
release builds until you:

```bash
# Generate the release keystore (do this ONCE, then back it up like gold):
keytool -genkey -v -keystore shoofha-release.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias shoofha

# Get the release SHA-1 + SHA-256:
keytool -list -v -keystore shoofha-release.jks -alias shoofha
```

Then in Firebase Console → Project Settings → Your Android App →
"Add fingerprint" — add **both** SHA-1 and SHA-256. Re-download
`google-services.json` and overwrite `android/app/google-services.json`.

Configure `android/key.properties` (gitignored) and reference it from
`android/app/build.gradle.kts` for `signingConfigs.release`.

**Lose this keystore = you can never update the app on Play Store.**
Back it up to a password manager + a second offline location.

### 6. Set up budget alerts in Google Cloud Console

Firebase Phone Auth is free up to 10K verifications/month, but a bot
attack can blow through that in an hour. Cloud Console → Billing →
Budgets & Alerts → set a daily cap (e.g. $5/day) with email + SMS alert.

### 7. HTTPS + a real domain

- Backend behind a reverse proxy (Caddy / Nginx) with auto-TLS.
- Update `ALLOWED_ORIGINS` in `.env` to your production domain.
- Remove `localhost` entries from CORS in production.
- Update `lib/core/api/api_client.dart` to point at the production URL
  via `--dart-define=API_BASE_URL=https://api.shoofha.com`.

---

## 📋 Nice-to-have (post-launch)

- [ ] Sentry / error reporting on backend + Flutter.
- [ ] Structured JSON logging (loguru / structlog).
- [ ] Backups on Postgres (daily snapshot + point-in-time recovery).
- [ ] Health check endpoint + uptime monitoring (UptimeRobot / Better Stack).
- [ ] Audit log table for admin actions.
- [ ] CSP + `helmet`-equivalent headers on the Flutter web build.

---

## 🍎 Deferred (iOS sprint, intentionally skipped for now)

- iOS Firebase configuration (`GoogleService-Info.plist`)
- APNs key upload to Firebase
- iOS App Check via DeviceCheck/App Attest
- Apple Sign-In (required by App Store if Google Sign-In is offered)
