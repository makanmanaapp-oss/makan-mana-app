# Algorithm 2 — Shadow Observability (Phase 2.5C)

## Signal
`getSuggestions.shadowComparison` (Cloud Logging, structured jsonPayload).

## Fields
`cohortId, rolloutVersion, scoringVersion, mode, shadowSuccess, shadowSkipped,
shadowSkippedReason, shadowErrorCode, shadowScoringLatencyMs, legacyLatencyMs,
totalLatencyDeltaMs, algorithm2TopScore, candidatePoolVersion, readOnly` +
metrics: `candidateCountLegacy, candidateCountAlgorithm2, candidateOverlapCount,
candidateOverlapRatio, top1Agreement, top3Overlap, top5Overlap, rankCorrelation,
legacyEmpty, algorithm2Empty, emptyResultDifference, safetyFilteredCountAlgorithm2`.

## Skip reasons
`no_reusable_candidate_pool | insufficient_candidate_count | missing_context |
cost_guard | timeout_budget | unsupported_legacy_response | shadow_disabled`.
Fallback/dummy pools → `unsupported_legacy_response` (not compared).

## Sampling / retention
- shadow runs ONLY for members whose decision is `percentage_shadow`
  (beta_shadow allow-list, or `ALGO2_ROLLOUT_SHADOW_PERCENT` > 0 — which is **0** by default).
- test cohort may be 100% sampled temporarily (as in the 2.5C smoke).
- normal shadow percentage = 0 → no public shadow traffic.
- Cloud Logging default retention; no unbounded per-candidate payload (only counts + hashes).

## Reading it (example)
```
gcloud logging read 'jsonPayload.message="getSuggestions.shadowComparison"' \
  --format="json(jsonPayload)"
```

## Aggregation for a 30-min window (future)
Group by `mode`, average `top1Agreement` (as %), `top5Overlap`, `rankCorrelation`,
`safetyFilteredCountAlgorithm2`, `totalLatencyDeltaMs`; count `shadowSkippedReason`.
No per-user breakdown (cohortId is anonymous and stable per user).

## Cost signal
`shadowScoringLatencyMs` and `totalLatencyDeltaMs` bound the added latency
(observed +2ms on device). `candidatePoolVersion` proves pool reuse (no extra fetch).
