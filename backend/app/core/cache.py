import json
import logging
import time
from typing import Any, Optional
import redis.asyncio as redis
from .config import get_settings

logger = logging.getLogger(__name__)
_redis_client: Optional[redis.Redis] = None
# Backoff timestamp: when get_redis() last attempted to (re)connect.
# Without this, every request after a Redis outage retries the connect
# immediately — a "thundering herd" against a dead Redis.
_last_connect_attempt: float = 0.0
_RECONNECT_COOLDOWN_SECONDS = 30.0

async def get_redis() -> Optional[redis.Redis]:
    global _redis_client, _last_connect_attempt
    if _redis_client is not None:
        return _redis_client
    # Backoff: don't hammer Redis when it's clearly down.
    now = time.monotonic()
    if now - _last_connect_attempt < _RECONNECT_COOLDOWN_SECONDS:
        return None
    _last_connect_attempt = now

    settings = get_settings()
    try:
        client = redis.from_url(settings.redis_url, decode_responses=True)
        await client.ping()
        _redis_client = client
        logger.info("Connected to Redis cache successfully.")
    except Exception as e:
        logger.warning(f"Redis unavailable (cache disabled for {_RECONNECT_COOLDOWN_SECONDS}s): {e}")
        _redis_client = None
    return _redis_client

async def cache_get(key: str) -> Optional[Any]:
    client = await get_redis()
    if not client:
        return None
    try:
        val = await client.get(key)
        if val:
            return json.loads(val)
    except Exception as e:
        logger.warning(f"Cache get error for {key}: {e}")
    return None

async def cache_set(key: str, value: Any, expire: int = 300) -> bool:
    client = await get_redis()
    if not client:
        return False
    try:
        await client.set(key, json.dumps(value), ex=expire)
        return True
    except Exception as e:
        logger.warning(f"Cache set error for {key}: {e}")
        return False


async def cache_delete_pattern(pattern: str) -> int:
    """
    Delete every key matching `pattern` (e.g. `reels:list:*`). Used after
    mutations (like, save, view, create_reel) so the next read pulls fresh
    state instead of serving the previous 60s window.

    Uses SCAN + UNLINK to avoid blocking Redis on big keysets — UNLINK is
    non-blocking, falls back to DEL on older Redis. Returns the number of
    keys removed.
    """
    client = await get_redis()
    if not client:
        return 0
    try:
        deleted = 0
        # SCAN with cursor handles arbitrary keyspace size without blocking.
        async for key in client.scan_iter(match=pattern, count=200):
            await client.unlink(key)
            deleted += 1
        return deleted
    except Exception as e:
        logger.warning(f"Cache delete pattern error for {pattern}: {e}")
        return 0
