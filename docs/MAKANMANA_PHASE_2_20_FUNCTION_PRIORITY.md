# Phase 2.20 — Function Enforcement Priority (plan only)

Enforcement is NOT enabled. This is the recommended order for a LATER staged rollout.

| Function | Auth | Mutation | Sensitivity | Cost | App Check status | Tier |
|---|---|---|---|---|---|---|
| `saveScanMeal` | yes | write | meal data | low | monitoring | **TIER 1** |
| `scanCalories` | yes | read (Vertex) | image→model | **high** | monitoring | **TIER 1** |
| `submitPlaceCorrection` | yes | write | correction | low | **wired (flag OFF)** | **TIER 1** |
| `nextSuggestion` | yes | write (lock) | reject/brain | med | monitoring | **TIER 1** |
| `recalculateUserBrain`/`resetUserBrain` | yes | write | AI Brain | med | monitoring | **TIER 1** |
| `redeemCoupon`/`createCoupon`/`refreshMyPlanStatus` | yes | write | subscription | med | monitoring | **TIER 1** |
| `adminReviewAction`/migration/`seedDefaultAlgoConfig` | admin | write | admin | — | monitoring | **TIER 1** |
| `getSuggestions` | yes | read | recommendation | med | monitoring | **TIER 2** |
| `getNearbyPlaces` | yes | read (provider) | recommendation | **high** | monitoring | **TIER 2** |
| `getWeeklyReport` | yes | read | Fit report | low | monitoring | **TIER 2** |
| `submitFeedback`/social read | yes | mixed | low | low | monitoring | **TIER 2/3** |
| health/metadata reads | maybe | read | low | low | monitoring | **TIER 3** |

**Tier 1** (mutation / privacy / cost / image-model / admin) enforce FIRST. **Tier 2** (auth'd
read-heavy: getSuggestions/getNearbyPlaces/Fit reports) next. **Tier 3** (low-risk) last.
Note: account-deletion functions do NOT exist yet (2.17A) → N/A.
