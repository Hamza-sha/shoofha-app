from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import selectinload

from ...core.database import get_db
from ...core.security import get_current_user, get_optional_user
from ...core.rate_limit import rate_limit
from ...models.user import User
from ...models.store import Store, StoreFollow
from ...models.product import Product
from ...models.reel import Reel, ReelLike, ReelSave, ReelView, ReelProductTag
from ...models.flash_deal import ReelFlashDeal
from ...schemas.reel import ReelCreate, ReelResponse, ReelListResponse, ReelProductTagResponse, ReelProductTagCreate, ReelFlashDealResponse, ReelFlashDealCreate

router = APIRouter(prefix="/reels", tags=["الريلز"])


async def _reel_response(db: AsyncSession, reel: Reel, user_id: str | None = None) -> ReelResponse:
    # Use bulk builder for single reel to ensure consistency
    responses = await _build_reels_responses(db, [reel], user_id)
    return responses[0]


async def _build_reels_responses(db: AsyncSession, reels: list[Reel], user_id: str | None = None) -> list[ReelResponse]:
    if not reels:
        return []

    # 1. Bulk fetch stores
    store_ids = list(set([r.store_id for r in reels]))
    stores_result = await db.execute(select(Store.id, Store.name, Store.category).where(Store.id.in_(store_ids)))
    store_map = {row.id: {"name": row.name, "category": row.category} for row in stores_result.all()}

    # 2. Bulk fetch user likes and saves if user_id is provided
    user_likes = set()
    user_saves = set()
    if user_id:
        reel_ids = [r.id for r in reels]
        likes_result = await db.execute(
            select(ReelLike.reel_id).where(ReelLike.reel_id.in_(reel_ids), ReelLike.user_id == user_id)
        )
        user_likes = set(likes_result.scalars().all())

        saves_result = await db.execute(
            select(ReelSave.reel_id).where(ReelSave.reel_id.in_(reel_ids), ReelSave.user_id == user_id)
        )
        user_saves = set(saves_result.scalars().all())

    # 3. Bulk fetch product tags with their products
    reel_ids = [r.id for r in reels]
    tags_result = await db.execute(
        select(ReelProductTag)
        .options(selectinload(ReelProductTag.product))
        .where(ReelProductTag.reel_id.in_(reel_ids))
    )
    tags_list = tags_result.scalars().all()
    
    tags_map = {}
    for tag in tags_list:
        if tag.reel_id not in tags_map:
            tags_map[tag.reel_id] = []
        prod_name = tag.product.name if tag.product else ""
        prod_price = tag.product.price if tag.product else 0.0
        prod_disc = tag.product.discount_price if tag.product else None
        prod_img = tag.product.image_url if tag.product else None
        
        tags_map[tag.reel_id].append(ReelProductTagResponse(
            id=tag.id,
            product_id=tag.product_id,
            product_name=prod_name,
            product_price=prod_price,
            product_discount_price=prod_disc,
            product_image=prod_img,
            x=tag.x,
            y=tag.y,
            timestamp_seconds=tag.timestamp_seconds,
        ))

    # 4. Bulk fetch flash deals with their products
    deals_result = await db.execute(
        select(ReelFlashDeal)
        .options(selectinload(ReelFlashDeal.product))
        .where(ReelFlashDeal.reel_id.in_(reel_ids), ReelFlashDeal.is_active == True)
    )
    deals_list = deals_result.scalars().all()
    
    from datetime import datetime, timezone
    now = datetime.now(timezone.utc)
    
    deals_map = {}
    for deal in deals_list:
        if deal.end_time > now and deal.buyers_count < deal.max_buyers:
            remaining = (deal.end_time - now).total_seconds()
            original_price = deal.product.price if deal.product else 0.0
            prod_name = deal.product.name if deal.product else ""
            
            deals_map[deal.reel_id] = ReelFlashDealResponse(
                id=deal.id,
                product_id=deal.product_id,
                product_name=prod_name,
                original_price=original_price,
                flash_price=deal.flash_price,
                max_buyers=deal.max_buyers,
                buyers_count=deal.buyers_count,
                end_time=deal.end_time,
                seconds_remaining=max(0.0, remaining),
                is_active=deal.is_active
            )

    # 5. Build responses
    responses = []
    for r in reels:
        s_info = store_map.get(r.store_id, {"name": "", "category": ""})
        responses.append(ReelResponse(
            id=r.id, store_id=r.store_id, store_name=s_info["name"], store_category=s_info["category"],
            title=r.title, subtitle=r.subtitle, video_url=r.video_url, thumbnail_url=r.thumbnail_url,
            likes_count=r.likes_count, saves_count=r.saves_count, views_count=r.views_count,
            is_liked=(r.id in user_likes), is_saved=(r.id in user_saves), created_at=r.created_at,
            product_tags=tags_map.get(r.id, []),
            flash_deal=deals_map.get(r.id),
        ))
    
    return responses

from ...core.cache import cache_get, cache_set, cache_delete_pattern


async def _bust_reel_caches() -> None:
    """
    Wipe both `reels:list:*` and `reels:foryou:*` keys.
    Called ONLY when new reels are created or deleted.
    Likes, saves, and views should NOT bust the cache because the client
    handles them optimistically and 60s TTL is acceptable for global feeds.
    """
    await cache_delete_pattern("reels:list:*")
    await cache_delete_pattern("reels:foryou:*")

@router.get("", response_model=ReelListResponse)
async def list_reels(
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=50),
    category: str | None = None,
    store_id: str | None = None,
    search: str | None = Query(None, description="بحث بالنص في العنوان والمتجر"),
    following_only: bool = Query(False, description="عرض ريلز المتاجر المتابعة فقط"),
    current_user: User | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
):
    # `get_optional_user` returns None for guests instead of 403'ing — that's
    # what makes browsing reels work without an account. The previous
    # `get_current_user` dependency was rejecting every guest request silently.
    cache_key = f"reels:list:{page}:{per_page}:{category}:{store_id}:{search}:{following_only}:{current_user.id if current_user else 'guest'}"
    cached = await cache_get(cache_key)
    if cached:
        return cached

    query = select(Reel).where(Reel.is_active == True)

    if category:
        query = query.join(Store).where(Store.category == category)
    if store_id:
        # Per-store filter
        query = query.where(Reel.store_id == store_id)

    if search:
        search_q = f"%{search}%"
        query = query.join(Store, Reel.store_id == Store.id, isouter=True).where(
            Reel.title.ilike(search_q) | Reel.subtitle.ilike(search_q) | Store.name.ilike(search_q)
        )

    if following_only and current_user:
        # Only show reels from stores the user follows
        follow_subq = select(StoreFollow.store_id).where(StoreFollow.user_id == current_user.id)
        query = query.where(Reel.store_id.in_(follow_subq))

    count_q = select(func.count()).select_from(query.subquery())
    total = (await db.execute(count_q)).scalar() or 0

    query = query.order_by(Reel.created_at.desc()).offset((page - 1) * per_page).limit(per_page)
    result = await db.execute(query)
    reels = result.scalars().all()

    responses = await _build_reels_responses(db, reels, current_user.id if current_user else None)
    
    # Convert models to dict for caching
    resp_data = ReelListResponse(reels=responses, total=total, page=page, per_page=per_page)
    await cache_set(cache_key, resp_data.model_dump(mode='json'), expire=60)
    
    return resp_data


@router.get("/for-you", response_model=ReelListResponse)
async def for_you_reels(
    interests: str | None = Query(None, description="Comma-separated category slugs"),
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=50),
    db: AsyncSession = Depends(get_db),
):
    """Return reels prioritized by user interests (categories)."""
    
    cache_key = f"reels:foryou:{page}:{per_page}:{interests}"
    cached = await cache_get(cache_key)
    if cached:
        return cached

    query = select(Reel).where(Reel.is_active == True).join(Store)

    if interests:
        cats = [c.strip() for c in interests.split(",") if c.strip()]
        if cats:
            # Prioritize: interested categories first, then others
            from sqlalchemy import case
            priority = case(
                (Store.category.in_(cats), 0),
                else_=1,
            )
            # Engagement Score Algorithm: (Likes * 3) + (Saves * 5) + Views
            query = query.order_by(priority, Reel.engagement_score.desc(), Reel.created_at.desc())
        else:
            query = query.order_by(Reel.engagement_score.desc(), Reel.created_at.desc())
    else:
        # Order by precomputed engagement score
        query = query.order_by(Reel.engagement_score.desc(), Reel.created_at.desc())

    count_q = select(func.count()).select_from(query.subquery())
    total = (await db.execute(count_q)).scalar() or 0

    query = query.offset((page - 1) * per_page).limit(per_page)
    result = await db.execute(query)
    reels = result.scalars().all()

    # Pass None for user_id so ForYou cache is generic. 
    # The client resolves liked/saved status via its own local states.
    responses = await _build_reels_responses(db, reels, None)
    
    resp_data = ReelListResponse(reels=responses, total=total, page=page, per_page=per_page)
    await cache_set(cache_key, resp_data.model_dump(mode='json'), expire=60)
    
    return resp_data


@router.get("/trending", response_model=list[ReelResponse])
async def trending_reels(db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(Reel).where(Reel.is_active == True)
        .order_by(Reel.likes_count.desc()).limit(20)
    )
    reels = result.scalars().all()
    return await _build_reels_responses(db, reels)


@router.post("", response_model=ReelResponse, status_code=201)
async def create_reel(
    data: ReelCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    store_result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=400, detail="لازم يكون عندك متجر")

    reel = Reel(
        store_id=store.id,
        title=data.title,
        subtitle=data.subtitle,
        video_url=data.video_url,
    )
    db.add(reel)
    await db.flush()
    # New reel → wipe both feed caches so it surfaces in /reels and /for-you
    # immediately for everyone instead of after the 60s TTL.
    await _bust_reel_caches()
    return await _reel_response(db, reel, current_user.id)


@router.post(
    "/{reel_id}/like",
    # 60 like-toggles per minute is way more than any human needs and
    # caps bot inflation of the engagement-score ranking.
    dependencies=[Depends(rate_limit("reel_like", limit=60, window=60))],
)
async def toggle_like(
    reel_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Toggle like with race-safe semantics.

    Two concurrent requests from the same user used to both INSERT a
    ReelLike row (passing the get-then-decide check) and the count would
    end up off by 2. The UNIQUE(user_id, reel_id) constraint on ReelLike
    is now the source of truth — we attempt the insert and let the DB
    reject duplicates. On IntegrityError we treat the call as "already
    liked, no-op" and don't double-count.
    """
    reel_result = await db.execute(select(Reel).where(Reel.id == reel_id))
    reel = reel_result.scalar_one_or_none()
    if not reel:
        raise HTTPException(status_code=404, detail="الريل غير موجود")

    existing = await db.execute(
        select(ReelLike).where(ReelLike.reel_id == reel_id, ReelLike.user_id == current_user.id)
    )
    like = existing.scalar_one_or_none()

    if like:
        await db.delete(like)
        reel.likes_count = max(0, reel.likes_count - 1)
        reel.engagement_score = max(0, reel.engagement_score - 3)
        # ⚠️ We do NOT bust cache here. Client uses optimistic UI.
        return {"liked": False, "likes_count": reel.likes_count}

    try:
        db.add(ReelLike(user_id=current_user.id, reel_id=reel_id))
        reel.likes_count += 1
        reel.engagement_score += 3
        await db.flush()  # Force the INSERT now to surface IntegrityError here
    except IntegrityError:
        # Race lost — another request already inserted the like. Roll back
        # the count bump and report the existing state.
        await db.rollback()
        # Re-load the reel (rollback expired the session) for the response.
        reel_result = await db.execute(select(Reel).where(Reel.id == reel_id))
        reel = reel_result.scalar_one_or_none()
        return {"liked": True, "likes_count": reel.likes_count if reel else 0}

    # ⚠️ We do NOT bust cache here. Client uses optimistic UI.
    return {"liked": True, "likes_count": reel.likes_count}


@router.post(
    "/{reel_id}/save",
    dependencies=[Depends(rate_limit("reel_save", limit=60, window=60))],
)
async def toggle_save(
    reel_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Toggle save — same race-safe pattern as toggle_like."""
    reel_result = await db.execute(select(Reel).where(Reel.id == reel_id))
    reel = reel_result.scalar_one_or_none()
    if not reel:
        raise HTTPException(status_code=404, detail="الريل غير موجود")

    existing = await db.execute(
        select(ReelSave).where(ReelSave.reel_id == reel_id, ReelSave.user_id == current_user.id)
    )
    save = existing.scalar_one_or_none()

    if save:
        await db.delete(save)
        reel.saves_count = max(0, reel.saves_count - 1)
        reel.engagement_score = max(0, reel.engagement_score - 5)
        return {"saved": False, "saves_count": reel.saves_count}

    try:
        db.add(ReelSave(user_id=current_user.id, reel_id=reel_id))
        reel.saves_count += 1
        reel.engagement_score += 5
        await db.flush()
    except IntegrityError:
        await db.rollback()
        reel_result = await db.execute(select(Reel).where(Reel.id == reel_id))
        reel = reel_result.scalar_one_or_none()
        return {"saved": True, "saves_count": reel.saves_count if reel else 0}

    return {"saved": True, "saves_count": reel.saves_count}


@router.post(
    "/{reel_id}/view",
    # Views are unauthenticated → bucket is purely IP-based. 600/min/IP
    # = up to 10 views/sec per IP, which fits even a Reels auto-scroll.
    # Anything higher is almost certainly a bot pumping engagement.
    dependencies=[Depends(rate_limit("reel_view", limit=600, window=60))],
)
async def record_view(
    reel_id: str,
    watch_time: int = Query(0, description="مدة المشاهدة بالثواني"),
    is_completed: bool = Query(False, description="هل اكتملت المشاهدة"),
    current_user: User | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db)
):
    result = await db.execute(select(Reel).where(Reel.id == reel_id))
    reel = result.scalar_one_or_none()
    if not reel:
        raise HTTPException(status_code=404, detail="الريل غير موجود")
    
    reel.views_count += 1
    reel.engagement_score += 1
    if is_completed:
        reel.completions_count += 1

    # Record view logic
    view = ReelView(
        user_id=current_user.id if current_user else None,
        reel_id=reel_id,
        watch_time_seconds=watch_time
    )
    db.add(view)
    await db.commit()

    # ⚠️ We do NOT bust cache here. Engagement feeds update naturally via TTL.
    return {"views_count": reel.views_count, "completions_count": reel.completions_count}


@router.post(
    "/{reel_id}/click",
    dependencies=[Depends(rate_limit("reel_click", limit=300, window=60))],
)
async def record_tag_click(
    reel_id: str,
    db: AsyncSession = Depends(get_db)
):
    """Increments clicks count when a user clicks a product tag on the reel."""
    result = await db.execute(select(Reel).where(Reel.id == reel_id))
    reel = result.scalar_one_or_none()
    if not reel:
        raise HTTPException(status_code=404, detail="الريل غير موجود")
    
    reel.clicks_count += 1
    reel.engagement_score += 2  # High engagement weight for product tag clicks
    await db.commit()

    return {"clicks_count": reel.clicks_count}


@router.post("/{reel_id}/tags", response_model=ReelProductTagResponse, status_code=201)
async def add_reel_product_tag(
    reel_id: str,
    data: ReelProductTagCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # 1. Fetch store owned by user
    store_result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=400, detail="لازم يكون عندك متجر لإضافة وسوم")

    # 2. Fetch reel and verify it belongs to user's store
    reel_result = await db.execute(select(Reel).where(Reel.id == reel_id))
    reel = reel_result.scalar_one_or_none()
    if not reel:
        raise HTTPException(status_code=404, detail="الريل غير موجود")
    if reel.store_id != store.id:
        raise HTTPException(status_code=403, detail="لا تملك صلاحية تعديل هذا الريل")

    # 3. Verify product exists and belongs to user's store
    product_result = await db.execute(
        select(Product).where(Product.id == data.product_id, Product.store_id == store.id)
    )
    product = product_result.scalar_one_or_none()
    if not product:
        raise HTTPException(status_code=404, detail="المنتج غير موجود أو لا يخص متجرك")

    # 4. Create and add product tag
    tag = ReelProductTag(
        reel_id=reel_id,
        product_id=data.product_id,
        x=data.x,
        y=data.y,
        timestamp_seconds=data.timestamp_seconds,
    )
    db.add(tag)
    await db.flush()
    
    # Wipe feed cache so updated tags show up
    await _bust_reel_caches()

    return ReelProductTagResponse(
        id=tag.id,
        product_id=tag.product_id,
        product_name=product.name,
        product_price=product.price,
        product_discount_price=product.discount_price,
        product_image=product.image_url,
        x=tag.x,
        y=tag.y,
        timestamp_seconds=tag.timestamp_seconds,
    )


@router.delete("/tags/{tag_id}", status_code=204)
async def delete_reel_product_tag(
    tag_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # 1. Fetch store owned by user
    store_result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=400, detail="لازم يكون عندك متجر لحذف وسوم")

    # 2. Fetch tag with reel relation
    tag_result = await db.execute(
        select(ReelProductTag)
        .options(selectinload(ReelProductTag.reel))
        .where(ReelProductTag.id == tag_id)
    )
    tag = tag_result.scalar_one_or_none()
    if not tag:
        raise HTTPException(status_code=404, detail="الوسم غير موجود")

    # 3. Verify ownership via reel
    if not tag.reel or tag.reel.store_id != store.id:
        raise HTTPException(status_code=403, detail="لا تملك صلاحية حذف هذا الوسم")

    await db.delete(tag)
    await db.commit()
    
    # Wipe feed cache so deleted tags are updated
    await _bust_reel_caches()


@router.post("/{reel_id}/flash-deal", response_model=ReelFlashDealResponse, status_code=201)
async def create_reel_flash_deal(
    reel_id: str,
    data: ReelFlashDealCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # 1. Fetch store owned by user
    store_result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=400, detail="لازم يكون عندك متجر لإنشاء صفقات خاطفة")

    # 2. Fetch reel and verify it belongs to user's store
    reel_result = await db.execute(select(Reel).where(Reel.id == reel_id))
    reel = reel_result.scalar_one_or_none()
    if not reel:
        raise HTTPException(status_code=404, detail="الريل غير موجود")
    if reel.store_id != store.id:
        raise HTTPException(status_code=403, detail="لا تملك صلاحية إضافة صفقة لهذا الريل")

    # 3. Verify product exists and belongs to user's store
    product_result = await db.execute(
        select(Product).where(Product.id == data.product_id, Product.store_id == store.id)
    )
    product = product_result.scalar_one_or_none()
    if not product:
        raise HTTPException(status_code=404, detail="المنتج غير موجود أو لا يخص متجرك")

    # 4. Deactivate any existing active flash deals for this reel
    from sqlalchemy import update
    await db.execute(
        update(ReelFlashDeal)
        .where(ReelFlashDeal.reel_id == reel_id)
        .values(is_active=False)
    )

    # 5. Create new flash deal
    from datetime import datetime, timezone, timedelta
    end_time = datetime.now(timezone.utc) + timedelta(minutes=data.duration_minutes)

    deal = ReelFlashDeal(
        reel_id=reel_id,
        product_id=data.product_id,
        flash_price=data.flash_price,
        max_buyers=data.max_buyers,
        buyers_count=0,
        end_time=end_time,
        is_active=True,
    )
    db.add(deal)
    await db.flush()

    # Wipe feed cache so updated deals show up
    await _bust_reel_caches()

    return ReelFlashDealResponse(
        id=deal.id,
        product_id=deal.product_id,
        product_name=product.name,
        original_price=product.price,
        flash_price=deal.flash_price,
        max_buyers=deal.max_buyers,
        buyers_count=deal.buyers_count,
        end_time=deal.end_time,
        seconds_remaining=data.duration_minutes * 60.0,
        is_active=deal.is_active,
    )
