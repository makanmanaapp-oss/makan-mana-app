# Algorithm 2 — Signal Matrix (Phase 2.3)

Legend: **Scored** = affects ranking; **Safety** = hard filter; **Stored-not-scored** = present but not yet used with reliable evidence.

| Signal | Status | Where used |
|---|---|---|
| selectedMood | Scored | `moodFit` component + `MOOD_WEIGHT_MULTIPLIERS` |
| radiusMeters / location | Scored + Safety | `distanceScore`; invalid coords rejected in context |
| budgetMin / budgetMax | Scored | `budgetScore`, `budgetOverrunPenalty` |
| preferredPriceLevel | Scored | `budgetScore` allowed level |
| dietType(s) | Scored | `dietCompatibilityScore` |
| halalPreference | Scored + Safety | `halalConfidenceScore`; explicit non-halal → hard exclude |
| allergies | Safety | clear conflict → hard exclude; unknown → warning |
| allergySeverity | Scored (input) | normalized (mild/severe); conflict already hard-filtered |
| favouriteCuisines | Scored | `cuisinePreferenceScore` |
| cuisinesToTry | Scored | `cuisinePreferenceScore` (lower boost) |
| avoidedCuisines | Scored | `explicitAvoidPenalty` |
| spicyPreference | Scored | `moodFit` (Pedas) sensitivity |
| dislikedFoods | Scored | `dislikedFoodPenalty` |
| recentMeals / recentCuisines | Scored | `varietyScore`, `recentRepeatPenalty` |
| Food Memory (topAccepted) | Scored | `foodMemoryScore` |
| repeatTolerance | Scored | scales `varietyScore` + `recentRepeatPenalty` |
| explorationLevel | Scored | `explorationScore` |
| commonRejectReasons | Scored | `rejectReasonMultiplier` (too_far→distance, too_expensive→budget) |
| preferredDistanceKm | Scored | `distanceOverPreferencePenalty` |
| preferredPriceLevel | Scored | budget allowed level |
| fitGoal | Scored (when set) | `fitContextScore` (weight 0 when absent) |
| sportMood / trainingDay | Scored (when active) | `sportContextScore` (weight 0 when inactive) |
| calorieTarget / proteinTarget | Stored-not-scored | normalized; NOT turned into macro claims (no evidence) |
| averageMealSpend | Stored-not-scored | reserved; not scored without reliable wallet data |
| budgetLeftToday / budgetLeftWeek | Scored (when present) | `overspendState` → `spendingContextScore` |
| rating + userRatingCount | Scored | `ratingConfidenceScore`, `placeQualityScore` |
| isOpen / openingPeriods | Scored + Safety | `availabilityScore`; closed → hard exclude; unknown hours → penalty+warning |
| priceLevel | Scored | budget; unknown → neutral + `price_estimated` |

## Duplicate scoring formulas removed / superseded
- Legacy `scoreAndRank` (`scoringService.ts`) is retained ONLY for public + rollback; cohort uses `scoreCandidateV2`.
- Client-side `moodReasonKeys` remain as **display hints** only (merged with server `matchReasonKeys`); they do not compute the authoritative score.

## Honest limitations (PARTIAL scope)
- **Meal Wallet** (`averageMealSpend`, exact spend history): scored only when `budgetLeftToday/Week` present; otherwise neutral. No fake certainty.
- **Fit/Sport macros**: tag-based only; exact calories/protein never fabricated.
