# Virtual Try-On Provider Benchmark (Correction 3)

No provider/model is selected as the production photoreal try-on, and no "world-class photoreal"
claim is made, until it passes this documented benchmark. `LocalPreviewTryOnProvider` (2D
compositing) is a dev/preview/unsupported fallback only — never marketed as photoreal.

## Benchmark dataset
A fixed, versioned set covering: multiple body types and sizes; both genders; a range of skin
tones; **Arabic-market clothing and modest clothing** (abaya, hijab, long/loose cuts, layered
looks); tops/bottoms/dresses/outerwear; plain and busy backgrounds; good and mediocre input photos.
Documented, held constant across provider evaluations.

## Pass criteria (each measured + thresholded, documented per candidate)
| Dimension | What we check |
|---|---|
| Identity preservation | same person recognizable; body identity not swapped |
| Face preservation | face unchanged / not distorted or replaced |
| Body-shape preservation | user's proportions retained, not idealized to a mannequin |
| Garment-detail preservation | pattern, logo, neckline, sleeve, length faithful |
| Modest-clothing fidelity | coverage and drape of modest garments correct (market-critical) |
| Latency | p50/p95 generation time within UX budget |
| Cost | cost per generation at expected volume |
| Failure rate | % of generations rejected/broken on the dataset |
| Privacy & retention | provider's data handling: no training on user images, deletion honored, region |

## Selection procedure
1. Candidate implements `IVirtualTryOnProvider`.
2. Run the benchmark; record every metric above.
3. Approve only if identity/face/body/garment/modest fidelity all pass AND latency/cost/failure
   are within budget AND privacy terms are acceptable.
4. Wire it as `ProductionPhotorealTryOnProvider` behind the existing contract (no client change).
5. Until then, production serves `LocalPreviewTryOnProvider` output labeled honestly ("معاينة تقريبية"),
   and the try-on UI never claims a photograph.

## Honesty rule
`source` never reports `ai_inference` for 2D compositing. Photoreal language is gated on a passed
benchmark, recorded in this file with the candidate name, date, and metrics.
