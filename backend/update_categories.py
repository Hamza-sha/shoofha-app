"""
Script to update categories in SQLite database to 20 categories.
Run: python update_categories.py
"""

import asyncio
import json
from app.core.database import async_session
from app.models.category import Category, SEED_CATEGORIES
from sqlalchemy import delete

async def main():
    async with async_session() as db:
        # Delete existing categories
        print("Clearing categories table...")
        await db.execute(delete(Category))
        
        # Add all 20 SEED_CATEGORIES
        print(f"Adding {len(SEED_CATEGORIES)} categories...")
        for cat_data in SEED_CATEGORIES:
            db.add(Category(**cat_data))
            
        await db.commit()
        print("[OK] Categories successfully updated to 20!")

if __name__ == "__main__":
    asyncio.run(main())
