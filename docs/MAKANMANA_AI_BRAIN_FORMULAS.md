# AI Brain Formulas (Phase 2.4) — bounded and deterministic

Windows: behaviour events 30d, meals 60d. Decay: decayWeight = 0.5^(ageDays/halfLife) — events 14d, meals 30d (newer matters more).

## Confidence (saturation)
confidenceFrom(signals) = clamp01(1 - exp(-signals/22)) → 0→0, 1→~0.04, 5→~0.20, 20→~0.60, 50→~0.90. Per-dimension: cuisine = confidenceFrom(decayed meal signal + decayed accepts); distance = confidenceFrom(#accept-distances + opens); budget = confidenceFrom(#priced meals); timeSlot = confidenceFrom(#slots x 3).

## Cuisine (evidence-gated)
Per meal (decayed): s = base; rating>=4 → +0.6*decay; rating<=2 → -0.5*decay; wouldRepeat=true → +0.4*decay; wouldRepeat=false → -0.5*decay AND adds to avoided. Profile favourites add a WEAK +0.5 baseline (separate signal). normalizeCounts → top-10 in [0,1]. A top cuisine (>=0.6) is removed from avoided (no contradiction). Avoided needs repeated negative evidence.

## Distance
Decay-weighted avg of accept distances (0.75) + open-map distances (0.25); >=2 too_far rejects → x0.85; clamp [1, maxTravel]; EMA smooth vs old (0.6).

## Budget
Decay-weighted median priceLevel; >=2 too_expensive rejects → -1; clamp [0,4].

## Behaviour
acceptRate/rejectRate/skipRate over (accept+reject+skip). detailViewRate/openMapRate over all signals (weak intent). repeatTolerance = clamp(repeatedPlaces/distinct) - recently_ate*0.1, EMA. explorationLevel = clamp(distinctCuisines/8 + surpriseUse), EMA. healthyPreference/heavyFoodFrequency from tag hits (bounded, not diagnosis).

## Invariants
No single action → hard preference (saturation + smoothing). Old cannot dominate recent (decay). All fields clamped. brainVersion += 1 per compute. No production scoring weight is auto-tuned.
