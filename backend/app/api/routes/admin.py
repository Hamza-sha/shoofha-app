from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func
from datetime import datetime, timedelta, timezone

from ...core.database import get_db
from ...core.security import get_current_user
from ...models.user import User
from ...models.store import Store, StoreFollow
from ...models.product import Product
from ...models.reel import Reel, ReelLike, ReelSave
from ...models.order import Order
from ...models.message import Message, Conversation
from ...models.notification import Notification
from ...core.firebase_admin import send_push_notification
from fastapi import BackgroundTasks

router = APIRouter(prefix="/admin", tags=["لوحة الأدمن"])


async def _require_admin(current_user: User = Depends(get_current_user)):
    if current_user.role != "admin":
        raise HTTPException(status_code=403, detail="صلاحيات الأدمن مطلوبة")
    return current_user


@router.get("/dashboard")
async def dashboard_stats(
    admin: User = Depends(_require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Main dashboard — all app statistics"""

    # Users
    total_users = (await db.execute(select(func.count()).select_from(User))).scalar() or 0
    new_users_7d = (await db.execute(
        select(func.count()).select_from(User).where(
            User.created_at >= datetime.now(timezone.utc) - timedelta(days=7)
        )
    )).scalar() or 0

    # Stores
    total_stores = (await db.execute(select(func.count()).select_from(Store).where(Store.is_active == True))).scalar() or 0

    # Products
    total_products = (await db.execute(select(func.count()).select_from(Product).where(Product.is_active == True))).scalar() or 0

    # Reels
    total_reels = (await db.execute(select(func.count()).select_from(Reel))).scalar() or 0
    total_reel_views = (await db.execute(select(func.sum(Reel.views_count)))).scalar() or 0
    total_reel_likes = (await db.execute(select(func.sum(Reel.likes_count)))).scalar() or 0
    total_reel_saves = (await db.execute(select(func.sum(Reel.saves_count)))).scalar() or 0

    # Orders
    total_orders = (await db.execute(select(func.count()).select_from(Order))).scalar() or 0
    total_revenue = (await db.execute(select(func.sum(Order.total)))).scalar() or 0.0
    pending_orders = (await db.execute(
        select(func.count()).select_from(Order).where(Order.status == "pending")
    )).scalar() or 0

    # Follows
    total_follows = (await db.execute(select(func.count()).select_from(StoreFollow))).scalar() or 0

    # Messages
    total_messages = (await db.execute(select(func.count()).select_from(Message))).scalar() or 0
    total_conversations = (await db.execute(select(func.count()).select_from(Conversation))).scalar() or 0

    return {
        "users": {
            "total": total_users,
            "new_last_7_days": new_users_7d,
        },
        "stores": {
            "total": total_stores,
            "total_follows": total_follows,
        },
        "products": {
            "total": total_products,
        },
        "reels": {
            "total": total_reels,
            "total_views": total_reel_views,
            "total_likes": total_reel_likes,
            "total_saves": total_reel_saves,
        },
        "orders": {
            "total": total_orders,
            "total_revenue": round(total_revenue or 0, 2),
            "pending": pending_orders,
        },
        "messages": {
            "total_messages": total_messages,
            "total_conversations": total_conversations,
        },
    }


@router.get("/stores")
async def list_all_stores(
    admin: User = Depends(_require_admin),
    db: AsyncSession = Depends(get_db),
):
    """List all stores with their performance metrics (bulk queries)"""
    result = await db.execute(select(Store).order_by(Store.created_at.desc()))
    stores = result.scalars().all()
    if not stores:
        return {"stores": [], "total": 0}

    store_ids = [s.id for s in stores]
    owner_ids = [s.owner_id for s in stores]

    # Bulk: products count per store
    prod_q = await db.execute(
        select(Product.store_id, func.count())
        .where(Product.store_id.in_(store_ids))
        .group_by(Product.store_id)
    )
    prod_map = dict(prod_q.all())

    # Bulk: reels count + views + likes per store
    reel_q = await db.execute(
        select(
            Reel.store_id,
            func.count(),
            func.coalesce(func.sum(Reel.views_count), 0),
            func.coalesce(func.sum(Reel.likes_count), 0),
        )
        .where(Reel.store_id.in_(store_ids))
        .group_by(Reel.store_id)
    )
    reel_map = {r[0]: (r[1], r[2], r[3]) for r in reel_q.all()}

    # Bulk: followers count per store
    follow_q = await db.execute(
        select(StoreFollow.store_id, func.count())
        .where(StoreFollow.store_id.in_(store_ids))
        .group_by(StoreFollow.store_id)
    )
    follow_map = dict(follow_q.all())

    # Bulk: orders count + revenue per store
    order_q = await db.execute(
        select(
            Order.store_id,
            func.count(),
            func.coalesce(func.sum(Order.total), 0),
        )
        .where(Order.store_id.in_(store_ids))
        .group_by(Order.store_id)
    )
    order_map = {r[0]: (r[1], r[2]) for r in order_q.all()}

    # Bulk: owners
    owner_q = await db.execute(select(User).where(User.id.in_(owner_ids)))
    owner_map = {u.id: u for u in owner_q.scalars().all()}

    store_data = []
    for store in stores:
        owner = owner_map.get(store.owner_id)
        reel_stats = reel_map.get(store.id, (0, 0, 0))
        order_stats = order_map.get(store.id, (0, 0.0))

        store_data.append({
            "id": store.id,
            "name": store.name,
            "slug": store.slug,
            "category": store.category,
            "is_active": store.is_active,
            "is_featured": store.is_featured,
            "rating": store.rating,
            "created_at": store.created_at.isoformat(),
            "owner": {
                "id": owner.id if owner else None,
                "name": owner.name if owner else None,
                "email": owner.email if owner else None,
                "phone": owner.phone if owner else None,
            },
            "metrics": {
                "products": prod_map.get(store.id, 0),
                "reels": reel_stats[0],
                "reel_views": reel_stats[1],
                "reel_likes": reel_stats[2],
                "followers": follow_map.get(store.id, 0),
                "orders": order_stats[0],
                "revenue": round(order_stats[1] or 0, 2),
            },
        })

    return {"stores": store_data, "total": len(store_data)}


# ─── Verification workflow ─────────────────────────────────────────
# Admin reviews KYC docs submitted by merchants and approves/rejects them.
# Approved stores become public + can take orders. Rejected stores get a
# reason back and can re-submit.
# ───────────────────────────────────────────────────────────────────

@router.get("/stores/pending-verification")
async def list_pending_verifications(
    admin: User = Depends(_require_admin),
    db: AsyncSession = Depends(get_db),
):
    """List stores waiting for KYC review, oldest first (FIFO queue)."""
    result = await db.execute(
        select(Store)
        .where(Store.verification_status == "pending")
        .order_by(Store.submitted_at.asc())
    )
    stores = result.scalars().all()
    return {
        "stores": [
            {
                "id": s.id,
                "name": s.name,
                "owner_id": s.owner_id,
                "category": s.category,
                "phone": s.phone,
                "submitted_at": s.submitted_at.isoformat() if s.submitted_at else None,
                "commercial_register_url": s.commercial_register_url,
                "national_id_url": s.national_id_url,
                "iban": s.iban,
                "iban_holder_name": s.iban_holder_name,
                "rejection_reason": s.rejection_reason,
            }
            for s in stores
        ],
        "total": len(stores),
    }


@router.post("/stores/{store_id}/approve")
async def approve_store_verification(
    store_id: str,
    background_tasks: BackgroundTasks,
    admin: User = Depends(_require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Mark a store as verified. Store becomes public + can take orders."""
    result = await db.execute(select(Store).where(Store.id == store_id))
    store = result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="المتجر غير موجود")
    if store.verification_status != "pending":
        raise HTTPException(
            status_code=400,
            detail=f"لا يمكن الموافقة — الحالة الحالية: {store.verification_status}",
        )

    store.verification_status = "approved"
    store.verified_at = datetime.now(timezone.utc)
    store.verified_by = admin.id
    store.rejection_reason = None

    # Promote the owner to merchant role NOW (not at store creation). This
    # is the moment the user becomes a real seller — before this, they
    # were a regular user who happened to be drafting a store.
    owner_result = await db.execute(select(User).where(User.id == store.owner_id))
    owner = owner_result.scalar_one_or_none()
    if owner and owner.role == "user":
        owner.role = "merchant"

    await db.flush()

    # DB Notification — `Notification` uses `data` (JSON string) for any
    # context-specific payload, not a `related_id` column. Encode the
    # store id there so the client can route the tap to the right page.
    import json as _json
    notif = Notification(
        user_id=store.owner_id,
        type="store_approved",
        title="تهانينا! 🎉",
        body="تم توثيق متجرك بنجاح. يمكنك الآن إضافة المنتجات والبدء في البيع.",
        data=_json.dumps({"store_id": store.id}),
    )
    db.add(notif)
    await db.commit()

    if owner and owner.fcm_token:
        background_tasks.add_task(
            send_push_notification,
            fcm_token=owner.fcm_token,
            title=notif.title,
            body=notif.body,
            notification_type="store_approved",
            target_id=store.id,
        )

    return {"message": "تم توثيق المتجر", "store_id": store.id, "status": "approved"}


@router.post("/stores/{store_id}/reject")
async def reject_store_verification(
    store_id: str,
    payload: dict,
    background_tasks: BackgroundTasks,
    admin: User = Depends(_require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Reject a verification submission with a reason. Merchant can re-submit."""
    reason = (payload.get("reason") or "").strip()
    if not reason:
        raise HTTPException(status_code=400, detail="يجب إدخال سبب الرفض")

    result = await db.execute(select(Store).where(Store.id == store_id))
    store = result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="المتجر غير موجود")
    if store.verification_status != "pending":
        raise HTTPException(
            status_code=400,
            detail=f"لا يمكن الرفض — الحالة الحالية: {store.verification_status}",
        )

    store.verification_status = "rejected"
    store.rejection_reason = reason
    store.verified_at = None
    store.verified_by = None
    owner_result = await db.execute(select(User).where(User.id == store.owner_id))
    owner = owner_result.scalar_one_or_none()

    # DB Notification — encode store id + rejection reason into `data`
    # for the client to read; `related_id` is not a column on Notification.
    import json as _json
    notif = Notification(
        user_id=store.owner_id,
        type="store_rejected",
        title="تم رفض طلب التوثيق ⚠️",
        body=f"نأسف، تم رفض طلب توثيق المتجر. السبب: {reason}",
        data=_json.dumps({"store_id": store.id, "reason": reason}),
    )
    db.add(notif)
    await db.commit()

    if owner and owner.fcm_token:
        background_tasks.add_task(
            send_push_notification,
            fcm_token=owner.fcm_token,
            title=notif.title,
            body=notif.body,
            notification_type="store_rejected",
            target_id=store.id,
        )

    return {"message": "تم رفض الطلب", "store_id": store.id, "status": "rejected", "reason": reason}


@router.get("/users")
async def list_all_users(
    admin: User = Depends(_require_admin),
    db: AsyncSession = Depends(get_db),
):
    """List all users"""
    result = await db.execute(select(User).order_by(User.created_at.desc()))
    users = result.scalars().all()

    return {"users": [{
        "id": u.id,
        "name": u.name,
        "email": u.email,
        "phone": u.phone,
        "role": u.role,
        "is_active": u.is_active,
        "is_verified": u.is_verified,
        "created_at": u.created_at.isoformat(),
    } for u in users], "total": len(users)}


@router.get("/reels")
async def list_all_reels(
    admin: User = Depends(_require_admin),
    db: AsyncSession = Depends(get_db),
):
    """List all reels with engagement metrics (bulk store names)"""
    result = await db.execute(select(Reel).order_by(Reel.created_at.desc()))
    reels = result.scalars().all()
    if not reels:
        return {"reels": [], "total": 0}

    # Bulk fetch store names
    store_ids = list({r.store_id for r in reels})
    store_q = await db.execute(
        select(Store.id, Store.name).where(Store.id.in_(store_ids))
    )
    store_map = dict(store_q.all())

    reel_data = []
    for r in reels:
        reel_data.append({
            "id": r.id,
            "title": r.title,
            "store_id": r.store_id,
            "store_name": store_map.get(r.store_id),
            "views": r.views_count,
            "likes": r.likes_count,
            "saves": r.saves_count,
            "engagement_rate": round(
                ((r.likes_count + r.saves_count) / max(r.views_count, 1)) * 100, 1
            ),
            "created_at": r.created_at.isoformat(),
        })

    return {"reels": reel_data, "total": len(reel_data)}


@router.get("/activity")
async def recent_activity(
    admin: User = Depends(_require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Recent activity feed for the admin"""
    activities = []

    # Recent signups
    recent_users = await db.execute(
        select(User).order_by(User.created_at.desc()).limit(5)
    )
    for u in recent_users.scalars().all():
        activities.append({
            "type": "signup",
            "icon": "person_add",
            "title": f"مستخدم جديد: {u.name}",
            "subtitle": u.email or u.phone,
            "time": u.created_at.isoformat(),
        })

    # Recent orders
    recent_orders = await db.execute(
        select(Order).order_by(Order.created_at.desc()).limit(5)
    )
    for o in recent_orders.scalars().all():
        activities.append({
            "type": "order",
            "icon": "shopping_cart",
            "title": f"طلب جديد #{o.order_number}",
            "subtitle": f"{o.total} د.أ",
            "time": o.created_at.isoformat(),
        })

    # Recent reels (bulk store name fetch)
    recent_reels = await db.execute(
        select(Reel).order_by(Reel.created_at.desc()).limit(5)
    )
    recent_reels_list = recent_reels.scalars().all()
    if recent_reels_list:
        reel_store_ids = list({r.store_id for r in recent_reels_list})
        reel_store_q = await db.execute(
            select(Store.id, Store.name).where(Store.id.in_(reel_store_ids))
        )
        reel_store_map = dict(reel_store_q.all())
        for r in recent_reels_list:
            activities.append({
                "type": "reel",
                "icon": "videocam",
                "title": f"ريل جديد: {r.title}",
                "subtitle": reel_store_map.get(r.store_id, ""),
                "time": r.created_at.isoformat(),
            })

    # Sort by time descending
    activities.sort(key=lambda x: x["time"], reverse=True)

    return {"activities": activities[:20]}


@router.post("/seed-admin")
async def seed_admin(
    admin: User = Depends(_require_admin),
    db: AsyncSession = Depends(get_db),
):
    """Create the admin account (requires existing admin — one-time bootstrap via lifespan)"""
    from ...core.security import hash_password
    from ...core.config import get_settings

    cfg = get_settings()

    existing = await db.execute(select(User).where(User.email == cfg.admin_email))
    if existing.scalar_one_or_none():
        return {"message": "حساب الأدمن موجود مسبقاً"}

    new_admin = User(
        phone=cfg.admin_phone,
        name="Hamza Admin",
        email=cfg.admin_email,
        password_hash=hash_password(cfg.admin_password),
        is_verified=True,
        role="admin",
    )
    db.add(new_admin)
    return {"message": "تم إنشاء حساب الأدمن بنجاح"}
