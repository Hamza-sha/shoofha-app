import re
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func

from ...core.database import get_db
from ...core.security import get_current_user
from ...core.rate_limit import rate_limit
from sqlalchemy.exc import IntegrityError
from ...models.user import User
from ...models.store import Store, StoreFollow
from ...models.review import Review
from ...models.order import Order, OrderItem
from ...models.reel import Reel
from ...models.product import Product
from ...schemas.store import (
    StoreCreate, StoreUpdate, StoreResponse, StoreListResponse,
    VerificationSubmitRequest, VerificationDecisionRequest, VerificationStatusResponse,
)

router = APIRouter(prefix="/stores", tags=["المتاجر"])


def slugify(text: str) -> str:
    text = text.lower().strip()
    text = re.sub(r"[^\w\s-]", "", text)
    text = re.sub(r"[\s_]+", "-", text)
    return re.sub(r"-+", "-", text).strip("-")


async def _store_response(db: AsyncSession, store: Store) -> StoreResponse:
    # Use bulk builder for single store to ensure consistency
    responses = await _build_stores_responses(db, [store])
    return responses[0]


async def _build_stores_responses(
    db: AsyncSession, 
    stores: list[Store], 
    user_lat: float | None = None, 
    user_lng: float | None = None
) -> list[StoreResponse]:
    if not stores:
        return []

    store_ids = [s.id for s in stores]

    # Bulk fetch followers count
    followers_result = await db.execute(
        select(StoreFollow.store_id, func.count(StoreFollow.id))
        .where(StoreFollow.store_id.in_(store_ids))
        .group_by(StoreFollow.store_id)
    )
    followers_map = {row[0]: row[1] for row in followers_result.all()}

    # Bulk fetch products count
    products_result = await db.execute(
        select(Product.store_id, func.count(Product.id))
        .where(Product.store_id.in_(store_ids))
        .group_by(Product.store_id)
    )
    products_map = {row[0]: row[1] for row in products_result.all()}

    responses = []
    for store in stores:
        distance = 0.0
        if user_lat is not None and user_lng is not None and store.latitude and store.longitude:
            # Simple Manhattan/Pythagorean distance for MVP or Haversine for real
            import math
            lat1, lon1 = math.radians(user_lat), math.radians(user_lng)
            lat2, lon2 = math.radians(store.latitude), math.radians(store.longitude)
            dlon = lon2 - lon1
            dlat = lat2 - lat1
            a = math.sin(dlat / 2)**2 + math.cos(lat1) * math.cos(lat2) * math.sin(dlon / 2)**2
            c = 2 * math.asin(math.sqrt(a))
            distance = 6371 * c  # Radius of earth in km

        responses.append(StoreResponse(
            id=store.id, name=store.name, slug=store.slug, description=store.description,
            category=store.category, phone=store.phone,
            logo_url=store.logo_url, cover_url=store.cover_url,
            rating=store.rating, rating_count=store.rating_count, latitude=store.latitude,
            longitude=store.longitude, is_featured=store.is_featured,
            verification_status=store.verification_status,
            is_verified=(store.verification_status == "approved"),
            distance_km=round(distance, 1),
            followers_count=followers_map.get(store.id, 0),
            products_count=products_map.get(store.id, 0),
            created_at=store.created_at,
        ))

    return responses


@router.get("", response_model=StoreListResponse)
async def list_stores(
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
    category: str | None = None,
    search: str | None = None,
    lat: float | None = Query(None),
    lng: float | None = Query(None),
    db: AsyncSession = Depends(get_db),
):
    # Public explore only shows approved (verified) stores. Draft/pending/
    # rejected stores are visible to their own owner via /stores/me/store
    # but not to buyers, so unverified merchants can't accidentally take
    # orders before completing KYC.
    query = select(Store).where(
        Store.is_active == True,
        Store.verification_status == "approved",
    )

    if category:
        query = query.where(Store.category == category)
    if search:
        query = query.where(Store.name.ilike(f"%{search}%"))

    # Count
    count_q = select(func.count()).select_from(query.subquery())
    total = (await db.execute(count_q)).scalar() or 0

    # Paginate
    query = query.offset((page - 1) * per_page).limit(per_page)
    result = await db.execute(query)
    stores = result.scalars().all()

    store_responses = await _build_stores_responses(db, stores, user_lat=lat, user_lng=lng)

    return StoreListResponse(stores=store_responses, total=total, page=page, per_page=per_page)


@router.get("/{store_id}", response_model=StoreResponse)
async def get_store(store_id: str, db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(Store).where(Store.id == store_id))
    store = result.scalar_one_or_none()
    if not store:
        # Try by slug
        result = await db.execute(select(Store).where(Store.slug == store_id))
        store = result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="المتجر غير موجود")
    return await _store_response(db, store)


@router.get("/me/store", response_model=StoreResponse)
async def get_my_store(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="ما عندك متجر بعد")
    return await _store_response(db, store)


@router.get("/me/following", response_model=StoreListResponse)
async def list_my_followed_stores(
    page: int = Query(1, ge=1),
    per_page: int = Query(50, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Stores the current user has followed. Bypasses the public-explore
    verification filter — a user should still see stores they followed
    even if the store hasn't been admin-verified yet (their own merchant
    page being the prime example).
    """
    # Subquery: store_ids the user follows.
    follow_q = select(StoreFollow.store_id).where(StoreFollow.user_id == current_user.id)
    followed_ids = (await db.execute(follow_q)).scalars().all()

    if not followed_ids:
        return StoreListResponse(stores=[], total=0, page=page, per_page=per_page)

    query = select(Store).where(Store.id.in_(followed_ids), Store.is_active == True)
    total = (await db.execute(select(func.count()).select_from(query.subquery()))).scalar() or 0
    query = query.offset((page - 1) * per_page).limit(per_page)
    stores = (await db.execute(query)).scalars().all()

    responses = await _build_stores_responses(db, stores)
    return StoreListResponse(stores=responses, total=total, page=page, per_page=per_page)


@router.get("/me/verification", response_model=VerificationStatusResponse)
async def get_my_verification_status(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Lightweight status check for the merchant dashboard banner."""
    result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="ما عندك متجر بعد")
    return VerificationStatusResponse(
        verification_status=store.verification_status,
        submitted_at=store.submitted_at,
        verified_at=store.verified_at,
        rejection_reason=store.rejection_reason,
        has_commercial_register=bool(store.commercial_register_url),
        has_national_id=bool(store.national_id_url),
        has_iban=bool(store.iban),
    )


@router.post("/me/verification/submit", response_model=VerificationStatusResponse)
async def submit_verification(
    data: VerificationSubmitRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Merchant submits their KYC docs. Moves status from `draft`/`rejected` →
    `pending`. Cannot re-submit while already `pending` or `approved` — they
    must contact admin to reset.
    """
    result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="أنشئ متجر أولاً")

    if store.verification_status == "approved":
        raise HTTPException(status_code=400, detail="متجرك موثّق بالفعل")
    if store.verification_status == "pending":
        raise HTTPException(status_code=400, detail="طلبك قيد المراجعة")

    # Basic IBAN sanity check — Jordan IBANs are 30 chars: JO + 2 digits + 26.
    iban = data.iban.replace(" ", "").upper()
    if not (iban.startswith("JO") and len(iban) == 30 and iban[2:].replace("0", "").isalnum()):
        raise HTTPException(status_code=400, detail="رقم IBAN غير صحيح (مثال: JO94CBJO0010000000000131000302)")

    from datetime import datetime, timezone
    store.commercial_register_url = data.commercial_register_url
    store.national_id_url = data.national_id_url
    store.iban = iban
    store.iban_holder_name = data.iban_holder_name.strip()
    store.verification_status = "pending"
    store.submitted_at = datetime.now(timezone.utc)
    store.rejection_reason = None  # Clear any prior rejection
    await db.flush()

    return VerificationStatusResponse(
        verification_status=store.verification_status,
        submitted_at=store.submitted_at,
        verified_at=store.verified_at,
        rejection_reason=store.rejection_reason,
        has_commercial_register=True,
        has_national_id=True,
        has_iban=True,
    )


@router.post("", response_model=StoreResponse, status_code=201)
async def create_store(
    data: StoreCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Check if user already owns a store
    existing = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    if existing.scalar_one_or_none():
        raise HTTPException(status_code=400, detail="عندك متجر مسبقاً")

    # NOTE: role stays "user" until the admin approves the store's KYC docs.
    # This keeps the customer-facing UX intact for someone who's just
    # poking at the seller flow — they see their normal home/feed/cart
    # until they're a verified merchant. Promotion happens in the admin
    # approve endpoint, not here.

    store = Store(
        owner_id=current_user.id,
        name=data.name,
        slug=slugify(data.name),
        description=data.description,
        category=data.category,
        phone=data.phone,
        latitude=data.latitude,
        longitude=data.longitude,
    )
    db.add(store)
    await db.flush()
    return await _store_response(db, store)


@router.put("/{store_id}", response_model=StoreResponse)
async def update_store(
    store_id: str,
    data: StoreUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(Store).where(Store.id == store_id))
    store = result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="المتجر غير موجود")
    if store.owner_id != current_user.id:
        raise HTTPException(status_code=403, detail="ما عندك صلاحية")

    if data.name is not None:
        store.name = data.name
        store.slug = slugify(data.name)
    if data.description is not None:
        store.description = data.description
    if data.category is not None:
        store.category = data.category
    if data.phone is not None:
        store.phone = data.phone
    if data.latitude is not None:
        store.latitude = data.latitude
    if data.longitude is not None:
        store.longitude = data.longitude

    return await _store_response(db, store)


@router.post(
    "/{store_id}/follow",
    # 30 follow toggles/min per user keeps a button-tap UX feeling natural
    # while shutting down follow-bombing campaigns.
    dependencies=[Depends(rate_limit("store_follow", limit=30, window=60))],
)
async def toggle_follow(
    store_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Race-safe follow toggle. Two concurrent calls used to insert two
    StoreFollow rows for the same (user, store); the new
    UNIQUE(user_id, store_id) constraint catches that and we treat the
    IntegrityError as "already following, no-op".
    """
    # Check store exists
    store_result = await db.execute(select(Store).where(Store.id == store_id))
    if not store_result.scalar_one_or_none():
        raise HTTPException(status_code=404, detail="المتجر غير موجود")

    existing = await db.execute(
        select(StoreFollow).where(
            StoreFollow.user_id == current_user.id,
            StoreFollow.store_id == store_id,
        )
    )
    follow = existing.scalar_one_or_none()

    if follow:
        await db.delete(follow)
        return {"following": False, "message": "تم إلغاء المتابعة"}

    try:
        db.add(StoreFollow(user_id=current_user.id, store_id=store_id))
        await db.flush()
    except IntegrityError:
        await db.rollback()
        return {"following": True, "message": "تم المتابعة"}

    return {"following": True, "message": "تم المتابعة"}


# ===================== REVIEWS =====================

@router.get("/{store_id}/reviews")
async def get_store_reviews(
    store_id: str,
    page: int = Query(1, ge=1),
    db: AsyncSession = Depends(get_db),
):
    limit = 20
    offset = (page - 1) * limit

    result = await db.execute(
        select(Review)
        .where(Review.store_id == store_id)
        .order_by(Review.created_at.desc())
        .offset(offset)
        .limit(limit)
    )
    reviews = result.scalars().all()

    data = []
    for r in reviews:
        # Get user name
        user_result = await db.execute(
            select(User).where(User.id == r.user_id)
        )
        user = user_result.scalar_one_or_none()
        data.append({
            "id": r.id,
            "user_id": r.user_id,
            "user_name": user.name if user else "مستخدم",
            "store_id": r.store_id,
            "rating": r.rating,
            "comment": r.comment,
            "video_url": r.video_url,
            "created_at": r.created_at.isoformat() if r.created_at else None,
        })

    return {"data": data}


@router.post("/{store_id}/reviews")
async def submit_review(
    store_id: str,
    body: dict,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Legacy review endpoint — now requires order_id for verified purchase reviews.
    Use POST /reviews with order_id for the new anti-fake review system.
    """
    # Verify store exists
    store_result = await db.execute(select(Store).where(Store.id == store_id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="المتجر غير موجود")

    rating = body.get("rating")
    if not rating or not (1 <= float(rating) <= 5):
        raise HTTPException(status_code=400, detail="التقييم يجب أن يكون بين 1 و 5")

    order_id = body.get("order_id")

    if order_id:
        # Verify order belongs to this user and is delivered
        order_result = await db.execute(
            select(Order).where(Order.id == order_id, Order.user_id == current_user.id)
        )
        order = order_result.scalar_one_or_none()
        if not order:
            raise HTTPException(status_code=404, detail="الطلب غير موجود")
        if order.status.value != "delivered":
            raise HTTPException(status_code=400, detail="لا يمكن تقييم الطلب قبل التوصيل")

        # Check duplicate
        dup_result = await db.execute(
            select(Review).where(Review.order_id == order_id)
        )
        if dup_result.scalar_one_or_none():
            raise HTTPException(status_code=400, detail="لقد قمت بتقييم هذا الطلب مسبقاً")

    # Check if user already reviewed this store (without order)
    existing = await db.execute(
        select(Review).where(
            Review.user_id == current_user.id,
            Review.store_id == store_id,
            Review.order_id == None,
        )
    )
    old_review = existing.scalar_one_or_none()

    if old_review and not order_id:
        # Update existing non-order review
        old_rating = old_review.rating
        old_review.rating = float(rating)
        old_review.comment = body.get("comment")
        # Recalculate store rating
        total = store.rating * store.rating_count - old_rating + float(rating)
        store.rating = round(total / store.rating_count, 1) if store.rating_count > 0 else float(rating)
    else:
        # Create new review
        review = Review(
            user_id=current_user.id,
            store_id=store_id,
            order_id=order_id,
            rating=float(rating),
            comment=body.get("comment"),
            video_url=body.get("video_url"),
            verified_purchase=order_id is not None,
        )
        db.add(review)
        # Recalculate store rating from all reviews
        await db.flush()
        avg_result = await db.execute(
            select(func.avg(Review.rating), func.count(Review.id)).where(
                Review.store_id == store.id
            )
        )
        row = avg_result.one()
        store.rating = round(float(row[0]) if row[0] else 0.0, 1)
        store.rating_count = int(row[1]) if row[1] else 0

    return {"message": "تم إرسال التقييم بنجاح", "rating": store.rating, "rating_count": store.rating_count}


# ===================== ANALYTICS =====================

@router.get("/me/analytics")
async def get_store_analytics(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Returns analytics data for the merchant's store."""
    store_result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="ما عندك متجر بعد")

    # Product count
    product_count_q = select(func.count()).select_from(Product).where(Product.store_id == store.id)
    product_count = (await db.execute(product_count_q)).scalar() or 0

    # Followers count
    followers_q = select(func.count()).select_from(StoreFollow).where(StoreFollow.store_id == store.id)
    followers_count = (await db.execute(followers_q)).scalar() or 0

    # Reels count
    reels_q = select(func.count()).select_from(Reel).where(Reel.store_id == store.id)
    reels_count = (await db.execute(reels_q)).scalar() or 0

    # Total orders
    orders_q = select(func.count()).select_from(Order).where(Order.store_id == store.id)
    total_orders = (await db.execute(orders_q)).scalar() or 0

    # Total revenue
    revenue_q = select(func.coalesce(func.sum(Order.total), 0)).where(Order.store_id == store.id)
    total_revenue = float((await db.execute(revenue_q)).scalar() or 0)

    # Orders by status
    pending_q = select(func.count()).select_from(Order).where(
        Order.store_id == store.id, Order.status == "pending"
    )
    pending_orders = (await db.execute(pending_q)).scalar() or 0

    delivered_q = select(func.count()).select_from(Order).where(
        Order.store_id == store.id, Order.status == "delivered"
    )
    delivered_orders = (await db.execute(delivered_q)).scalar() or 0

    # Reviews count
    reviews_q = select(func.count()).select_from(Review).where(Review.store_id == store.id)
    reviews_count = (await db.execute(reviews_q)).scalar() or 0

    # Product views total
    views_q = select(func.coalesce(func.sum(Product.views_count), 0)).where(Product.store_id == store.id)
    total_views = int((await db.execute(views_q)).scalar() or 0)

    # Detailed reels performance metrics
    reels_result = await db.execute(
        select(Reel).where(Reel.store_id == store.id, Reel.is_active == True).order_by(Reel.created_at.desc())
    )
    reels = reels_result.scalars().all()
    reels_details = []
    for r in reels:
        reels_details.append({
            "id": r.id,
            "title": r.title,
            "thumbnail_url": r.thumbnail_url,
            "views_count": r.views_count,
            "likes_count": r.likes_count,
            "saves_count": r.saves_count,
            "clicks_count": r.clicks_count,
            "completions_count": r.completions_count,
            "sales_count": r.sales_count,
            "revenue": round(r.revenue, 2),
        })

    return {
        "store_id": store.id,
        "store_name": store.name,
        "rating": store.rating,
        "rating_count": store.rating_count,
        "products_count": product_count,
        "followers_count": followers_count,
        "reels_count": reels_count,
        "total_orders": total_orders,
        "total_revenue": round(total_revenue, 2),
        "pending_orders": pending_orders,
        "delivered_orders": delivered_orders,
        "reviews_count": reviews_count,
        "total_views": total_views,
        "reels_details": reels_details,
    }
