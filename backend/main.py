"""
Shoofha Backend — FastAPI Entry Point
=====================================
Run: uvicorn main:app --reload --port 8000
Docs: http://localhost:8000/docs
"""

from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.staticfiles import StaticFiles

from app.core.config import get_settings
from app.core.database import engine, Base
from app.core.firebase_admin import init_firebase

# Import all models so they register with Base.metadata
from app.models import *  # noqa: F401, F403

from app.api.routes import (
    admin,
    auth,
    users,
    stores,
    products,
    categories,
    reels,
    cart,
    orders,
    messages,
    upload,
    coupons,
    complaints,
    reviews,
    live_stream,
)

settings = get_settings()


async def _seed_data():
    """Seed categories and admin account if they don't exist."""
    from sqlalchemy import select
    from app.core.database import async_session
    from app.models.category import Category, SEED_CATEGORIES
    from app.models.user import User
    from app.core.security import hash_password

    async with async_session() as db:
        # Seed categories
        result = await db.execute(select(Category).limit(1))
        if not result.scalar_one_or_none():
            for cat_data in SEED_CATEGORIES:
                db.add(Category(**cat_data))
            await db.commit()
            print("[OK] Categories seeded")

        # Seed admin from config (never hardcode credentials)
        result = await db.execute(select(User).where(User.email == settings.admin_email))
        if not result.scalar_one_or_none():
            admin_user = User(
                phone=settings.admin_phone,
                name="Admin",
                email=settings.admin_email,
                password_hash=hash_password(settings.admin_password),
                role="admin",
                is_verified=True,
            )
            db.add(admin_user)
            await db.commit()
            print("[OK] Admin account seeded")
        else:
            print("[OK] Admin user exists")


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Startup: create tables
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    print("[OK] Database tables created")
    await _seed_data()
    # Initialize Firebase Admin SDK for FCM notifications
    init_firebase()
    yield
    # Shutdown
    await engine.dispose()
    print("[BYE] Shutdown complete")


app = FastAPI(
    title="Shoofha API",
    description="باك إند تطبيق شوفها — منصة تجارة اجتماعية",
    version="1.0.0",
    lifespan=lifespan,
)

# GZip compression for all responses > 1KB
app.add_middleware(GZipMiddleware, minimum_size=1000)

# CORS
origins = settings.allowed_origins.split(",")
app.add_middleware(
    CORSMiddleware,
    allow_origins=origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Static files (uploads)
app.mount("/uploads", StaticFiles(directory=settings.upload_dir), name="uploads")

# Register routers
app.include_router(admin.router, prefix="/api/v1")
app.include_router(auth.router, prefix="/api/v1")
app.include_router(users.router, prefix="/api/v1")
app.include_router(stores.router, prefix="/api/v1")
app.include_router(products.router, prefix="/api/v1")
app.include_router(categories.router, prefix="/api/v1")
app.include_router(reels.router, prefix="/api/v1")
app.include_router(cart.router, prefix="/api/v1")
app.include_router(orders.router, prefix="/api/v1")
# Stripe webhook lives under /api/v1/payments/webhook — separate from
# orders.router so it never inherits auth dependencies (Stripe can't
# pass a bearer token).
app.include_router(orders.webhook_router, prefix="/api/v1")
app.include_router(messages.router, prefix="/api/v1")
app.include_router(upload.router, prefix="/api/v1")
app.include_router(coupons.router, prefix="/api/v1")
app.include_router(complaints.router, prefix="/api/v1")
app.include_router(reviews.router, prefix="/api/v1")
app.include_router(live_stream.router, prefix="/api/v1")


@app.get("/")
async def root():
    return {
        "app": "Shoofha API",
        "version": "1.0.0",
        "docs": "/docs",
        "status": "running",
    }


@app.get("/health")
async def health():
    return {"status": "ok"}
