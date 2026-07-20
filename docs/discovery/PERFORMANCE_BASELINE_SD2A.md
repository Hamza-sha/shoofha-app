# PERFORMANCE_BASELINE_SD2A — feed baseline (2026-07-19)

**This is the SD1/SD2A baseline.** There is no "old feed" to compare against —
before SD1 no feed endpoint existed. All numbers: local Docker stack
(PostgreSQL 16 + Redis + commerce-api on one dev laptop), dev dataset
(5 approved stores, 12 reels, 6 products + smoke users). Client = local Python
over HTTP (wall-clock incl. loopback). Reproduce with
`scratchpad/sd2a_bench.py` equivalents.

## Latency (GET /api/v1/feed, limit 15 unless noted)
| Scenario | n | conc | p50 | p95 | p99 | max | err | avg size |
|---|---|---|---|---|---|---|---|---|
| Cold first page, personalized account (follow+save+events) | 30 | 1 | 63 ms | 103 ms | 112 ms | 112 ms | 0 | 9.1 KB |
| Cold first page, cold-start account (no signals) | 30 | 1 | 50 ms | 68 ms | 123 ms | 123 ms | 0 | 8.9 KB |
| Warm next page (assembly-cache hit, limit 5) | 30 | 1 | 16 ms | 32 ms | 35 ms | 35 ms | 0 | 3.2 KB |
| Concurrent 10 workers × 100 fresh sessions | 100 | 10 | 121 ms | 153 ms | 158 ms | 158 ms | 76× **429** | 9.1 KB |
| Redis DOWN (fallback), after fail-fast fix `73b0e35` | 8 | 1 | 82 ms | — | — | 155 ms | 0 | 9.1 KB |

Notes:
- The 76 "errors" under concurrency are **HTTP 429 from the global rate
  limiter** (100 req/min per partition; all local traffic shares one IP
  partition because the JWT carries no Name claim). Latency percentiles are
  from the successful requests. This is the limiter working as configured, not
  a feed defect — but the partition key deserves review (known risk).
- Redis-down before the fix averaged ~12,000 ms/request (connection-retry
  blocking in the shared RedisCacheService); after `73b0e35` it fails fast to
  a cache miss. Feed correctness was never affected (200s, DB-fallback
  ordering).

## Server-side (FeedRequestLogs across the whole run, n=138)
avg duration **46 ms**, max 374 ms (first cold assembly after boot), assembly
**cache-hit rate 24 %** (bench skews cold — every fresh session is a
deliberate miss), avg candidates **41** → eligible **22** → returned **13**.

## Per-source candidate counts (dev dataset)
Cold-start account: `following:0, fresh:18, trending:12, nearby:0,
category_affinity:0, store_affinity:0, commerce_intent:0, exploration:17`
(trending drops to velocity-backed counts once Redis buckets have signals).
Personalized account: `following:3, fresh:18, trending:12, nearby:0,
category_affinity:3, …` — affinity sources activate with account signals.
nearby stays 0 without request lat/lng AND store coordinates (dev data has none).

## Not measured
Per-request DB query counts (needs EF Core command instrumentation — SD2B
candidate) and device-side render metrics (V2058 not connected; the
`perf_metric` pipeline for them is live).
