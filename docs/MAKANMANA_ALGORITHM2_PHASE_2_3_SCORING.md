# MakanMana Algorithm 2 — Phase 2.3 Unified Scoring

Status: owner/internal cohort ON, public legacy. App Check OFF. No public rollout.

## Architecture

One authoritative **backend** scoring pipeline. Flutter never computes scores.

```
request (Home AI Pick / Spin / Home Nearby / Explore)
   → buildRecCtxFromHydration()  → RecommendationUserContext (normalized, versioned)
   → [rankWithAlgorithm2 or getNearbyPlaces]
        → rankUnified():
             1. applySubFlags(ctx)          (granular rollback)
             2. applyHardSafety(...)         (BEFORE scoring)
             3. rankCandidatesV2(...)        (versioned weighted model)
        → session suppression / rotation / diversity   (AFTER scoring)
        → applyCanonicalOverlay(...)        (AFTER selection; presentation only)
```

Scoring version: `algo2_scoring_v1` (`SCORING_VERSION` in `scoringModel.ts`).
Context version: `recctx_v1` (`RECOMMENDATION_CONTEXT_VERSION`).

## Modules (pure, unit-tested)

| Module | Responsibility |
|---|---|
| `domain/algorithm2/recommendationContext.ts` | Normalize + validate + version the user context; `maskForLog` |
| `domain/algorithm2/safetyFilter.ts` | Hard safety BEFORE scoring (allergy/halal/closed/dup/suppression) |
| `domain/algorithm2/scoringModel.ts` | Versioned components + weights + mood profiles + penalties + explain |
| `domain/algorithm2/unifiedRanking.ts` | Orchestrate sub-flags → safety → score; diagnostics |
| `services/recommendationContextBuilder.ts` | Build recCtx from Firestore hydration (Home + Spin identical) |

## Consistency (Part K)

- **Home AI Pick** (getSuggestions preview) and **Spin** (getSuggestions spin) share the SAME
  function → SAME `SCORING_VERSION`.
- **Home Nearby** + **Explore** (getNearbyPlaces) use the SAME model (mood=null, proximity presentation).
- Public / non-cohort → legacy `scoreAndRank` unchanged.
- Client scoring: none (Flutter renders server `matchScore` / `matchReasonKeys` / `negativeSignals`).

## Safety (never weakened)

- Clear allergy conflict → **hard exclude** (was soft penalty).
- Explicit non-halal + user requires halal → **hard exclude** (was soft penalty).
- Unknown allergy/halal/hours/price → **honest warning**, never "safe"/"free"/"open".
- Closed → excluded from "available".
- Invalid coordinates → rejected at context level (`hasValidLocation=false`, null-island guard).
- No fabricated calories / prices / macros / medical claims.

## Determinism

`finalScore = Σ(component_i × weight_i × moodMult_i × rejectMult_i) + moodFit×w.mood − Σpenalty`,
each component ∈ [0,1], normalized by effective weight sum, penalties bounded, `matchScore = round(score×100)` ∈ [0,100].
Same (candidate, context) → same score.

## Rollback

- `ALGO2_SCORING_EMERGENCY_LEGACY=true` → forces legacy scoreAndRank (wins over unifiedScoring).
- `ALGO2_EMERGENCY_LEGACY=true` → forces all Algorithm 2 off.
- Clear `unifiedScoring` from `ALGO2_FLAGS` → legacy for cohort.
See `MAKANMANA_ALGORITHM2_SCORING_ROLLBACK.md`.
