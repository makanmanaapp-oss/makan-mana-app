# Algorithm 2 — Shadow Execution (Phase 2.5C)

Production-safe shadow comparison: a `percentage_shadow` user receives the **legacy
response unchanged**, while Algorithm 2 is scored **in memory** over the same
already-fetched candidate pool and only **aggregate metrics** are logged.

## Where it runs
[getSuggestions.ts](../functions/src/callable/getSuggestions.ts) — after the legacy
`ranked` list is computed and before the preview/spin branches. Gated on
`rollout.shadowEnabled && !forceLegacy`. Covers preview and spin paths (single call site).

## The engine
[shadowComparison.ts](../functions/src/domain/algorithm2/shadowComparison.ts) —
`runAlgorithm2ShadowComparison()`. Its ONLY computation is `rankUnified()` (pure,
no I/O: hard safety → V2 scoring `algo2_scoring_v1`) + pure metric math. It never
imports or calls any provider / quota / session / brain / Food Memory / canonical service.

## Inputs (all already available to the legacy request)
- `candidatePool` = `candidatesSource` (legacy pool already fetched)
- `legacyRankedIds` = legacy `ranked` place IDs
- `recCtx` = normalized RecommendationUserContext (already built)
- `subFlags` = `scoringSubFlags(true)` (full Algorithm 2)
- `candidatePoolVersion` = `algorithmVersion` (places_v1)

## Outputs
`success | skipped | skipReason | errorCode | algorithm2RankedCandidateIdsHashed |
algorithm2TopScore | scoringVersion | scoringLatencyMs | totalLatencyDeltaMs | metrics`.

## Execution mode
`Algorithm2ExecutionMode = live | shadow_read_only | test`. Shadow uses
`shadow_read_only` → `permissionsForMode` returns ALL write permissions `false`;
`assertShadowAllows` / `guardedWrite` THROW on any forbidden op (runtime guard, not
just discipline). The shadow code path never calls `guardedWrite` for a write —
structurally no mutation is reachable.

## Failure isolation
The entire shadow block is wrapped in try/catch in the callable AND the engine
catches internally. Any shadow error/timeout → legacy response returned unchanged.

## Live proof (device, non-owner beta_shadow)
`shadowSuccess=true, scoringVersion=algo2_scoring_v1, candidateCountLegacy=17 ==
candidateCountAlgorithm2=17 (pool reused, places_v1), top1Agreement=false,
top5Overlap=4, rankCorrelation=0.5735, safetyFilteredCountAlgorithm2=3,
shadowScoringLatencyMs=3, totalLatencyDeltaMs=2, readOnly=true`. Visible output legacy.
