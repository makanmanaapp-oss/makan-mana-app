# Algorithm 2 — Explainability (Phase 2.3)

Match score, up-to-3 positive reasons, and honest negative signals are generated **server-side**
from the normalized components (`scoringModel.ts` → `explain()`). Flutter renders only.

## Match score
- Bounded 0–100 (`round(score×100)`).
- Not shown when unavailable.
- Deterministic for the same (candidate, context).
- Never inflated by missing signals (unknown price/hours/rating stay neutral-or-lower).

## Positive reasons (top 3 by strength)
| Reason key | Emitted when | l10n |
|---|---|---|
| nearLocation | distance component ≥ 0.75 | ✓ |
| withinBudget | budget ≈ 1 and price known | ✓ |
| fitsMood | mood selected and moodFit ≥ 0.85 | ✓ |
| matchesFavourite | cuisine ∈ favourites | ✓ (new) |
| oftenAccepted | cuisine ∈ Food Memory top-accepted | ✓ (new) |
| highRating | rating-confidence ≥ 0.7 | ✓ |
| differentFromRecent | novel vs recent cuisines | ✓ (new) |
| openNow | availability confirmed (Supper) | ✓ |
| suitsFitGoal | fitGoal set and fitContext ≥ 0.9 (tag-based) | ✓ (new) |
| cheaperForBudget | overspend and cheap valid option | ✓ (new) |
| halalFriendly | halal-positive tokens present | ✓ |

## Negative signals (honest)
| Signal key | Meaning | l10n |
|---|---|---|
| price_estimated | price level unknown / estimated | ✓ (new) |
| hours_unverified | opening hours not in data | ✓ (new) |
| halal_status_unknown | halal not verified (user requires halal) | ✓ |
| allergy_data_unknown | user has allergies; data incomplete | ✓ |
| beyond_preferred_distance | farther than usual | ✓ (new) |
| similar_to_recent | recently eaten | ✓ (new) |

## Honesty rules
- No raw weights or technical component names shown to users.
- Unknown data → warning, never false certainty.
- No fabricated calories / macros / exact price / medical suitability.
- Device-proven: "Slightly beyond your usual distance" + "Allergy data is incomplete" rendered live.
