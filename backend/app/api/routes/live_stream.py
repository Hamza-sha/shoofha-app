import uuid
from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, update
from sqlalchemy.orm import selectinload

from ...core.database import get_db
from ...core.security import get_current_user
from ...models.user import User
from ...models.store import Store
from ...models.product import Product
from ...models.live_stream import LiveStream, LiveStreamProduct
from ...schemas.live_stream import LiveStreamCreate, LiveStreamResponse, LiveStreamProductResponse

router = APIRouter(prefix="/live", tags=["البث المباشر"])


@router.post("/start", response_model=LiveStreamResponse, status_code=201)
async def start_live_stream(
    data: LiveStreamCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # 1. Fetch store owned by user
    store_result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=400, detail="لازم يكون عندك متجر لبدء بث مباشر")

    from ...core.config import get_settings
    settings = get_settings()

    if store.verification_status != "approved" and not settings.debug:
        raise HTTPException(
            status_code=403,
            detail="هذا المتجر لم يكتمل التوثيق بعد — لا يمكن بدء بث مباشر",
        )

    # 2. End any existing active streams for this store to keep it clean
    await db.execute(
        update(LiveStream)
        .where(LiveStream.store_id == store.id, LiveStream.status == "active")
        .values(status="ended", ended_at=datetime.now(timezone.utc))
    )

    # 3. Create live stream
    agora_channel = f"live_{store.id}_{uuid.uuid4().hex[:8]}"
    stream = LiveStream(
        store_id=store.id,
        title=data.title,
        status="active",
        agora_channel=agora_channel,
        started_at=datetime.now(timezone.utc),
    )
    db.add(stream)
    await db.flush()

    # 4. Associate products
    products_response = []
    for item in data.products:
        prod_result = await db.execute(
            select(Product).where(Product.id == item.product_id, Product.store_id == store.id)
        )
        product = prod_result.scalar_one_or_none()
        if not product:
            raise HTTPException(
                status_code=404,
                detail=f"المنتج {item.product_id} غير موجود أو لا يخص متجرك"
            )

        lsp = LiveStreamProduct(
            live_stream_id=stream.id,
            product_id=product.id,
            live_discount_price=item.live_discount_price,
        )
        db.add(lsp)
        await db.flush()

        products_response.append(
            LiveStreamProductResponse(
                id=lsp.id,
                product_id=product.id,
                product_name=product.name,
                original_price=product.price,
                live_discount_price=lsp.live_discount_price,
                image_url=product.image_url,
            )
        )

    await db.commit()

    return LiveStreamResponse(
        id=stream.id,
        store_id=store.id,
        store_name=store.name,
        title=stream.title,
        status=stream.status,
        agora_channel=stream.agora_channel,
        created_at=stream.created_at,
        started_at=stream.started_at,
        ended_at=stream.ended_at,
        products=products_response,
    )


@router.post("/end/{stream_id}", response_model=LiveStreamResponse)
async def end_live_stream(
    stream_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # 1. Fetch store owned by user
    store_result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=400, detail="لا تملك متجراً لإلغاء البث")

    # 2. Fetch stream
    stream_result = await db.execute(
        select(LiveStream)
        .options(selectinload(LiveStream.products).selectinload(LiveStreamProduct.product))
        .where(LiveStream.id == stream_id)
    )
    stream = stream_result.scalar_one_or_none()
    if not stream:
        raise HTTPException(status_code=404, detail="البث غير موجود")

    if stream.store_id != store.id:
        raise HTTPException(status_code=403, detail="لا تملك صلاحية إنهاء هذا البث")

    # 3. Update status
    stream.status = "ended"
    stream.ended_at = datetime.now(timezone.utc)
    db.add(stream)
    await db.commit()

    products_response = [
        LiveStreamProductResponse(
            id=lsp.id,
            product_id=lsp.product.id,
            product_name=lsp.product.name,
            original_price=lsp.product.price,
            live_discount_price=lsp.live_discount_price,
            image_url=lsp.product.image_url,
        ) for lsp in stream.products
    ]

    return LiveStreamResponse(
        id=stream.id,
        store_id=store.id,
        store_name=store.name,
        title=stream.title,
        status=stream.status,
        agora_channel=stream.agora_channel,
        created_at=stream.created_at,
        started_at=stream.started_at,
        ended_at=stream.ended_at,
        products=products_response,
    )


@router.get("/active", response_model=list[LiveStreamResponse])
async def list_active_streams(
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(LiveStream)
        .options(
            selectinload(LiveStream.store),
            selectinload(LiveStream.products).selectinload(LiveStreamProduct.product)
        )
        .where(LiveStream.status == "active")
        .order_by(LiveStream.started_at.desc())
    )
    streams = result.scalars().all()

    responses = []
    for stream in streams:
        products_response = [
            LiveStreamProductResponse(
                id=lsp.id,
                product_id=lsp.product.id,
                product_name=lsp.product.name,
                original_price=lsp.product.price,
                live_discount_price=lsp.live_discount_price,
                image_url=lsp.product.image_url,
            ) for lsp in stream.products
        ]
        responses.append(
            LiveStreamResponse(
                id=stream.id,
                store_id=stream.store_id,
                store_name=stream.store.name if stream.store else "",
                title=stream.title,
                status=stream.status,
                agora_channel=stream.agora_channel,
                created_at=stream.created_at,
                started_at=stream.started_at,
                ended_at=stream.ended_at,
                products=products_response,
            )
        )

    return responses


@router.get("/{stream_id}", response_model=LiveStreamResponse)
async def get_live_stream_details(
    stream_id: str,
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(LiveStream)
        .options(
            selectinload(LiveStream.store),
            selectinload(LiveStream.products).selectinload(LiveStreamProduct.product)
        )
        .where(LiveStream.id == stream_id)
    )
    stream = result.scalar_one_or_none()
    if not stream:
        raise HTTPException(status_code=404, detail="البث غير موجود")

    products_response = [
        LiveStreamProductResponse(
            id=lsp.id,
            product_id=lsp.product.id,
            product_name=lsp.product.name,
            original_price=lsp.product.price,
            live_discount_price=lsp.live_discount_price,
            image_url=lsp.product.image_url,
        ) for lsp in stream.products
    ]

    return LiveStreamResponse(
        id=stream.id,
        store_id=stream.store_id,
        store_name=stream.store.name if stream.store else "",
        title=stream.title,
        status=stream.status,
        agora_channel=stream.agora_channel,
        created_at=stream.created_at,
        started_at=stream.started_at,
        ended_at=stream.ended_at,
        products=products_response,
    )
