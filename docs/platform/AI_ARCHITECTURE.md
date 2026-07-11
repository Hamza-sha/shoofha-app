# AI Architecture (Fitting Room + Room Styling) — corrected

Status: DESIGN ONLY. No AI code is written until multi-account B1+B2 pass. This doc
integrates the 8 approved corrections. Sibling docs: AI_OWNERSHIP_MATRIX, AI_MEASUREMENT_MODES,
AI_PRODUCT_READINESS, AI_ROOM_COMPATIBILITY, AI_MEDIA_LIFECYCLE, AI_TRYON_BENCHMARK.

## Division of labor
- **.NET** = orchestration, contracts, persistence, catalog matching, caching, job lifecycle,
  authorization (User- vs Account-scoped), storage handoff. Owns every endpoint Flutter calls.
- **Python/FastAPI** = the actual vision/ML (pose/measurement estimation, image analysis,
  embeddings). **Must be built — the `ai` router does not exist today.**
- **R2** media (private-by-default) · **Hangfire** async inference jobs · **Redis** cached
  results + job state · **SignalR/FCM** "result ready".

## Correction 6 — no silent fake AI fallback (source-of-truth labeling)
Every AI response carries an explicit `source`:
`ai_inference | calibrated_estimation | basic_rule_estimation | unavailable`.
The current behavior (a failed Python call silently returns a hardcoded ladder/vector while
looking AI-generated) is **removed**. Flutter renders the matching state:
- `ai_inference` → "توصية مدعومة بتحليل صورتك"
- `calibrated_estimation` → "توصية دقيقة بناءً على قياساتك"
- `basic_rule_estimation` → "توصية تقريبية بناءً على بياناتك"
- `unavailable` → "تعذرت المعالجة الذكية حالياً" (no fake confidence, offer retry)

Response envelope (all AI endpoints):
```
{ "source": "ai_inference", "confidence": 0.0-1.0 | null,
  "confidence_band": "low|medium|high",
  "data_sources": ["front_photo","height","weight","size_chart"],
  "limitations": ["single uncalibrated image → proportions approximate"],
  "result": { ... }, "job_id": "..."? }
```

## Correction 3 — try-on provider abstraction
```
IVirtualTryOnProvider
  Task<TryOnResult> GenerateAsync(TryOnRequest req, CancellationToken ct);
  TryOnProviderCapabilities Capabilities { get; }   // photoreal? layering? maxGarments
Implementations:
  ProductionPhotorealTryOnProvider   // GPU inference / 3rd-party — added ONLY after benchmark pass
  LocalPreviewTryOnProvider          // 2D compositing — dev fallback / fast preview / unsupported fallback
  ParametricAvatarFallbackProvider   // avatar → existing silhouette painter (last resort)
```
Selection is config-driven; the production contract is provider-independent. `LocalPreviewTryOnProvider`
is **never** labeled photoreal (`source` stays honest; UI shows "معاينة تقريبية"). No provider is
called "world-class photoreal" until it passes AI_TRYON_BENCHMARK.

## Correction 8 — one async job model
`AiJob` states: `queued → validating → processing → ready | failed | cancelled | expired`.
API behavior: idempotency key (dedupes retries), `progress_stage` (named stage, NOT a fake %),
`retryable` flag, `safe_failure_code`, `created_at`, `expires_at`, result retrieval, cancel where
possible, FCM/SignalR notify on ready. Flutter never blocks on long inference — it shows the stage,
lets the user leave, and surfaces the result when ready. Progress % is shown ONLY when the backend
truly knows it; otherwise a staged indeterminate state.

## Proposed entities (added in later AI checkpoints, NOT B1)
- **User-scoped:** `BodyProfile`, `MeasurementProfile`, `BodyPhoto`, `PoseAnalysis`, `ConsentRecord`.
- **Account-scoped:** `TryOnSession`, `SavedLook`, `OutfitCollection`, `RoomStyleProject`, `RoomStyleRecommendation`.
- **Product-scoped:** `ProductAiReadiness` (+ garment attributes).
- **Shared:** `AiJob`, `MediaAsset` (purpose-tagged — see AI_MEDIA_LIFECYCLE).
Exact fields + access rules in the sibling docs.

## Proposed API surface (later checkpoints)
```
# Media (AI Checkpoint 1)
POST   /api/v1/media/upload            (multipart; purpose; User- or Account-scoped)
DELETE /api/v1/media/{id}
# Body (Checkpoint 2, User-scoped, account header ignored)
GET/PUT /api/v1/me/body-profile
POST    /api/v1/me/body-photo          (quick|calibrated)
DELETE  /api/v1/me/body-photo/{id}     (cascades derived artifacts)
POST    /api/v1/me/consent
# Size (Checkpoint 3)
POST   /api/v1/ai/size-recommendation  (source-labeled, ranges, confidence)
GET    /api/v1/products/{id}/ai-readiness
# Try-on (Checkpoint 4, async)
POST   /api/v1/ai/tryon                (returns job_id)
GET    /api/v1/ai/jobs/{jobId}
# Room styling (Checkpoint 5, Account-scoped)
POST   /api/v1/room-projects
POST   /api/v1/room-projects/{id}/analyze  (async)
GET    /api/v1/room-projects/{id}/recommendations
```

## Roadmap gating
AI work begins only after B1 (accounts) + B2 (IAccountContext) pass, because media upload and
every AI resource must resolve User- vs Account-scope through validated context. AI checkpoints
1→5 as listed in the prompt; each commits and stops for approval.
