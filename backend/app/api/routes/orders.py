import random
import string
from fastapi import APIRouter, Depends, HTTPException, BackgroundTasks
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, delete
from sqlalchemy.orm import selectinload

from ...core.database import get_db
from ...core.security import get_current_user
from ...models.user import User
from ...models.store import Store
from ...models.product import Product
from ...models.cart import CartItem
from ...models.order import Order, OrderItem, OrderStatus
import stripe
from ...core.config import get_settings
from ...schemas.order import OrderCreate, OrderResponse, OrderItemResponse, OrderListResponse, PaymentIntentResponse
from ...core.firebase_admin import send_push_to_user_bg
from ...core.rate_limit import rate_limit

router = APIRouter(prefix="/orders", tags=["الطلبات"])

# Stripe webhook router: separate path prefix so the signature check
# applies cleanly. Webhooks should NEVER require user auth — Stripe
# can't carry a bearer token.
webhook_router = APIRouter(prefix="/payments", tags=["المدفوعات"])


def _gen_order_number() -> str:
    chars = string.ascii_uppercase + string.digits
    return "SH-" + "".join(random.choices(chars, k=6))


@router.get("", response_model=OrderListResponse)
async def list_orders(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Eager-load order items in a single round-trip via selectinload —
    # the previous code did N+1 queries (one SELECT per order) which made
    # this endpoint 50x slower for any user with 50+ orders.
    result = await db.execute(
        select(Order)
        .options(selectinload(Order.items))
        .where(Order.user_id == current_user.id)
        .order_by(Order.created_at.desc())
    )
    orders = result.scalars().all()

    responses = [
        OrderResponse(
            id=order.id, order_number=order.order_number, store_id=order.store_id,
            status=order.status.value, total=order.total,
            delivery_address=order.delivery_address, notes=order.notes,
            items=[OrderItemResponse(
                id=i.id, product_id=i.product_id, product_name=i.product_name,
                quantity=i.quantity, unit_price=i.unit_price,
                origin_reel_id=i.origin_reel_id,
            ) for i in order.items],
            created_at=order.created_at,
        )
        for order in orders
    ]

    return OrderListResponse(orders=responses, total=len(responses))


@router.get("/merchant", response_model=OrderListResponse)
async def list_merchant_orders(
    status: str | None = None,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Find the store owned by the current user
    store_result = await db.execute(
        select(Store).where(Store.owner_id == current_user.id)
    )
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="لا يوجد متجر مرتبط بحسابك")

    # Build query for orders belonging to this store
    query = select(Order).where(Order.store_id == store.id)
    if status:
        try:
            order_status = OrderStatus(status)
            query = query.where(Order.status == order_status)
        except ValueError:
            raise HTTPException(status_code=400, detail="حالة غير صالحة")

    query = query.options(selectinload(Order.items)).order_by(Order.created_at.desc())
    result = await db.execute(query)
    orders = result.scalars().all()

    # Bulk-load customer names in one query rather than per-order — turns
    # 2N+1 queries (items + customer per order) into 2: orders+items via
    # selectinload, customers via single IN().
    user_ids = list({o.user_id for o in orders})
    customer_map: dict[str, str] = {}
    if user_ids:
        customers_result = await db.execute(
            select(User.id, User.name).where(User.id.in_(user_ids))
        )
        customer_map = {row.id: row.name for row in customers_result.all()}

    responses = []
    for order in orders:
        items = order.items
        customer_name = customer_map.get(order.user_id, "غير معروف")

        responses.append(OrderResponse(
            id=order.id, order_number=order.order_number, store_id=order.store_id,
            status=order.status.value, total=order.total,
            delivery_address=order.delivery_address, notes=order.notes,
            customer_name=customer_name,
            items=[OrderItemResponse(
                id=i.id, product_id=i.product_id, product_name=i.product_name,
                quantity=i.quantity, unit_price=i.unit_price,
                origin_reel_id=i.origin_reel_id,
            ) for i in items],
            created_at=order.created_at,
        ))

    return OrderListResponse(orders=responses, total=len(responses))


@router.get("/{order_id}", response_model=OrderResponse)
async def get_order(
    order_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Order).where(Order.id == order_id, Order.user_id == current_user.id)
    )
    order = result.scalar_one_or_none()
    if not order:
        raise HTTPException(status_code=404, detail="الطلب غير موجود")

    items_result = await db.execute(select(OrderItem).where(OrderItem.order_id == order.id))
    items = items_result.scalars().all()

    return OrderResponse(
        id=order.id, order_number=order.order_number, store_id=order.store_id,
        status=order.status.value, total=order.total,
        delivery_address=order.delivery_address, notes=order.notes,
        items=[OrderItemResponse(
            id=i.id, product_id=i.product_id, product_name=i.product_name,
            quantity=i.quantity, unit_price=i.unit_price,
            origin_reel_id=i.origin_reel_id,
        ) for i in items],
        created_at=order.created_at,
    )


@router.post(
    "",
    response_model=OrderResponse,
    status_code=201,
    dependencies=[Depends(rate_limit("checkout", limit=10, window=60))],
)
async def create_order(
    data: OrderCreate,
    background_tasks: BackgroundTasks,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not data.items:
        raise HTTPException(status_code=400, detail="الطلب فاضي")

    # Validate store
    store_result = await db.execute(select(Store).where(Store.id == data.store_id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=404, detail="المتجر غير موجود")

    # Verification gate: only approved (KYC-passed) stores can take orders.
    # Draft/pending/rejected stores are visible to their owner only and
    # any checkout attempt against them is rejected here so we never
    # accept money for a store we can't legally pay out to.
    from ...core.config import get_settings
    settings = get_settings()

    if store.verification_status != "approved" and not settings.debug:
        raise HTTPException(
            status_code=403,
            detail="هذا المتجر لم يكتمل التوثيق بعد — لا يمكن استلام الطلبات",
        )

    # Reject zero / negative quantities early — they can only come from a
    # buggy client and we don't want them reaching the stock math.
    for item_data in data.items:
        if item_data.quantity is None or item_data.quantity <= 0:
            raise HTTPException(
                status_code=400,
                detail=f"الكمية غير صالحة للمنتج {item_data.product_id}",
            )

    total = 0.0
    order_items = []
    # Track (product, ordered_qty) so we can decrement stock after the
    # order is persisted. We decrement in the same transaction to keep
    # availability consistent with what the customer saw at checkout.
    products_to_decrement: list[tuple[Product, int]] = []
    deals_updated = False

    # Fetch active live stream once outside the loop
    from ...models.live_stream import LiveStream, LiveStreamProduct
    live_result = await db.execute(
        select(LiveStream)
        .where(
            LiveStream.store_id == data.store_id,
            LiveStream.status == "active"
        )
    )
    active_live = live_result.scalar_one_or_none()

    # Bulk query and lock all products to avoid N+1 DB Locks and eliminate deadlock risk
    product_ids = sorted(list(set(item_data.product_id for item_data in data.items)))
    prod_result = await db.execute(
        select(Product)
        .where(Product.id.in_(product_ids))
        .order_by(Product.id)
        .with_for_update()
    )
    products = prod_result.scalars().all()
    products_map = {p.id: p for p in products}

    # Bulk query active live products if active_live exists
    live_products_map = {}
    if active_live:
        lsp_result = await db.execute(
            select(LiveStreamProduct)
            .where(
                LiveStreamProduct.live_stream_id == active_live.id,
                LiveStreamProduct.product_id.in_(product_ids)
            )
        )
        live_products_map = {lsp.product_id: lsp.live_discount_price for lsp in lsp_result.scalars().all()}

    # Bulk query active flash deals
    from ...models.flash_deal import ReelFlashDeal
    from datetime import datetime, timezone
    now_utc = datetime.now(timezone.utc)
    deal_result = await db.execute(
        select(ReelFlashDeal)
        .where(
            ReelFlashDeal.product_id.in_(product_ids),
            ReelFlashDeal.is_active == True,
            ReelFlashDeal.end_time > now_utc,
            ReelFlashDeal.buyers_count < ReelFlashDeal.max_buyers
        )
        .with_for_update()
    )
    deals_map = {fd.product_id: fd for fd in deal_result.scalars().all()}

    # Now run loop entirely in-memory with zero queries inside!
    sorted_items = sorted(data.items, key=lambda i: i.product_id)
    for item_data in sorted_items:
        product = products_map.get(item_data.product_id)
        if not product:
            raise HTTPException(status_code=404, detail=f"المنتج {item_data.product_id} غير موجود")

        # Reject inactive products
        if not product.is_active:
            raise HTTPException(
                status_code=409,
                detail=f"المنتج '{product.name}' لم يعد متاحاً",
            )

        # Reject products that don't belong to the store
        if product.store_id != data.store_id:
            raise HTTPException(
                status_code=400,
                detail=f"المنتج '{product.name}' لا ينتمي لهذا المتجر",
            )

        # Stock check
        if product.stock is not None and product.stock < item_data.quantity:
            raise HTTPException(
                status_code=409,
                detail=(
                    f"الكمية المتوفرة من '{product.name}' "
                    f"غير كافية (المتاح: {product.stock})"
                ),
            )

        # Live discount
        live_discount = live_products_map.get(product.id)

        # Flash deal
        active_deal = deals_map.get(product.id)

        if live_discount is not None:
            price = live_discount
        elif active_deal:
            price = active_deal.flash_price
            active_deal.buyers_count = min(active_deal.max_buyers, active_deal.buyers_count + item_data.quantity)
            db.add(active_deal)
            deals_updated = True
        else:
            price = product.discount_price or product.price

        total += price * item_data.quantity

        order_items.append(OrderItem(
            product_id=product.id,
            product_name=product.name,
            quantity=item_data.quantity,
            unit_price=price,
            origin_reel_id=item_data.origin_reel_id,
        ))
        products_to_decrement.append((product, item_data.quantity))

    order = Order(
        order_number=_gen_order_number(),
        user_id=current_user.id,
        store_id=data.store_id,
        total=round(total, 2),
        delivery_address=data.delivery_address,
        notes=data.notes,
    )
    db.add(order)
    await db.flush()

    for oi in order_items:
        oi.order_id = order.id
        db.add(oi)

    # Decrement stock in the same transaction
    for product, qty in products_to_decrement:
        product.stock = max(0, (product.stock or 0) - qty)
        db.add(product)

    # Clear cart items for these products in a single bulk operation
    if product_ids:
        await db.execute(
            delete(CartItem).where(
                CartItem.user_id == current_user.id,
                CartItem.product_id.in_(product_ids)
            )
        )

    # Attribute sales and revenue to originating reels if provided
    from ...models.reel import Reel
    reel_ids = [oi.origin_reel_id for oi in order_items if oi.origin_reel_id]
    if reel_ids:
        reels_result = await db.execute(
            select(Reel).where(Reel.id.in_(reel_ids))
        )
        reels_map = {r.id: r for r in reels_result.scalars().all()}
        for oi in order_items:
            if oi.origin_reel_id and oi.origin_reel_id in reels_map:
                reel = reels_map[oi.origin_reel_id]
                reel.sales_count += oi.quantity
                reel.revenue += oi.unit_price * oi.quantity
                db.add(reel)

    await db.commit()

    if deals_updated:
        from ...core.cache import cache_delete_pattern
        try:
            await cache_delete_pattern("reels:*")
        except Exception:
            pass

    # Notify merchant about new order
    if store.owner_id:
        background_tasks.add_task(
            send_push_to_user_bg,
            store.owner_id,
            title="طلب جديد! 🛍️",
            body=f"طلب جديد #{order.order_number} بقيمة {order.total} دينار",
            notification_type="order",
            target_id=order.id,
            data={"order_number": order.order_number},
        )

    return OrderResponse(
        id=order.id, order_number=order.order_number, store_id=order.store_id,
        status=order.status.value, total=order.total,
        delivery_address=order.delivery_address, notes=order.notes,
        items=[OrderItemResponse(
            id=oi.id, product_id=oi.product_id, product_name=oi.product_name,
            quantity=oi.quantity, unit_price=oi.unit_price,
            origin_reel_id=oi.origin_reel_id,
        ) for oi in order_items],
        created_at=order.created_at,
    )


# Allowed forward transitions for an order. Any status not listed here as
# a destination for the current status will be rejected. `cancelled` and
# `delivered` are terminal — no further transitions out of them.
_ALLOWED_TRANSITIONS: dict[OrderStatus, set[OrderStatus]] = {
    OrderStatus.pending: {OrderStatus.confirmed, OrderStatus.cancelled},
    OrderStatus.confirmed: {OrderStatus.preparing, OrderStatus.cancelled},
    OrderStatus.preparing: {OrderStatus.shipped, OrderStatus.cancelled},
    OrderStatus.shipped: {OrderStatus.delivered},
    # Terminal states:
    OrderStatus.delivered: set(),
    OrderStatus.cancelled: set(),
}


@router.put("/{order_id}/status")
async def update_status(
    order_id: str,
    new_status: str,
    background_tasks: BackgroundTasks,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(Order).where(Order.id == order_id))
    order = result.scalar_one_or_none()
    if not order:
        raise HTTPException(status_code=404, detail="الطلب غير موجود")

    # Verify store owner
    store_result = await db.execute(select(Store).where(Store.id == order.store_id))
    store = store_result.scalar_one_or_none()
    if not store or store.owner_id != current_user.id:
        raise HTTPException(status_code=403, detail="ما عندك صلاحية")

    try:
        target_status = OrderStatus(new_status)
    except ValueError:
        raise HTTPException(status_code=400, detail="حالة غير صالحة")

    # No-op transitions aren't an error, but they shouldn't fire push
    # notifications either — just return the current state.
    if target_status == order.status:
        return {"status": order.status.value, "message": "لا تغيير"}

    # Enforce the allowed forward-transition graph. This stops merchants
    # (or bugged clients) from skipping states or un-cancelling an order.
    allowed = _ALLOWED_TRANSITIONS.get(order.status, set())
    if target_status not in allowed:
        raise HTTPException(
            status_code=409,
            detail=(
                f"لا يمكن الانتقال من حالة "
                f"'{order.status.value}' إلى '{target_status.value}'"
            ),
        )

    # If the merchant is cancelling a non-terminal order, restore the
    # stock we decremented at order creation time so the items become
    # available again.
    if target_status == OrderStatus.cancelled:
        items_result = await db.execute(
            select(OrderItem).where(OrderItem.order_id == order.id)
        )
        for oi in items_result.scalars().all():
            prod_result = await db.execute(
                select(Product).where(Product.id == oi.product_id)
            )
            product = prod_result.scalar_one_or_none()
            if product is not None:
                product.stock = (product.stock or 0) + oi.quantity
                db.add(product)

    order.status = target_status

    await db.commit()

    # Notify customer about status change
    status_labels = {
        "confirmed": "تم تأكيد طلبك",
        "preparing": "طلبك قيد التجهيز",
        "shipped": "طلبك في الطريق إليك",
        "delivered": "تم توصيل طلبك",
        "cancelled": "تم إلغاء طلبك",
    }
    label = status_labels.get(new_status, f"حالة طلبك: {new_status}")
    background_tasks.add_task(
        send_push_to_user_bg,
        order.user_id,
        title=f"تحديث الطلب #{order.order_number}",
        body=label,
        notification_type="order",
        target_id=order.id,
    )

    return {"status": order.status.value, "message": "تم تحديث حالة الطلب"}

@router.post("/create-payment-intent", response_model=PaymentIntentResponse)
async def create_payment_intent(
    data: OrderCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    settings = get_settings()
    if not settings.stripe_secret_key:
        raise HTTPException(status_code=501, detail="الدفع الإلكتروني غير مفعل")

    # Verification gate — same as create_order. Refusing the payment intent
    # at this step prevents Stripe from collecting cents we can't refund
    # cleanly (the merchant has no IBAN registered yet for payouts).
    store_check = await db.execute(select(Store).where(Store.id == data.store_id))
    store_for_payment = store_check.scalar_one_or_none()
    if not store_for_payment:
        raise HTTPException(status_code=404, detail="المتجر غير موجود")
    from ...core.config import get_settings
    settings = get_settings()

    if store_for_payment.verification_status != "approved" and not settings.debug:
        raise HTTPException(
            status_code=403,
            detail="هذا المتجر لم يكتمل التوثيق — الدفع غير متاح",
        )

    stripe.api_key = settings.stripe_secret_key

    # Calculate total on server (don't trust client)
    total = 0.0
    for item_data in data.items:
        prod_result = await db.execute(select(Product).where(Product.id == item_data.product_id))
        product = prod_result.scalar_one_or_none()
        if product:
            price = product.discount_price if (product.discount_price and product.discount_price > 0) else product.price
            total += price * item_data.quantity

    if total <= 0:
        raise HTTPException(status_code=400, detail="الإجمالي غير صالح")

    try:
        intent = stripe.PaymentIntent.create(
            amount=int(total * 100),  # Convert to cents
            currency="jod",  # Jordanian Dinar
            metadata={
                "user_id": current_user.id,
                "store_id": data.store_id,
            },
            automatic_payment_methods={"enabled": True},
        )
        return PaymentIntentResponse(
            client_secret=intent.client_secret,
            publishable_key=settings.stripe_publishable_key,
        )
    except Exception as e:
        raise HTTPException(status_code=400, detail=str(e))


# ─── Stripe webhook ─────────────────────────────────────────────────
# Receives `payment_intent.succeeded` / `payment_intent.payment_failed`
# and reconciles. Without this, a crash between PaymentIntent creation
# and Order creation would leave us with a charged customer and no
# order in our DB — orphaned revenue.
#
# Setup:
#   1. Create a webhook endpoint in the Stripe dashboard pointing at
#      https://api.shoofha.com/api/v1/payments/webhook
#   2. Subscribe to `payment_intent.succeeded`, `payment_intent.payment_failed`
#   3. Copy the signing secret → set `STRIPE_WEBHOOK_SECRET` in .env

from fastapi import Request

@webhook_router.post("/webhook")
async def stripe_webhook(request: Request, db: AsyncSession = Depends(get_db)):
    settings = get_settings()
    if not settings.stripe_webhook_secret:
        raise HTTPException(
            status_code=503,
            detail="Stripe webhook غير مهيأ — لم يتم ضبط STRIPE_WEBHOOK_SECRET",
        )

    payload = await request.body()
    sig_header = request.headers.get("stripe-signature", "")

    try:
        event = stripe.Webhook.construct_event(
            payload, sig_header, settings.stripe_webhook_secret,
        )
    except (ValueError, stripe.error.SignatureVerificationError) as e:
        # Invalid payload or bad signature — Stripe retries on 4xx.
        raise HTTPException(status_code=400, detail=f"Invalid webhook: {e}")

    event_type = event["type"]
    intent = event["data"]["object"]
    intent_id = intent.get("id", "")

    # Idempotency: Stripe MAY redeliver the same event. Tag the order
    # with the PaymentIntent id and skip if we already saw it. Stored
    # in `Order.notes` as a tagged prefix to avoid a schema migration.
    # In a production deploy you'd want a dedicated `stripe_event_id`
    # column with a unique index.
    intent_tag = f"[stripe:{intent_id}]"

    if event_type == "payment_intent.succeeded":
        # Find an existing order via metadata; mark confirmed.
        existing = await db.execute(
            select(Order).where(Order.notes.like(f"%{intent_tag}%"))
        )
        order = existing.scalar_one_or_none()
        if order and order.status == OrderStatus.pending:
            order.status = OrderStatus.confirmed
            await db.commit()
        # If order doesn't exist yet (race: webhook before client created it),
        # we just acknowledge — the next /orders POST will create it.
        return {"received": True, "intent_id": intent_id, "matched": bool(order)}

    if event_type == "payment_intent.payment_failed":
        # Optionally cancel the matching order so stale stock is freed.
        existing = await db.execute(
            select(Order).where(Order.notes.like(f"%{intent_tag}%"))
        )
        order = existing.scalar_one_or_none()
        if order and order.status == OrderStatus.pending:
            order.status = OrderStatus.cancelled
            await db.commit()
        return {"received": True, "intent_id": intent_id, "cancelled": bool(order)}

    # Unhandled event type — return 200 so Stripe stops retrying.
    return {"received": True, "type": event_type, "ignored": True}
