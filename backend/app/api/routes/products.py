from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func

from ...core.database import get_db
from ...core.security import get_current_user
from ...models.user import User
from ...models.store import Store
from ...models.product import Product
from ...schemas.product import ProductCreate, ProductUpdate, ProductResponse, ProductListResponse

router = APIRouter(prefix="/products", tags=["المنتجات"])


@router.get("", response_model=ProductListResponse)
async def list_products(
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
    category: str | None = None,
    subcategory: str | None = None,
    search: str | None = None,
    min_price: float | None = None,
    max_price: float | None = None,
    sort: str = "newest",  # newest, price_asc, price_desc
    store_id: str | None = None,
    db: AsyncSession = Depends(get_db),
):
    query = select(Product, Store.name).join(Store, Product.store_id == Store.id).where(Product.is_active == True)

    if category:
        query = query.where(Product.category == category)
    if subcategory:
        query = query.where(Product.subcategory == subcategory)
    if search:
        query = query.where(Product.name.ilike(f"%{search}%"))
    if min_price is not None:
        query = query.where(Product.price >= min_price)
    if max_price is not None:
        query = query.where(Product.price <= max_price)
    if store_id:
        query = query.where(Product.store_id == store_id)

    # Count
    count_q = select(func.count()).select_from(query.subquery())
    total = (await db.execute(count_q)).scalar() or 0

    # Sort
    if sort == "price_asc":
        query = query.order_by(Product.price.asc())
    elif sort == "price_desc":
        query = query.order_by(Product.price.desc())
    else:
        query = query.order_by(Product.created_at.desc())

    query = query.offset((page - 1) * per_page).limit(per_page)
    result = await db.execute(query)
    rows = result.all()

    responses = []
    for p, store_name in rows:
        responses.append(ProductResponse(
            id=p.id, store_id=p.store_id, name=p.name, description=p.description,
            price=p.price, discount_price=p.discount_price, category=p.category,
            subcategory=p.subcategory, image_url=p.image_url, stock=p.stock,
            views_count=p.views_count, store_name=store_name, created_at=p.created_at,
        ))

    return ProductListResponse(products=responses, total=total, page=page, per_page=per_page)


@router.get("/{product_id}", response_model=ProductResponse)
async def get_product(product_id: str, db: AsyncSession = Depends(get_db)):
    result = await db.execute(
        select(Product, Store.name)
        .join(Store, Product.store_id == Store.id)
        .where(Product.id == product_id)
    )
    row = result.first()
    if not row:
        raise HTTPException(status_code=404, detail="المنتج غير موجود")
    
    product, store_name = row
    product.views_count += 1
    await db.flush()

    return ProductResponse(
        id=product.id, store_id=product.store_id, name=product.name,
        description=product.description, price=product.price,
        discount_price=product.discount_price, category=product.category,
        subcategory=product.subcategory, image_url=product.image_url,
        stock=product.stock, views_count=product.views_count,
        store_name=store_name, created_at=product.created_at,
    )


@router.post("", response_model=ProductResponse, status_code=201)
async def create_product(
    data: ProductCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    store_result = await db.execute(select(Store).where(Store.owner_id == current_user.id))
    store = store_result.scalar_one_or_none()
    if not store:
        raise HTTPException(status_code=400, detail="لازم يكون عندك متجر أول")

    product = Product(
        store_id=store.id,
        name=data.name,
        description=data.description,
        price=data.price,
        discount_price=data.discount_price,
        category=data.category,
        subcategory=data.subcategory,
        stock=data.stock,
        image_url=data.image_url,
    )
    db.add(product)
    await db.flush()

    return ProductResponse(
        id=product.id, store_id=product.store_id, name=product.name,
        description=product.description, price=product.price,
        discount_price=product.discount_price, category=product.category,
        subcategory=product.subcategory, image_url=product.image_url,
        stock=product.stock, views_count=0, store_name=store.name,
        created_at=product.created_at,
    )


@router.put("/{product_id}", response_model=ProductResponse)
async def update_product(
    product_id: str,
    data: ProductUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(Product).where(Product.id == product_id))
    product = result.scalar_one_or_none()
    if not product:
        raise HTTPException(status_code=404, detail="المنتج غير موجود")

    store_result = await db.execute(select(Store).where(Store.id == product.store_id))
    store = store_result.scalar_one_or_none()
    if not store or store.owner_id != current_user.id:
        raise HTTPException(status_code=403, detail="ما عندك صلاحية")

    for field in ["name", "description", "price", "discount_price", "category", "subcategory", "stock", "image_url"]:
        val = getattr(data, field, None)
        if val is not None:
            setattr(product, field, val)

    return ProductResponse(
        id=product.id, store_id=product.store_id, name=product.name,
        description=product.description, price=product.price,
        discount_price=product.discount_price, category=product.category,
        subcategory=product.subcategory, image_url=product.image_url,
        stock=product.stock, views_count=product.views_count,
        store_name=store.name, created_at=product.created_at,
    )


@router.delete("/{product_id}", status_code=204)
async def delete_product(
    product_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(Product).where(Product.id == product_id))
    product = result.scalar_one_or_none()
    if not product:
        raise HTTPException(status_code=404, detail="المنتج غير موجود")

    store_result = await db.execute(select(Store).where(Store.id == product.store_id))
    store = store_result.scalar_one_or_none()
    if not store or store.owner_id != current_user.id:
        raise HTTPException(status_code=403, detail="ما عندك صلاحية")

    await db.delete(product)
