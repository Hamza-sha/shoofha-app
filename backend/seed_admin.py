import asyncio
import os
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.core.database import async_session, engine
from app.models.user import User
from app.core.security import hash_password
from app.core.config import get_settings

async def seed_admin():
    settings = get_settings()
    
    # Get admin credentials from environment or use defaults
    admin_email = os.getenv("ADMIN_EMAIL", "admin@shoofha.com")
    admin_password = os.getenv("ADMIN_PASSWORD", "ShoofhaAdmin2024!")
    admin_name = "System Admin"
    admin_phone = os.getenv("ADMIN_PHONE", "+962700000000")

    print(f"[*] Starting admin seeding for: {admin_email}")

    async with async_session() as db:
        # Check if admin already exists
        result = await db.execute(select(User).where(User.email == admin_email))
        existing_admin = result.scalar_one_or_none()

        if existing_admin:
            print(f"[!] Admin with email {admin_email} already exists. Updating role to admin.")
            existing_admin.role = "admin"
            await db.commit()
            print("[+] Role updated successfully.")
            return

        # Create new admin user
        new_admin = User(
            name=admin_name,
            email=admin_email,
            phone=admin_phone,
            password_hash=hash_password(admin_password),
            role="admin",
            is_verified=True
        )

        db.add(new_admin)
        try:
            await db.commit()
            print(f"[+] Admin account created successfully!")
            print(f"    Email: {admin_email}")
            print(f"    Password: (set in .env)")
        except Exception as e:
            await db.rollback()
            print(f"[-] Error seeding admin: {e}")

if __name__ == "__main__":
    asyncio.run(seed_admin())
