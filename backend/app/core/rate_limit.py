"""
Lightweight rate limiter — Redis-backed with in-memory fallback.

Why custom instead of slowapi/fastapi-limiter:
  - Slowapi pulls in `limits` and depends on a Redis URL we already
    manage in `cache.py`. Reusing our cache layer keeps the dep tree
    smaller and the failure modes consistent.
  - Both fall back to in-memory only by accident (per-process counters);
    we make that fallback explicit and document it.

Algorithm: fixed-window counter per key. For most abuse-prevention
scenarios (login brute force, like spam) fixed-window is plenty.
Sliding-window is overkill at MVP scale.

Usage:
    from app.core.rate_limit import rate_limit
    @router.post("/like")
    async def like(
        ...,
        _: None = Depends(rate_limit("reel_like", limit=30, window=60)),
    ):
        ...

The dependency raises HTTPException 429 when the limit is exceeded.
"""

from __future__ import annotations

import time
import logging
from collections import defaultdict
from typing import Callable

from fastapi import Depends, HTTPException, Request, status

from .cache import get_redis
from .security import get_optional_user
from ..models.user import User

logger = logging.getLogger(__name__)

# In-memory fallback when Redis is unavailable. Dict of key → list of
# timestamps within the current window. Per-process — meaning a multi-worker
# deploy needs Redis to share state. That's documented at every call site.
_memory_buckets: dict[str, list[float]] = defaultdict(list)


def _identity(request: Request, current_user: User | None) -> str:
    """
    Bucket identity for rate-limit keys. Authenticated users are bucketed by
    user id (so a user behind a shared NAT isn't punished for someone else's
    abuse). Anonymous traffic falls back to client IP.
    """
    if current_user:
        return f"u:{current_user.id}"
    # X-Forwarded-For first (when behind a proxy), else direct client.
    fwd = request.headers.get("x-forwarded-for")
    if fwd:
        return f"ip:{fwd.split(',')[0].strip()}"
    return f"ip:{request.client.host if request.client else 'unknown'}"


async def _check_redis(key: str, limit: int, window: int) -> int | None:
    """
    Increment the counter in Redis and return the new count, or None if
    Redis is unavailable (caller falls back to in-memory).
    """
    client = await get_redis()
    if not client:
        return None
    try:
        async with client.pipeline(transaction=True) as pipe:
            pipe.incr(key)
            pipe.expire(key, window)
            count, _ = await pipe.execute()
        return int(count)
    except Exception as e:
        logger.warning(f"Rate limit Redis error on {key}: {e}")
        return None


def _check_memory(key: str, limit: int, window: int) -> int:
    """In-memory fallback. Returns the count after this hit."""
    now = time.time()
    cutoff = now - window
    bucket = _memory_buckets[key]
    # Drop timestamps outside the window
    bucket[:] = [t for t in bucket if t >= cutoff]
    bucket.append(now)
    return len(bucket)


def rate_limit(
    bucket: str,
    *,
    limit: int,
    window: int,
    detail: str = "تجاوزت الحد المسموح، حاول لاحقاً",
) -> Callable:
    """
    Build a FastAPI dependency that enforces `limit` requests per `window`
    seconds, scoped to the bucket name + caller identity (user id or IP).

    Args:
        bucket: prefix for the cache/memory key — e.g. "auth_login".
        limit: max requests per window.
        window: window length in seconds.
        detail: Arabic message returned with the 429.
    """
    async def _dependency(
        request: Request,
        current_user: User | None = Depends(get_optional_user),
    ) -> None:
        from .config import get_settings
        if get_settings().debug:
            return

        ident = _identity(request, current_user)
        key = f"rl:{bucket}:{ident}"

        count = await _check_redis(key, limit, window)
        if count is None:
            count = _check_memory(key, limit, window)

        if count > limit:
            # Surface a Retry-After header so well-behaved clients back off.
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail=detail,
                headers={"Retry-After": str(window)},
            )
    return _dependency
