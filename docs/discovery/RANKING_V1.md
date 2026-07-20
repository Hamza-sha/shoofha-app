# RANKING_V1 — transparent rule-based scoring + deterministic diversity (SD1)

**This is not AI and not machine learning.** Every term is a documented heuristic;
every weight lives in configuration (`Feed:Weights:*`, env `Feed__Weights__*`).
Code: `Infrastructure/Feed/FeedScorer.cs`, `FeedDiversityReranker.cs`, `FeedOptions.cs`.

## Pipeline position
candidates → merge/dedup → **eligibility gate (mandatory, never overridden by
score)** → scorer → diversity reranker → page slice.

## Candidate sources (independent, config-toggled: `Feed:Sources:{key}:Enabled|Weight`)
| Key | Returns | Reason codes |
|---|---|---|
| `following` | recent reels/products of followed stores | `FOLLOWING`, `NEW_FROM_FOLLOWED_STORE` (<48 h) |
| `fresh` | newest content in `Feed:FreshWindowDays` (14) | `FRESH` |
| `trending` | Redis time-window velocity (TRENDING_VELOCITY_V1: unique-actor-capped weighted engagement, 1h→24h cascade), falling back to static DB counters (likes×3+views) when Redis is cold/down | `TRENDING` |
| `nearby` | stores + reels within `Feed:NearbyRadiusKm` (25) of client location | `NEARBY_STORE`, `TRENDING_NEARBY` |
| `category_affinity` | content in the account's top categories (saved 3 / ordered 2 / followed 1, normalized) | `POPULAR_IN_CATEGORY`, `BASED_ON_SAVED_CATEGORY` |
| `store_affinity` | recent content of stores the account bought/saved/carted from | `RECENTLY_ACTIVE_STORE` |
| `commerce_intent` | in-stock products in cart/saved categories, minus already owned | `BASED_ON_CART` |
| `exploration` | seeded random sample of unrelated approved stores (+1 reel each) | `EXPLORE_NEW_STORE` |

Merge keeps ONE entry per `(item_type, id)`: highest `base_score × source_weight`;
ties resolve by source specificity (following > commerce_intent > store_affinity >
nearby > category_affinity > trending > fresh > exploration), then ordinal id.

## Eligibility gate (hard, before scoring)
Removed regardless of score: missing/deleted entities · inactive stores ·
non-`approved` stores · inactive products · out-of-stock products · reels without
video · items the ACTIVE account hid/reported · ALL content of a store the account
hid/reported. `not_interested` is NOT a gate (scoring penalty below). No block
entity exists in the schema yet; when one lands it plugs in here. Authorization
(account membership) is enforced before the pipeline by `[RequireAccountContext]`.

## Score formula (deterministic; weights = defaults)
```
score = 1.0·base_score·source_weight          (source-local rank, 0..1)
      + 1.2·2^(−age_hours / 48)               (freshness half-life, Feed:FreshnessHalfLifeHours)
      + 0.8·min(1, log10(1+likes·3+views)/4)  (log-compressed engagement)
      + 1.5·store_affinity                    (followed 1.0 / interacted 0.6 / else 0)
      + 1.0·category_affinity                 (account's normalized category weight, 0..1)
      + 0.6·location                          (1 − dist/radius; store cards with coords only)
      + 0.9·intent                            (product in a cart/saved category → 1)
      − 2.0·negative                          (not_interested: exact item 1.0, its store 0.7)
      + 0.05·jitter                           (deterministic per (session_seed, item) — tie-breaking)
```
Ties after scoring break by ordinal item key ⇒ full determinism for
(data, account, seed). Verified by `Ranking_is_deterministic_for_same_seed_and_data`.

## Diversity reranker (deterministic greedy; limits = `Feed:Diversity:*` defaults)
Over the score-ordered list, emit the best item that satisfies, within a rolling
window of **10**: ≤ **2** per store · ≤ **3** per creator account · ≤ **4** per
category · ≤ **3** consecutive items of one content type · **never two same-store
items back-to-back**. Exploration guarantee: ≥ 1 `exploration` item per
⌈1/`ExplorationPercent`⌉ = 10 positions when candidates exist (controlled
opportunity for new/small stores). **Relaxation:** if nothing satisfies, first try
items that at least avoid same-store adjacency, then emit the top item — diversity
reorders, it never drops eligible content (only reachable when a single store's
items are all that remain). No ads surface exists yet; a promotion-domination cap
slots in here when one does.

## Reason codes
The winning candidate's reason code ships to the client verbatim (`reason_code`)
next to `candidate_source` — transparent "why am I seeing this", never a raw score.
