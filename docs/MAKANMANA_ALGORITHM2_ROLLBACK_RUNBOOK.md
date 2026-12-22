# Algorithm 2 — Rollback Runbook (Phase 2.5)

All rollback is server-side env + redeploy of ONLY the affected functions. No app reinstall. Effective on the next request. Owner/public safety profiles untouched.

## Drills

### 1. Module-level scoring rollback
`ALGO2_MODULE_OFF=unifiedScoring` → redeploy getSuggestions,getNearbyPlaces. Cohort keeps sessions/pagination; scoring falls to legacy scoreAndRank. (Also `ALGO2_SCORING_EMERGENCY_LEGACY=true`.)

### 2. Expanded-pool rollback
`ALGO2_MODULE_OFF=expandedPool` OR remove `expandedPool` from ALGO2_FLAGS → redeploy. Requests use searchNearby only (bounded provider cost).

### 3. AI Brain hydration rollback
`ALGO2_MODULE_OFF=aiBrainHydration` → redeploy getSuggestions. Recommendations use profile only; brain doc untouched (read-only ignored).

### 4. Global emergency legacy
`ALGO2_EMERGENCY_LEGACY=true` → redeploy. ALL cohorts (incl owner) → legacy; all modules off (proven test P8). Emergency wins over every flag.

### 5. Recovery to owner/internal Algorithm 2
Clear the emergency env, keep `ALGO2_FLAGS=all`, livePercent=0 → redeploy. Owner returns to owner_internal Algorithm 2; public stays legacy.

## For every drill record
config version before/after · request behavior · active-session behavior · error rate · restoration.

## Guarantees
- rollback effective next request · no reinstall · no public state corruption · no duplicate quota · safety profile preserved · Food Memory data not broken (brain is read-only during recommendation; rollback only stops hydration).
- active Algorithm 2 session: finishes on its brainVersion/contextHash or is invalidated honestly on next request (contextHash includes brainVersion + config-derived state).

## Validation
Emergency + module precedence proven by resolver tests P8/P9 (unit). Live drill = set env + redeploy the two callables; verify `getSuggestions.rollout` shows `emergencyLegacy=true` / mode=emergency_legacy.
