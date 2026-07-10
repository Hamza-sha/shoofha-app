from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, delete
from sqlalchemy.orm import selectinload

from ...core.database import get_db
from ...core.security import get_current_user
from ...models.user import User
from ...models.cart import CartItem
from ...models.product import Product
from ...models.store import Store
from ...schemas.cart import CartItemAdd, CartItemUpdate, CartItemResponse, CartResponse

router = APIRouter(prefix="/cart", tags=["السلة"])


@router.get("", response_model=CartResponse)
async def get_cart(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(CartItem, Product, Store)
        .join(Product, CartItem.product_id == Product.id)
        .join(Store, Product.store_id == Store.id)
        .where(CartItem.user_id == current_user.id)
    )
    rows = result.all()

    responses = []
    total = 0.0
    for item, product, store in rows:
        price = product.discount_price or product.price
        total += price * item.quantity

        responses.append(CartItemResponse(
            id=item.id,
            product_id=item.product_id,
            product_name=product.name,
            product_price=price,
            product_image=product.image_url,
            store_id=product.store_id,
            store_name=store.name,
            quantity=item.quantity,
        ))

    return CartResponse(items=responses, total=round(total, 2), items_count=len(responses))


@router.post("", response_model=CartItemResponse, status_code=201)
async def add_to_cart(
    data: CartItemAdd,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Check product exists
    prod_result = await db.execute(select(Product).where(Product.id == data.product_id))
    product = prod_result.scalar_one_or_none()
    if not product:
        raise HTTPException(status_code=404, detail="المنتج غير موجود")

    # Check if already in cart
    existing = await db.execute(
        select(CartItem).where(
            CartItem.user_id == current_user.id,
            CartItem.product_id == data.product_id,
        )
    )
    item = existing.scalar_one_or_none()

    requested_qty = data.quantity
    if item:
        requested_qty += item.quantity

    if requested_qty > product.stock:
        raise HTTPException(
            status_code=400,
            detail=f"الكمية المطلوبة تتجاوز المخزون المتوفر ({product.stock})"
        )

    if item:
        item.quantity += data.quantity
    else:
        item = CartItem(
            user_id=current_user.id,
            product_id=data.product_id,
            quantity=data.quantity,
        )
        db.add(item)
        await db.flush()

    store_result = await db.execute(select(Store).where(Store.id == product.store_id))
    store = store_result.scalar_one_or_none()

    return CartItemResponse(
        id=item.id,
        product_id=item.product_id,
        product_name=product.name,
        product_price=product.discount_price or product.price,
        product_image=product.image_url,
        store_id=product.store_id,
        store_name=store.name if store else None,
        quantity=item.quantity,
    )


@router.put("/{item_id}", response_model=CartItemResponse)
async def update_cart_item(
    item_id: str,
    data: CartItemUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(CartItem).where(CartItem.id == item_id, CartItem.user_id == current_user.id)
    )
    item = result.scalar_one_or_none()
    if not item:
        raise HTTPException(status_code=404, detail="العنصر غير موجود بالسلة")

    if data.quantity <= 0:
        await db.delete(item)
        return CartItemResponse(id=item.id, product_id=item.product_id, quantity=0)

    prod_result = await db.execute(select(Product).where(Product.id == item.product_id))
    product = prod_result.scalar_one_or_none()
    if not product:
        raise HTTPException(status_code=404, detail="المنتج المرتبط بالعنصر غير موجود")

    if data.quantity > product.stock:
        raise HTTPException(
            status_code=400,
            detail=f"الكمية المطلوبة تتجاوز المخزون المتوفر ({product.stock})"
        )

    item.quantity = data.quantity

    store_result = await db.execute(select(Store).where(Store.id == product.store_id)) if product else None
    store = store_result.scalar_one_or_none() if store_result else None

    return CartItemResponse(
        id=item.id,
        product_id=item.product_id,
        product_name=product.name if product else None,
        product_price=(product.discount_price or product.price) if product else None,
        product_image=product.image_url if product else None,
        store_id=product.store_id if product else None,
        store_name=store.name if store else None,
        quantity=item.quantity,
    )


@router.delete("/{item_id}", status_code=204)
async def remove_cart_item(
    item_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(CartItem).where(CartItem.id == item_id, CartItem.user_id == current_user.id)
    )
    item = result.scalar_one_or_none()
    if not item:
        raise HTTPException(status_code=404, detail="العنصر غير موجود بالسلة")
    await db.delete(item)


@router.delete("", status_code=204)
async def clear_cart(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await db.execute(
        delete(CartItem).where(CartItem.user_id == current_user.id)
    )
