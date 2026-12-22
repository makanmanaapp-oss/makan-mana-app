# MakanMana Algorithm 2 — Remaining Work Master Audit

Read-only audit (no code/config/membership change). Scope: Core Food Intelligence +
non-social app workflow. Excludes: Threads, social feed, public profile, groups/DM,
public percentage rollout.

**Phase 2.6 beta observation ACTIVE until 2026-08-04T11:41:50Z — do not interfere.**

## Legend
FINAL_PASS · CODE_COMPLETE_QA_PENDING · PARTIAL · NOT_IMPLEMENTED · BLOCKED_BY_PHASE_2_6 · NOT_APPLICABLE

## A. Core recommendation pipeline — FINAL_PASS (device + tests, phases 2.2–2.6)
| Module | Class | Evidence |
|---|---|---|
| getSuggestions / Home AI Pick | FINAL_PASS | device owner+beta, `algo2_scoring_v1` |
| Explore (expanded pool + pagination) | FINAL_PASS | device: poolSize 25, Load-more page1→2, dup 0 (owner+Free+Pro beta) |
| Spin (unified scoring) | FINAL_PASS | device, `algo2_scoring_v1` |
| Suggestion Card / Accept / Reject / Skip / Next | FINAL_PASS | device: 3 distinct alts, reasons match, evidence-gated |
| Session alternatives / reject suppression / early-consume reuse | FINAL_PASS | device: `algo2_session_alternative`, providerQueryCount=0 |
| Unified scoring `algo2_scoring_v1` | FINAL_PASS | logs + tests |
| Food Memory | FINAL_PASS | 2.4 + device brainVersion hydration |
| AI Brain (learning, recalculateUserBrain, resetUserBrain, decay, confidence) | FINAL_PASS | 2.4/2.4A + device increments from rejects |
| Meal Plan (unified scoring) | FINAL_PASS | device 2.6D: 3-slot, evidence-gated, profile-scoped |
| Rollout (owner_internal, beta_allowlist, emergency, module rollback) | FINAL_PASS | 2.5A live emergency drill + 2.6 device |
| Shadow comparison | FINAL_PASS | 2.5D 30-min, 40/40, 0 mutation |
| Public isolation 0% | FINAL_PASS | telemetry, live%/shadow%=0 |
| Account switching (no leakage) | FINAL_PASS | 3 accounts, app.dart:28 invalidation |
| Location consistency (Home/Explore/Spin/Meal Plan) | FINAL_PASS | location_consistency_test + device same-loc |
| Safety (allergy/halal/closed hard filters, evidence-gated, dominance) | FINAL_PASS | safety-before-scoring, device honest warnings |
| MakanManaUserContext (per-account hydration) | FINAL_PASS | device per-account state |
| Plan gating Free + Pro | FINAL_PASS | Free 3-spin→paywall, Pro ∞ + Meal Plan |

## B. Pro / Fit / analytics — CODE_COMPLETE_QA_PENDING (implemented + some tests; no direct device functional QA)
| Module | Class | Note |
|---|---|---|
| AI Food Coach (`/pro/coach`, coach_screen) | CODE_COMPLETE_QA_PENDING | backend + screen exist; not device-QA'd |
| Weekly Report (`getWeeklyReport` 190 lines) | CODE_COMPLETE_QA_PENDING | meal-history analytics (not scoring); needs meal history to render |
| Calorie Scan (`scanCalories` 138 lines) | CODE_COMPLETE_QA_PENDING | needs camera/photo device QA |
| Diet Goal (`/pro/diet-goal`) | CODE_COMPLETE_QA_PENDING | screen exists; influence proven in scoring (2.3) |
| Fit Coach / Sport Mood / Fit Monitor | CODE_COMPLETE_QA_PENDING | screens + viewport/localization tests; seen on device; no deep functional QA |
| Meal Wallet / Budget signals | CODE_COMPLETE_QA_PENDING | wallet module + budgetSignals trusted-only (2.3A) |
| Taste Profile / onboarding | CODE_COMPLETE_QA_PENDING | foundation + persistence + pickers + tests; onboarding device QA pending |
| History | CODE_COMPLETE_QA_PENDING | module exists; no device QA |
| Plan gating Plus tier | CODE_COMPLETE_QA_PENDING | no Plus test account exercised |

## C. PARTIAL
| Item | Note |
|---|---|
| Idempotency exact-replay FRESH proof | mechanism code-verified (actionId Firestore create-lock, `nextSuggestion.idempotentReplay`); fresh authenticated replay = BLOCKED_SAFE_REPLAY_MECHANISM (2.6E) — no safe pre-existing harness |
| Localization zh/ta native review | 4-lang keys mirrored + enforced (typography_qa_test); taste taxonomy zh/ta = "Pending native review" (machine-translated) |
| UI edge states (offline/timeout/permission-denied/backend-failure) | happy+loading+empty+quota+plan-lock verified; adverse network/permission states not systematically device-tested |

## D. NOT_IMPLEMENTED
None found within Core Food Intelligence scope. (All audited modules have implementation.)

## E. BLOCKED_BY_PHASE_2_6 (must not change until 2026-08-04T11:41:50Z + owner approval)
- rollout configuration, beta membership add/remove/expiry
- scoring / mood / AI Brain formula changes
- public live/shadow percentage activation
- App Check enforcement enablement
- Play Console upload

## Special checks
1. **Account state** — FINAL_PASS. [app.dart:28](../lib/app/app.dart#L28) on uid change: clears MakanManaUserContext, invalidates currentSuggestionProvider + suggestionActionControllerProvider, refreshes plan; stream providers (Food Memory/brainVersion/quota) auto-reset via auth-scoped streams. Device-verified across owner/Free/Pro.
2. **Location** — FINAL_PASS. Single authoritative location context (location_context_provider); Home/Explore/Spin/Meal Plan echo same grid/radius (location_consistency_test + device).
3. **Plan gating** — 3-tier map (entitlement.dart): Plus {unlimitedSpin, moodLifestyle, allSpinThemes, advancedFilter, favoritesFull, historyFull}, Pro {moodHealthy, moodDietGoal, aiFoodCoach, calorieScan, weeklyFoodReport, mealPlan, fitCoach, sportMood, groupDecisionFull, foodMemoryAdvanced}. Free/Pro device-verified; **Plus tier not exercised**.
4. **Safety** — FINAL_PASS. Hard allergy/halal/closed filters run before scoring (cohort-independent); honest unknown states; evidence-gated explanations; safety dominance (2.5D: Algo2 stricter, never empty, no bypass).
5. **AI Brain** — FINAL_PASS. Canonical event dedup (actionId + event lock), recalc triggers (throttled 30s), confidence `1-exp(-signals/22)`, decay, negative-signal isolation, reset preserves safety, no global auto-tuning.
6. **UI states** — PARTIAL. loading/refresh/pagination/empty/quota-exhausted/plan-locked verified; offline/timeout/permission-denied/backend-failure/location-denied not systematically device-audited.
7. **Localization** — CODE_COMPLETE. 4 languages (ms/en/zh/ta), fallback ms→key, key-mirroring enforced by typography_qa_test; zh/ta native-review pending for taste taxonomy.

## Risk summary
- **Security**: no critical gap. Rollout collections rules `write:if false`; server-authoritative eligibility; App Check OFF is intentional + documented (pre-release enablement item).
- **Privacy**: no critical gap. No UID/GPS/health/wallet in rollout/shadow telemetry (verified).
- **Cost**: no critical gap. Provider caps ≤3/req ≤8/session; warm/alt/shadow = 0 extra; Spin quota single-charge.
- **Technical debt**: ~47 TODO/FIXME markers across lib+functions (non-critical).

## Recommended execution order
1. **[safe during 2.6]** Pro-feature device QA: Weekly Report, AI Food Coach, Calorie Scan, Diet Goal, Fit Coach, Sport Mood, Fit Monitor (CODE_COMPLETE → FINAL_PASS). Read-only to rollout/scoring.
2. **[safe during 2.6]** Comprehensive UI edge-state QA (offline/timeout/permission/backend-failure/empty) across modules, on a non-beta test account.
3. **[safe during 2.6]** Plus-tier plan-gating QA (requires a Plus test account; no rollout/scoring change).
4. **[safe during 2.6]** zh/ta native localization review (content only).
5. **[after 2026-08-04]** Phase 2.6 beta observation closeout + Expansion Gate decision.
6. **[owner-approved]** Idempotency fresh-replay via a provisioned internal QA harness, OR accept code-verified idempotency.
7. **[pre-release, owner-gated]** App Check enablement, Play upload readiness, public-percentage decision.

## Must complete before public beta / Play release
- App Check enforcement enablement (currently OFF).
- Pro-feature + Fit device QA (item 1).
- UI edge-state hardening (item 2).
- Plus-tier QA (item 3).
- zh/ta native localization review (item 4).
- Phase 2.6 observation closeout + Expansion Gate.
