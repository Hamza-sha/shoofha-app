from sqlalchemy.ext.asyncio import create_async_engine, async_sessionmaker, AsyncSession
from sqlalchemy.orm import DeclarativeBase
from sqlalchemy import event, text
from .config import get_settings

settings = get_settings()

_is_sqlite = settings.database_url.startswith("sqlite")

engine = create_async_engine(
    settings.database_url,
    echo=settings.debug,
    **({"connect_args": {"check_same_thread": False}} if _is_sqlite else {
        "pool_size": 20,
        "max_overflow": 10,
        "pool_pre_ping": True,    # Verify connections before use
        "pool_recycle": 3600,     # Recycle connections every hour
    }),
)


# Enable WAL mode for SQLite (allows concurrent reads + writes = faster)
if _is_sqlite:
    @event.listens_for(engine.sync_engine, "connect")
    def _sqlite_set_wal(dbapi_conn, connection_record):
        dbapi_conn.execute("PRAGMA journal_mode=WAL")
        dbapi_conn.execute("PRAGMA synchronous=NORMAL")
        dbapi_conn.execute("PRAGMA cache_size=-32000")   # 32MB cache
        dbapi_conn.execute("PRAGMA temp_store=MEMORY")


async_session = async_sessionmaker(
    engine,
    class_=AsyncSession,
    expire_on_commit=False,  # Avoids extra DB hit after commit
    autoflush=False,
)


class Base(DeclarativeBase):
    pass


async def get_db() -> AsyncSession:
    async with async_session() as session:
        try:
            yield session
            await session.commit()
        except Exception:
            await session.rollback()
            raise
        finally:
            await session.close()
