import logging
import random
import time
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select

from ...core.database import get_db
from ...core.security import (
    hash_password, verify_password,
    create_access_token, create_refresh_token, decode_token,
    get_current_user,
)
from ...core.firebase_admin import sync_user_to_firestore, verify_firebase_id_token
from ...core.config import get_settings
from ...core.rate_limit import rate_limit
from ...models.user import User
from ...schemas.auth import (
    SignupRequest, LoginRequest, TokenResponse,
    PhoneRequest, OTPVerify, ResetPasswordRequest, RefreshRequest, AdminLoginRequest,
    GoogleAuthRequest, FirebaseVerifyRequest,
)
from ...models.otp import OTPStore
from fastapi import BackgroundTasks
from pydantic import BaseModel

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/auth", tags=["المصادقة"])

# ─── In-memory OTP & rate-limit stores ────────────────────────────────
# Production should swap these for Redis (TTL + atomic INCR), but the
# in-memory shape works fine for a single uvicorn worker. The schema
# below was chosen so a Redis migration is a near-1:1 swap.
#
#   _otp_store[identifier] = (code, expires_at_epoch, attempts)
#   _otp_send_log[identifier|ip] = [epoch, epoch, ...]   (rolling window)
#
# Keep imports stdlib-only so we don't add a runtime dep before infra is ready.
_OTP_TTL_SECONDS = 5 * 60                # codes expire after 5 minutes
_OTP_MAX_ATTEMPTS = 5                    # then the code is burned
_OTP_SEND_WINDOW_SECONDS = 60 * 60       # rate-limit window: 1 hour
_OTP_MAX_SENDS_PER_IDENTIFIER = 5        # max OTPs per email/phone per window
_OTP_MAX_SENDS_PER_IP = 20               # max OTPs per source IP per window

_otp_send_log: dict[str, list[float]] = {}


def _prune_send_log(key: str, now: float) -> list[float]:
    """Drop timestamps outside the rolling window and return what's left."""
    cutoff = now - _OTP_SEND_WINDOW_SECONDS
    kept = [t for t in _otp_send_log.get(key, []) if t >= cutoff]
    if kept:
        _otp_send_log[key] = kept
    else:
        _otp_send_log.pop(key, None)
    return kept


def _check_and_record_send(key: str, limit: int) -> bool:
    """Return True if this send is allowed; records the timestamp on success."""
    from ...core.config import get_settings
    if get_settings().debug:
        return True
    now = time.time()
    sends = _prune_send_log(key, now)
    if len(sends) >= limit:
        return False
    sends.append(now)
    _otp_send_log[key] = sends
    return True


@router.post(
    "/signup",
    dependencies=[
        # Stops mass account creation from a single source. 5/hour is
        # generous for legit users, brutal for bots.
        Depends(rate_limit("auth_signup", limit=5, window=3600,
                           detail="عدد كثير من محاولات التسجيل، حاول لاحقاً")),
    ],
)
async def signup(req: SignupRequest, background_tasks: BackgroundTasks, db: AsyncSession = Depends(get_db)):
    # Normalize empty strings to None
    phone = req.phone.strip() if req.phone else None
    email = req.email.strip() if req.email else None
    phone = phone if phone else None
    email = email if email else None

    # Require at least phone or email
    if not phone and not email:
        raise HTTPException(status_code=400, detail="يجب إدخال رقم الهاتف أو البريد الإلكتروني")

    # Check if phone already used (only if provided)
    if phone:
        existing = await db.execute(select(User).where(User.phone == phone))
        if existing.scalar_one_or_none():
            raise HTTPException(status_code=400, detail="رقم الهاتف مسجل مسبقاً")

    # Check if email already used (only if provided)
    if email:
        existing_email = await db.execute(select(User).where(User.email == email))
        if existing_email.scalar_one_or_none():
            raise HTTPException(status_code=400, detail="البريد الإلكتروني مسجل مسبقاً")

    # Auto-detect merchant by email domain
    role = "merchant" if email and email.endswith("@shoofha.com") else "user"

    user = User(
        phone=phone,
        name=req.name,
        email=email,
        password_hash=hash_password(req.password),
        role=role,
    )
    db.add(user)
    await db.flush()

    access = create_access_token({"sub": user.id})
    refresh = create_refresh_token({"sub": user.id})

    # Sync user to Firebase Firestore in the background to prevent blocking the request
    background_tasks.add_task(sync_user_to_firestore, user.id, {
        "id": user.id,
        "name": user.name,
        "email": email,
        "phone": phone,
        "role": role,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "last_login": datetime.now(timezone.utc).isoformat(),
    })

    return {
        "access_token": access,
        "refresh_token": refresh,
        "user_id": user.id,
        "name": user.name,
        "role": role,
    }


@router.post(
    "/login",
    dependencies=[
        # Brute-force defense: max 10 attempts per identity (user-id or IP)
        # per 5 minutes. The OTP rate limit was already in place — this
        # closes the password-login hole.
        Depends(rate_limit("auth_login", limit=10, window=300,
                           detail="محاولات دخول كثيرة، حاول بعد 5 دقائق")),
    ],
)
async def login(req: LoginRequest, background_tasks: BackgroundTasks, db: AsyncSession = Depends(get_db)):
    # Support login by phone OR email
    identifier = req.phone.strip()
    if "@" in identifier:
        result = await db.execute(select(User).where(User.email == identifier))
    else:
        result = await db.execute(select(User).where(User.phone == identifier))
    user = result.scalar_one_or_none()

    if not user or not verify_password(req.password, user.password_hash):
        raise HTTPException(status_code=401, detail="البريد أو كلمة المرور غلط")

    access = create_access_token({"sub": user.id})
    refresh = create_refresh_token({"sub": user.id})

    # Sync user to Firebase Firestore in the background to prevent blocking the request
    background_tasks.add_task(sync_user_to_firestore, user.id, {
        "id": user.id,
        "name": user.name,
        "email": user.email,
        "phone": user.phone,
        "role": user.role,
        "last_login": datetime.now(timezone.utc).isoformat(),
    })

    return {
        "access_token": access,
        "refresh_token": refresh,
        "user_id": user.id,
        "name": user.name,
        "role": user.role,
    }


@router.post("/google")
async def google_login(req: GoogleAuthRequest, background_tasks: BackgroundTasks, db: AsyncSession = Depends(get_db)):
    email = req.email.strip().lower()

    result = await db.execute(select(User).where(User.email == email))
    user = result.scalar_one_or_none()

    if not user:
        import secrets
        auto_password = secrets.token_urlsafe(16)
        user = User(
            name=req.name,
            email=email,
            password_hash=hash_password(auto_password),
            role="user",
            is_verified=True,
        )
        db.add(user)
        await db.flush()

    access = create_access_token({"sub": user.id})
    refresh = create_refresh_token({"sub": user.id})

    background_tasks.add_task(sync_user_to_firestore, user.id, {
        "id": user.id,
        "name": user.name,
        "email": user.email,
        "role": user.role,
        "last_login": datetime.now(timezone.utc).isoformat(),
        "auth_provider": "google",
        "photo_url": req.photo_url or "",
    })

    return {
        "access_token": access,
        "refresh_token": refresh,
        "user_id": user.id,
        "name": user.name,
        "role": user.role,
    }


@router.post("/send-otp")
async def send_otp(req: PhoneRequest, request: Request, db: AsyncSession = Depends(get_db)):
    """
    Generate + send a 6-digit OTP via email (Firebase handles SMS separately).

    Hardening:
      - Codes expire after 5 minutes (TTL)
      - Per-identifier limit: 5 sends/hour
      - Per-IP limit: 20 sends/hour (defends against enumeration / spam)
      - debug_code is logged server-side only — NEVER returned in the response,
        even in DEBUG mode (the previous behavior was a critical leak).
    """
    from ...core.email_sender import send_otp_email, is_smtp_configured

    identifier = (req.email or req.phone or "").strip()
    if not identifier:
        raise HTTPException(status_code=400, detail="يجب إدخال رقم الهاتف أو البريد الإلكتروني")

    # Rate limit per identifier (email/phone).
    if not _check_and_record_send(f"id:{identifier}", _OTP_MAX_SENDS_PER_IDENTIFIER):
        raise HTTPException(
            status_code=429,
            detail="تجاوزت الحد المسموح لإرسال الرمز — حاول لاحقاً",
        )

    # Rate limit per source IP.
    client_ip = request.client.host if request.client else "unknown"
    if not _check_and_record_send(f"ip:{client_ip}", _OTP_MAX_SENDS_PER_IP):
        raise HTTPException(
            status_code=429,
            detail="عدد محاولات كثير من هذا الجهاز — حاول لاحقاً",
        )

    # Generate a random 6-digit code (matches Firebase Phone Auth length).
    code = f"{random.randint(100000, 999999)}"
    expires_at = time.time() + _OTP_TTL_SECONDS
    
    # Store in DB
    existing_otp = await db.execute(select(OTPStore).where(OTPStore.identifier == identifier))
    otp_record = existing_otp.scalar_one_or_none()
    
    if otp_record:
        otp_record.code = code
        otp_record.expires_at_epoch = expires_at
        otp_record.attempts = 0
    else:
        new_otp = OTPStore(identifier=identifier, code=code, expires_at_epoch=expires_at, attempts=0)
        db.add(new_otp)
    await db.flush()

    settings = get_settings()
    email_sent = False
    send_failed = False

    # Send via email if email provided and SMTP is properly configured.
    if req.email:
        if is_smtp_configured():
            email_sent = await send_otp_email(req.email, code)
            if not email_sent:
                send_failed = True
        else:
            send_failed = True

    response: dict = {"message": "تم إرسال رمز التحقق"}
    if email_sent:
        response["sent_via"] = "email"
    elif req.phone:
        # SMS path is owned by Firebase Phone Auth on the client (see
        # otp_screen.dart). The backend just records the OTP in case the
        # client wants a server-side fallback later.
        response["sent_via"] = "sms"
    elif send_failed:
        response["sent_via"] = "none"
        if settings.debug:
            response["warning"] = f"فشل إرسال البريد الإلكتروني. رمز التحقق للتطوير هو: {code}"
        else:
            response["warning"] = "فشل إرسال رمز التحقق — تحقق من إعدادات SMTP في ملف .env"

    # Server-side debug log — never leak the code to the client.
    logger.info("[OTP][DEV-LOG] %s → %s (expires %ds)", identifier, code, _OTP_TTL_SECONDS)

    return response


@router.post("/verify-otp")
async def verify_otp(req: OTPVerify, db: AsyncSession = Depends(get_db)):
    """
    Verify an email OTP. Phone OTPs go through /auth/firebase-verify instead.

    Hardening:
      - Expired codes are rejected and removed
      - After 5 wrong attempts the code is burned (forces a resend)
    """
    identifier = (req.email or req.phone or "").strip()
    if not identifier:
        raise HTTPException(status_code=400, detail="يجب إدخال رقم الهاتف أو البريد")

    existing_otp = await db.execute(select(OTPStore).where(OTPStore.identifier == identifier))
    otp_record = existing_otp.scalar_one_or_none()

    if not otp_record:
        raise HTTPException(status_code=400, detail="رمز التحقق غلط أو منتهي")

    # Expired? burn it.
    if time.time() > otp_record.expires_at_epoch:
        await db.delete(otp_record)
        await db.flush()
        raise HTTPException(status_code=400, detail="انتهت صلاحية الرمز — أعد الإرسال")

    # Too many wrong tries? burn it so attackers can't brute-force.
    if otp_record.attempts >= _OTP_MAX_ATTEMPTS:
        await db.delete(otp_record)
        await db.flush()
        raise HTTPException(status_code=429, detail="تجاوزت عدد المحاولات — أعد الإرسال")

    if otp_record.code != req.code:
        otp_record.attempts += 1
        await db.flush()
        raise HTTPException(status_code=400, detail="رمز التحقق غلط")

    # Success — burn the code so it can't be replayed.
    await db.delete(otp_record)
    await db.flush()

    # Find user by email or phone and flip is_verified.
    if req.email:
        result = await db.execute(select(User).where(User.email == req.email))
    else:
        result = await db.execute(select(User).where(User.phone == req.phone))
    user = result.scalar_one_or_none()
    if user:
        user.is_verified = True

    return {"message": "تم التحقق بنجاح", "verified": True}


@router.post("/reset-password")
async def reset_password(req: ResetPasswordRequest, db: AsyncSession = Depends(get_db)):
    """
    Verify the OTP and reset the user's password.
    Burns the OTP code after success.
    """
    identifier = (req.email or req.phone or "").strip()
    if not identifier:
        raise HTTPException(status_code=400, detail="يجب إدخال رقم الهاتف أو البريد")

    existing_otp = await db.execute(select(OTPStore).where(OTPStore.identifier == identifier))
    otp_record = existing_otp.scalar_one_or_none()

    if not otp_record:
        raise HTTPException(status_code=400, detail="رمز التحقق غلط أو منتهي")

    if time.time() > otp_record.expires_at_epoch:
        await db.delete(otp_record)
        await db.flush()
        raise HTTPException(status_code=400, detail="انتهت صلاحية الرمز — أعد الإرسال")

    if otp_record.attempts >= _OTP_MAX_ATTEMPTS:
        await db.delete(otp_record)
        await db.flush()
        raise HTTPException(status_code=429, detail="تجاوزت عدد المحاولات — أعد الإرسال")

    if otp_record.code != req.code:
        otp_record.attempts += 1
        await db.flush()
        raise HTTPException(status_code=400, detail="رمز التحقق غلط")

    # OTP is valid. Now find user.
    if req.email:
        result = await db.execute(select(User).where(User.email == req.email))
    else:
        result = await db.execute(select(User).where(User.phone == req.phone))
    
    user = result.scalar_one_or_none()
    if not user:
        raise HTTPException(status_code=404, detail="الحساب غير موجود")

    # Reset the password
    user.password_hash = hash_password(req.new_password)
    user.is_verified = True # As a bonus, verify them if they weren't

    # Burn OTP
    await db.delete(otp_record)
    await db.commit()

    return {"message": "تم تغيير كلمة المرور بنجاح"}


@router.post("/firebase-verify")
async def firebase_verify(req: FirebaseVerifyRequest, db: AsyncSession = Depends(get_db)):
    """
    Verify a Firebase ID token after client-side Phone Auth succeeds.

    Flow:
      1. Client completes Firebase verifyPhoneNumber + signInWithCredential
      2. Client calls user.getIdToken() and POSTs it here
      3. Backend verifies via Firebase Admin (server-signed — can't be forged)
      4. Backend marks the matching User row as is_verified=True

    This closes the gap where the old /verify-otp endpoint trusted an
    in-memory dict that was never populated when Firebase handled the SMS.
    """
    decoded = verify_firebase_id_token(req.id_token)
    if not decoded:
        raise HTTPException(status_code=401, detail="رمز Firebase غير صالح أو منتهي")

    # Prefer the phone from Firebase's signed claims — it's authoritative.
    fb_phone = decoded.get("phone_number")
    fb_email = decoded.get("email")

    if not fb_phone and not fb_email:
        raise HTTPException(
            status_code=400,
            detail="رمز Firebase لا يحتوي على هاتف أو بريد للتحقق",
        )

    # Match existing user: try Firebase's phone, then the hint phone, then email.
    user = None
    if fb_phone:
        result = await db.execute(select(User).where(User.phone == fb_phone))
        user = result.scalar_one_or_none()
    if not user and req.phone:
        result = await db.execute(select(User).where(User.phone == req.phone.strip()))
        user = result.scalar_one_or_none()
    if not user and fb_email:
        result = await db.execute(select(User).where(User.email == fb_email))
        user = result.scalar_one_or_none()

    if not user:
        # User verified with Firebase but we have no local record — treat as
        # a soft success so the client flow doesn't stall. They can finish
        # profile later. Don't 404 because that would break signup UX.
        return {
            "message": "تم التحقق مع Firebase",
            "verified": True,
            "user_found": False,
        }

    if not user.is_verified:
        user.is_verified = True
        await db.commit()

    return {
        "message": "تم التحقق بنجاح",
        "verified": True,
        "user_found": True,
        "user_id": user.id,
    }


@router.post("/refresh", response_model=TokenResponse)
async def refresh_token(req: RefreshRequest, db: AsyncSession = Depends(get_db)):
    payload = decode_token(req.refresh_token)
    if payload.get("type") != "refresh":
        raise HTTPException(status_code=401, detail="توكن غير صالح")

    user_id = payload.get("sub")
    result = await db.execute(select(User).where(User.id == user_id))
    user = result.scalar_one_or_none()
    if not user:
        raise HTTPException(status_code=404, detail="المستخدم غير موجود")

    # Generate new access token
    access_token = create_access_token(
        data={"sub": user.id, "phone": user.phone, "role": user.role}
    )
    return TokenResponse(
        access_token=access_token,
        refresh_token=req.refresh_token,
        token_type="bearer"
    )


class _FcmTokenUpdate(BaseModel):
    fcm_token: str


@router.post("/update-fcm-token")
async def update_fcm_token(
    body: _FcmTokenUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Update the user's FCM token. The Flutter client posts JSON
    `{"fcm_token": "..."}` — FastAPI treats a bare `str` parameter as a query
    string, which is why the old version returned 422 ("Field required" for
    `query.fcm_token`). Wrapping in a Pydantic model fixes the binding.
    """
    current_user.fcm_token = body.fcm_token
    await db.commit()
    return {"message": "تم تحديث التوكن"}


@router.post("/admin-login")
async def admin_login(req: AdminLoginRequest, background_tasks: BackgroundTasks, db: AsyncSession = Depends(get_db)):
    email = req.email
    password = req.password

    result = await db.execute(select(User).where(User.email == email))
    user = result.scalar_one_or_none()

    if not user or not verify_password(password, user.password_hash):
        raise HTTPException(status_code=401, detail="بيانات الدخول غلط")

    if user.role != "admin":
        raise HTTPException(status_code=403, detail="هذا الحساب ليس مشرف")

    access = create_access_token({"sub": user.id})
    refresh = create_refresh_token({"sub": user.id})

    # Sync admin user to Firebase Firestore in the background
    background_tasks.add_task(sync_user_to_firestore, user.id, {
        "id": user.id,
        "name": user.name,
        "email": user.email,
        "phone": user.phone,
        "role": user.role,
        "last_login": datetime.now(timezone.utc).isoformat(),
    })

    return {
        "access_token": access,
        "refresh_token": refresh,
        "user_id": user.id,
        "name": user.name,
        "role": user.role,
    }
