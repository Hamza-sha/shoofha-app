"""
Firebase Admin SDK initialization for server-side operations.

Setup:
  1. Download service account JSON from Firebase Console
  2. Place it at: backend/firebase-service-account.json
  3. Or set FIREBASE_SERVICE_ACCOUNT_PATH env var

Used for:
  - Sending push notifications via FCM
  - Syncing user data to Firestore
  - Verifying App Check tokens (optional)
"""

import os
import asyncio
import json
import logging
from datetime import datetime, timezone

import firebase_admin
from firebase_admin import credentials, messaging, auth as fb_auth
from .config import get_settings

logger = logging.getLogger(__name__)

_app = None


def init_firebase():
    """Initialize Firebase Admin SDK. Safe to call multiple times."""
    global _app
    if _app is not None:
        return _app

    settings = get_settings()

    # Try service account file path
    sa_path = getattr(settings, 'firebase_service_account_path', None) or os.environ.get(
        'FIREBASE_SERVICE_ACCOUNT_PATH',
        os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(__file__))), 'firebase-service-account.json')
    )

    project_id = None
    if os.path.exists(sa_path):
        try:
            with open(sa_path, "r", encoding="utf-8") as f:
                sa_data = json.load(f)
                project_id = sa_data.get("project_id")
        except Exception as e:
            print(f"[WARN] Failed to read project_id from service account: {e}")

    bucket_name = settings.firebase_storage_bucket
    if not bucket_name and project_id:
        bucket_name = f"{project_id}.firebasestorage.app"

    options = {}
    if bucket_name:
        options["storageBucket"] = bucket_name

    if os.path.exists(sa_path):
        cred = credentials.Certificate(sa_path)
        _app = firebase_admin.initialize_app(cred, options)
        print(f"[OK] Firebase Admin initialized from service account file. Bucket: {options.get('storageBucket')}")
        return _app

    # Try environment variable with JSON content
    sa_json = os.environ.get('FIREBASE_SERVICE_ACCOUNT_JSON')
    if sa_json:
        try:
            sa_dict = json.loads(sa_json)
            project_id = sa_dict.get("project_id")
            bucket_name = settings.firebase_storage_bucket
            if not bucket_name and project_id:
                bucket_name = f"{project_id}.firebasestorage.app"
            if bucket_name:
                options["storageBucket"] = bucket_name
        except Exception:
            pass
        cred = credentials.Certificate(sa_dict)
        _app = firebase_admin.initialize_app(cred, options)
        print(f"[OK] Firebase Admin initialized from env JSON. Bucket: {options.get('storageBucket')}")
        return _app

    # Initialize without credentials (limited functionality)
    try:
        _app = firebase_admin.initialize_app()
        print("[WARN] Firebase Admin initialized without explicit credentials")
    except Exception as e:
        print(f"[WARN] Firebase Admin not initialized: {e}")
        _app = None

    return _app


async def send_push_notification(
    fcm_token: str,
    title: str,
    body: str,
    data: dict | None = None,
    notification_type: str = "general",
    target_id: str = "",
) -> bool:
    """
    Send a push notification to a specific device.

    Args:
        fcm_token: The device's FCM registration token
        title: Notification title
        body: Notification body text
        data: Additional data payload for navigation
        notification_type: Type for client-side routing (order, message, store, etc.)
        target_id: ID related to the notification type

    Returns:
        True if sent successfully, False otherwise
    """
    if _app is None:
        print("[WARN] Firebase Admin not initialized — cannot send push")
        return False

    if not fcm_token:
        return False

    payload_data = {
        'type': notification_type,
        'id': target_id,
    }
    if data:
        payload_data.update({k: str(v) for k, v in data.items()})

    message = messaging.Message(
        notification=messaging.Notification(
            title=title,
            body=body,
        ),
        data=payload_data,
        token=fcm_token,
        android=messaging.AndroidConfig(
            priority='high',
            notification=messaging.AndroidNotification(
                channel_id='shoofha_default',
                priority='high',
                default_sound=True,
            ),
        ),
        apns=messaging.APNSConfig(
            payload=messaging.APNSPayload(
                aps=messaging.Aps(
                    alert=messaging.ApsAlert(
                        title=title,
                        body=body,
                    ),
                    sound='default',
                    badge=1,
                ),
            ),
        ),
    )

    try:
        response = await asyncio.to_thread(messaging.send, message)
        print(f"[FCM] Sent to token {fcm_token[:20]}... → {response}")
        return True
    except messaging.UnregisteredError:
        print(f"[FCM] Token unregistered: {fcm_token[:20]}...")
        return False
    except Exception as e:
        print(f"[FCM] Send error: {e}")
        return False


async def send_push_to_user(db, user_id: str, title: str, body: str, **kwargs) -> bool:
    """
    Send push notification to a user by their ID.
    Also saves the notification to the database.
    """
    from sqlalchemy import select
    from ..models.user import User
    from ..models.notification import Notification

    result = await db.execute(select(User).where(User.id == user_id))
    user = result.scalar_one_or_none()
    if not user:
        return False

    # Save to DB
    notif = Notification(
        user_id=user_id,
        title=title,
        body=body,
        type=kwargs.get('notification_type', 'general'),
        data=json.dumps(kwargs.get('data', {})),
    )
    db.add(notif)
    await db.commit()

    # Send FCM push
    if user.fcm_token:
        return await send_push_notification(
            fcm_token=user.fcm_token,
            title=title,
            body=body,
            **kwargs,
        )

    return False


async def send_push_to_multiple(
    tokens: list[str],
    title: str,
    body: str,
    data: dict | None = None,
    notification_type: str = "general",
    target_id: str = "",
) -> int:
    """
    Send push notification to multiple devices.
    Returns count of successful sends.
    """
    if _app is None or not tokens:
        return 0

    payload_data = {
        'type': notification_type,
        'id': target_id,
    }
    if data:
        payload_data.update({k: str(v) for k, v in data.items()})

    message = messaging.MulticastMessage(
        notification=messaging.Notification(
            title=title,
            body=body,
        ),
        data=payload_data,
        tokens=tokens,
        android=messaging.AndroidConfig(priority='high'),
        apns=messaging.APNSConfig(
            payload=messaging.APNSPayload(
                aps=messaging.Aps(sound='default', badge=1),
            ),
        ),
    )

    try:
        response = await asyncio.to_thread(messaging.send_each_for_multicast, message)
        print(f"[FCM] Multicast: {response.success_count} success, {response.failure_count} failed")
        return response.success_count
    except Exception as e:
        print(f"[FCM] Multicast error: {e}")
        return 0


def verify_firebase_id_token(id_token: str) -> dict | None:
    """
    Verify a Firebase ID token issued on the client after phone/google sign-in.

    Returns the decoded token dict on success (contains uid, phone_number, email, etc.)
    or None on any failure. Never raises — the caller decides how to respond.

    The decoded token is trustworthy because Firebase signs it server-side; the
    client cannot forge a valid phone_number claim.
    """
    if _app is None:
        logger.warning("[FirebaseAuth] Admin SDK not initialized — cannot verify ID token")
        return None

    if not id_token:
        return None

    try:
        # check_revoked=False to keep this fast; we don't use session revocation.
        decoded = fb_auth.verify_id_token(id_token, check_revoked=False)
        return decoded
    except fb_auth.ExpiredIdTokenError:
        logger.info("[FirebaseAuth] ID token expired")
        return None
    except fb_auth.RevokedIdTokenError:
        logger.info("[FirebaseAuth] ID token revoked")
        return None
    except fb_auth.InvalidIdTokenError as e:
        logger.warning("[FirebaseAuth] Invalid ID token: %s", e)
        return None
    except Exception as e:
        logger.error("[FirebaseAuth] Unexpected error verifying token: %s", e)
        return None


def sync_user_to_firestore(user_id: str, data: dict) -> None:
    """
    Sync user data to Firebase Firestore 'users' collection.

    Uses merge=True so existing fields are preserved and only
    the supplied keys are created/updated.

    This is intentionally synchronous and should be called inside a
    try/except so that a Firestore failure never breaks the auth flow.
    """
    if _app is None:
        logger.warning("[Firestore] Firebase Admin not initialized — skipping user sync")
        return

    try:
        from firebase_admin import firestore

        db = firestore.client()

        # Ensure last_login is always set when syncing
        if "last_login" not in data:
            data["last_login"] = datetime.now(timezone.utc).isoformat()

        db.collection("users").document(user_id).set(data, merge=True)
        logger.info("[Firestore] Synced user %s", user_id)
    except Exception as e:
        logger.error("[Firestore] Failed to sync user %s: %s", user_id, e)


async def send_push_to_user_bg(user_id: str, title: str, body: str, **kwargs) -> bool:
    """
    Wrapper for send_push_to_user that creates its own DB session.
    Safe to use with FastAPI BackgroundTasks.
    """
    from .database import async_session
    async with async_session() as db:
        return await send_push_to_user(db, user_id, title, body, **kwargs)

