"""
Review API Routes — Anti-Fake Review System
=============================================
Implements verified-purchase reviews with the following protections:
1. Only delivered orders can be reviewed
2. One review per order (unique constraint)
3. Rate limiting: max 5 reviews per user per day
4. Minimum order age: 1 hour after delivery before reviewing
5. Review text minimum length: 10 characters (if provided)
6. Suspicious pattern detection: flags users with all-same ratings
7. Verified purchase badge for actual buyers
"""

from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func, and_

from ...core.database import get_db
from ...core.security import get_current_user
from ...models.user import User
from ...models.store import Store
from ...models.order import Order, OrderStatus
from ...models.review import Review
from ...schemas.review import ReviewCreate, ReviewResponse, ReviewListResponse

router = APIRouter(prefix="/reviews", tags=["التقييمات"])

# --- Constants ---
MAX_REVIEWS_PER_DAY = 5
MIN_ORDER_AGE_HOURS = 1
MIN_COMMENT_LENGTH = 10
SUSPICIOUS_REVIEW_THRESHOLD = 5  # Check pattern after this many reviews


async def _check_suspicious_pattern(db: AsyncSession, user_id: str) -> tuple[bool, str | None]:
    """
    Detect suspicious rating patterns.
    Flags if a user gives ALL 5-star or ALL 1-star reviews
    after reaching the threshold number of reviews.
    """
    result = await db.execute(
        select(Review.rating).where(Review.user_id == user_id)
    )
    ratings = [row[0] for row in result.all()]

    if len(ratings) < SUSPICIOUS_REVIEW_THRESHOLD:
        return False, None

    # Check if all ratings are the same extreme value
    if all(r == 5.0 for r in ratings):
        return True, "all_five_stars"
    if all(r == 1.0 for r in ratings):
        return True, "all_one_star"

    return False, None


@router.post("", status_code=201)
async def create_review(
    req: ReviewCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Submit a verified-purchase review for a delivered order.

    Anti-fake protections applied:
    - Order must exist and belong to the current user
    - Order must have status 'delivered'
    - Order must be at least 1 hour old (prevents instant fake reviews)
    - No duplicate review per order
    - Max 5 reviews per user per day (rate limiting)
    - Comment text must be at least 10 characters if provided
    - Suspicious patterns are flagged for admin review
    """
    now = datetime.now(timezone.utc)

    # 1. Verify the order exists and belongs to this user
    order_result = await db.execute(
        select(Order).where(Order.id == req.order_id)
    )
    order = order_result.scalar_one_or_none()
    if not order:
        raise HTTPException(status_code=404, detail="الطلب غير موجود")

    if order.user_id != current_user.id:
        raise HTTPException(status_code=403, detail="هذا الطلب لا يخصك")

    # 2. Verify order status is "delivered"
    if order.status != OrderStatus.delivered:
        raise HTTPException(
            status_code=400,
            detail="لا يمكن تقييم الطلب قبل التوصيل"
        )

    # 3. Verify order is at least 1 hour old (based on created_at)
    order_age = now - order.created_at.replace(tzinfo=timezone.utc) if order.created_at.tzinfo is None else now - order.created_at
    if order_age < timedelta(hours=MIN_ORDER_AGE_HOURS):
        remaining_minutes = int((timedelta(hours=MIN_ORDER_AGE_HOURS) - order_age).total_seconds() / 60)
        raise HTTPException(
            status_code=400,
            detail=f"يرجى الانتظار {remaining_minutes} دقيقة قبل التقييم"
        )

    # 4. Check no existing review for this order
    existing_result = await db.execute(
        select(Review).where(Review.order_id == req.order_id)
    )
    if existing_result.scalar_one_or_none():
        raise HTTPException(
            status_code=400,
            detail="لقد قمت بتقييم هذا الطلب مسبقاً"
        )

    # 5. Check daily rate limit (max 5 reviews per day)
    today_start = now.replace(hour=0, minute=0, second=0, microsecond=0)
    daily_count_result = await db.execute(
        select(func.count()).select_from(Review).where(
            and_(
                Review.user_id == current_user.id,
                Review.created_at >= today_start,
            )
        )
    )
    daily_count = daily_count_result.scalar() or 0
    if daily_count >= MAX_REVIEWS_PER_DAY:
        raise HTTPException(
            status_code=429,
            detail="لقد وصلت للحد الأقصى من التقييمات اليوم (5 تقييمات). حاول غداً."
        )

    # 6. Validate review text length (if comment provided)
    if req.comment is not None and len(req.comment.strip()) > 0:
        if len(req.comment.strip()) < MIN_COMMENT_LENGTH:
            raise HTTPException(
                status_code=400,
                detail=f"يجب أن يكون التعليق {MIN_COMMENT_LENGTH} أحرف على الأقل"
            )

    # 7. Create the review with verified_purchase=True
    review = Review(
        user_id=current_user.id,
        store_id=order.store_id,
        order_id=order.id,
        rating=req.rating,
        comment=req.comment.strip() if req.comment else None,
        video_url=req.video_url,
        verified_purchase=True,
    )
    db.add(review)
    await db.flush()

    # 8. Check for suspicious patterns and flag if needed
    is_suspicious, flag_reason = await _check_suspicious_pattern(db, current_user.id)
    if is_suspicious:
        # Flag all reviews from this user
        user_reviews_result = await db.execute(
            select(Review).where(Review.user_id == current_user.id)
        )
        for r in user_reviews_result.scalars().all():
            r.is_flagged = True
            r.flag_reason = flag_reason

    # 9. Update store average rating
    store_result = await db.execute(
        select(Store).where(Store.id == order.store_id)
    )
    store = store_result.scalar_one_or_none()
    if store:
        # Recalculate from all reviews for accuracy
        avg_result = await db.execute(
            select(func.avg(Review.rating), func.count(Review.id)).where(
                Review.store_id == store.id
            )
        )
        row = avg_result.one()
        avg_rating = float(row[0]) if row[0] else 0.0
        review_count = int(row[1]) if row[1] else 0
        store.rating = round(avg_rating, 1)
        store.rating_count = review_count

    return {
        "message": "تم إرسال التقييم بنجاح",
        "review": {
            "id": review.id,
            "rating": review.rating,
            "comment": review.comment,
            "video_url": review.video_url,
            "verified_purchase": review.verified_purchase,
            "is_flagged": review.is_flagged,
        },
        "store_rating": store.rating if store else None,
        "store_rating_count": store.rating_count if store else None,
    }


@router.get("/order/{order_id}")
async def get_review_for_order(
    order_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Check if a review exists for a specific order."""
    # Verify order belongs to user
    order_result = await db.execute(
        select(Order).where(Order.id == order_id, Order.user_id == current_user.id)
    )
    order = order_result.scalar_one_or_none()
    if not order:
        raise HTTPException(status_code=404, detail="الطلب غير موجود")

    review_result = await db.execute(
        select(Review).where(Review.order_id == order_id)
    )
    review = review_result.scalar_one_or_none()

    if not review:
        return {"has_review": False, "review": None}

    return {
        "has_review": True,
        "review": {
            "id": review.id,
            "rating": review.rating,
            "comment": review.comment,
            "video_url": review.video_url,
            "verified_purchase": review.verified_purchase,
            "created_at": review.created_at.isoformat() if review.created_at else None,
        },
    }


@router.get("/store/{store_id}", response_model=ReviewListResponse)
async def get_store_reviews(
    store_id: str,
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=50),
    db: AsyncSession = Depends(get_db),
):
    """Get paginated reviews for a store (public endpoint, no auth required)."""
    # Verify store exists
    store_result = await db.execute(select(Store).where(Store.id == store_id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="المتجر غير موجود")

    # Count total reviews
    count_result = await db.execute(
        select(func.count()).select_from(Review).where(Review.store_id == store_id)
    )
    total = count_result.scalar() or 0

    # Average rating
    avg_result = await db.execute(
        select(func.avg(Review.rating)).where(Review.store_id == store_id)
    )
    avg_rating = float(avg_result.scalar() or 0.0)

    # Fetch paginated reviews
    offset = (page - 1) * per_page
    reviews_result = await db.execute(
        select(Review)
        .where(Review.store_id == store_id)
        .order_by(Review.created_at.desc())
        .offset(offset)
        .limit(per_page)
    )
    reviews = reviews_result.scalars().all()

    # Build response with user names
    review_responses = []
    for r in reviews:
        user_result = await db.execute(select(User).where(User.id == r.user_id))
        user = user_result.scalar_one_or_none()
        review_responses.append(ReviewResponse(
            id=r.id,
            user_id=r.user_id,
            user_name=user.name if user else "مستخدم",
            store_id=r.store_id,
            order_id=r.order_id,
            rating=r.rating,
            comment=r.comment,
            video_url=r.video_url,
            verified_purchase=r.verified_purchase,
            is_flagged=r.is_flagged,
            created_at=r.created_at,
        ))

    return ReviewListResponse(
        reviews=review_responses,
        total=total,
        average_rating=round(avg_rating, 1),
    )


@router.delete("/{review_id}")
async def delete_review(
    review_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Delete a review (only by its author)."""
    result = await db.execute(
        select(Review).where(Review.id == review_id)
    )
    review = result.scalar_one_or_none()
    if not review:
        raise HTTPException(status_code=404, detail="التقييم غير موجود")

    if review.user_id != current_user.id:
        raise HTTPException(status_code=403, detail="لا يمكنك حذف هذا التقييم")

    store_id = review.store_id
    await db.delete(review)
    await db.flush()

    # Recalculate store rating
    store_result = await db.execute(select(Store).where(Store.id == store_id))
    store = store_result.scalar_one_or_none()
    if store:
        avg_result = await db.execute(
            select(func.avg(Review.rating), func.count(Review.id)).where(
                Review.store_id == store.id
            )
        )
        row = avg_result.one()
        avg_rating = float(row[0]) if row[0] else 0.0
        review_count = int(row[1]) if row[1] else 0
        store.rating = round(avg_rating, 1)
        store.rating_count = review_count

    return {"message": "تم حذف التقييم بنجاح"}


@router.get("/flagged")
async def get_flagged_reviews(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Get flagged reviews (admin only)."""
    if current_user.role != "admin":
        raise HTTPException(status_code=403, detail="للمسؤولين فقط")

    result = await db.execute(
        select(Review)
        .where(Review.is_flagged == True)
        .order_by(Review.created_at.desc())
    )
    reviews = result.scalars().all()

    data = []
    for r in reviews:
        user_result = await db.execute(select(User).where(User.id == r.user_id))
        user = user_result.scalar_one_or_none()
        data.append({
            "id": r.id,
            "user_id": r.user_id,
            "user_name": user.name if user else "مستخدم",
            "store_id": r.store_id,
            "order_id": r.order_id,
            "rating": r.rating,
            "comment": r.comment,
            "verified_purchase": r.verified_purchase,
            "flag_reason": r.flag_reason,
            "created_at": r.created_at.isoformat() if r.created_at else None,
        })

    return {"flagged_reviews": data, "total": len(data)}
