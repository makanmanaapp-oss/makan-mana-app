# Phase 2.9 — Plus-Tier Plan Gating (Read-Only Audit)

Read-only. No code/deploy/account/subscription/claims/rollout change.

## Authoritative plan source
- **Client**: `Entitlement` object + `PlanTier` enum + `_featureRequired` map
  ([entitlement.dart](../lib/core/entitlement/entitlement.dart),
  [plan_tier.dart](../lib/core/entitlement/plan_tier.dart)). Docstring: access
  "should go through this object, not scattered `plan == 'plus'`". SINGLE source.
- **PlanTier**: `{free(0), plus(1), pro(2)}`, `rank=index`, `atLeast(req)=rank>=req.rank`,
  `parse('plus'|'pro'|else→free)`.
- **Backend**: plan-string checks — `spinLimitForPlan(plan)` (usageService.ts),
  `plan !== "pro"` gate (getWeeklyReport.ts:32, scanCalories.ts:41).
- No conflicting/duplicate authoritative definition found (backend reads the same
  `users/{uid}.plan` string; client parses it via PlanTier).

## Plan entitlement summary
- **FREE**: base moods (pedas/jimat/lapar/surprise), Spin 3/day, basic Food Memory,
  basic History, basic Favorites, base recommendation.
- **PLUS** = FREE **plus**: `unlimitedSpin`, lifestyle moods {cafe, hujan, supper,
  highRating, nearby}, `allSpinThemes`, `advancedFilter`, `favoritesFull`, `historyFull`.
- **PRO** = PLUS **plus**: `mealPlan`, `aiFoodCoach`, `weeklyFoodReport`, `calorieScan`,
  `moodHealthy`, `moodDietGoal` (Diet Goal), `fitCoach`, `sportMood`, `fitMonitor`,
  `foodMemoryAdvanced`, `groupDecisionFull`.
- **PRO TRIAL / COUPON TRIAL**: `users/{uid}.plan="pro"` + `planStatus`/expiry;
  resolves to full Pro until expiry, then `refreshMyPlanStatus`/`expireCouponTrials`
  downgrade → free. (mYGira "Pro Trial" passed backend `plan==="pro"` in 2.7.)

## Plus feature matrix (implemented)
| Feature | Class |
|---|---|
| Home AI Pick | NOT_GATED (Algo2 = ROLLOUT_DEPENDENT) |
| Explore (base) | NOT_GATED |
| expanded pool / pagination | ROLLOUT_DEPENDENT (owner/beta), NOT plan-gated |
| Spin | FREE (all plans) |
| Spin quota | FREE=3/day · **PLUS=unlimited** · PRO=unlimited |
| stored alternatives | NOT_GATED (Algo2 rollout-dependent) |
| Food Memory (basic) | FREE · advanced=PRO (`foodMemoryAdvanced`) |
| AI Brain learning | NOT_GATED |
| Meal Plan | **PRO** |
| AI Food Coach | **PRO** |
| Weekly Report | **PRO** (backend `plan!=="pro"` enforced) |
| Calorie Scan | **PRO** (backend `plan!=="pro"` enforced) |
| Diet Goal | **PRO** (`moodDietGoal`) |
| Fit Coach | **PRO** |
| Sport Mood | **PRO** |
| Fit Monitor | **PRO** |
| History (basic) | FREE · full=**PLUS** (`historyFull`) |
| Favorites | FREE · full=**PLUS** (`favoritesFull`) |
| Meal Wallet | NOT_GATED (Profile-accessible); budget signals evidence-gated/trusted-only (2.3A) |
| Advanced filter | **PLUS** (`advancedFilter`) |
| Spin themes | base · all=**PLUS** (`allSpinThemes`) |

## Quotas / limits
- Spin: `spinLimitForPlan(plan) = free ? 3 : -1` → Plus & Pro **unlimited**. No
  Plus-specific finite quota anywhere. No Plus refresh/alternative/scan cap distinct
  from Pro (Plus simply does not access Pro-only scan/report at all).

## Backend ↔ client parity
- **Spin**: client `unlimitedSpin=Plus`; backend `non-free → -1`. **AGREE**.
- **Weekly Report / Calorie Scan**: client PRO; backend `plan !== "pro"` blocks Plus.
  **AGREE** (Plus excluded both sides).
- **Meal Plan / AI Food Coach / Diet Goal / Fit / Sport Mood / Fit Monitor**:
  client entitlement-gated (screen `canUseFeature`); these reuse recommendation/brain
  data with **no separate Pro-only backend callable** to bypass. Client-gated;
  no backend unlock hidden, no client-only unlock with backend denial. **CONSISTENT.**
- **Rules**: no plan-tier logic in Firestore rules (entitlement is app-layer + callable
  auth); rollout collections server-only. No rules parity gap for Plus.

## Localization (4 languages)
`planFree`/`planPlus`/`planPro` present in ms/en/zh/ta. Plan labels distinct + localized.
No hard-coded/misleading Plus label found. (Plus-specific paywall feature strings reuse
existing keys.)

## Account availability (Part F)
Firestore `users where plan=="plus"` → **0 accounts**. No approved Plus QA account exists.
→ **BLOCKED_NO_PLUS_TEST_ACCOUNT** for physical-device QA. (Do not create one.)

## Defects
None. Client/backend/labels are consistent. One observation: costly Pro features
(Weekly Report analytics, Calorie Scan/Vertex AI) have backend `plan!=="pro"`
enforcement; other Pro features are client-entitlement-gated (no separate backend
callable to bypass) — acceptable, no data-leak path.

## Recommended next action
Owner provisions ONE approved Plus test account (set `users/{uid}.plan="plus"` +
`planStatus="active"` via an approved path) with owner login, then run the Part G
device matrix. Until then: BLOCKED_NO_PLUS_TEST_ACCOUNT.
