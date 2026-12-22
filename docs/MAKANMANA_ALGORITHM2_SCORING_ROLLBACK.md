# Algorithm 2 — Scoring Rollback (Phase 2.3)

All controls are **server-side env only** (not client-writable). Emergency wins over feature flags.

## Levels (fastest first)

1. **Scoring-only emergency** — revert scoring to legacy, keep sessions/pagination:
   ```
   ALGO2_SCORING_EMERGENCY_LEGACY=true
   ```
   `unifiedScoringActive()` → false → cohort uses legacy `scoreAndRank`. Suppression / rotation /
   reject-memory / pagination unaffected.

2. **Disable unified scoring flag** — remove `unifiedScoring` (and sub-flags) from `ALGO2_FLAGS`:
   ```
   ALGO2_FLAGS=sessionSuppression,rejectMemory,alternativeReuse,sessionRotation,expandedPool,explorePagination
   ```
   (i.e. the pre-2.3 set). Cohort keeps 2.2 behavior, legacy scoring.

3. **Granular sub-flag rollback** — keep unified but disable a signal group by omitting its sub-flag
   while listing the others explicitly (mentioning any sub-flag switches that group to explicit mode):
   e.g. drop `fitSignals` → Fit/Sport neutralized, rest of unified scoring intact.

4. **Full Algorithm 2 emergency** — revert everything (2.2 + 2.3) to legacy:
   ```
   ALGO2_EMERGENCY_LEGACY=true
   ```

## After changing env
```
firebase deploy --only functions:getSuggestions,functions:getNearbyPlaces --project makanmana-c59f3
```

## Guarantees preserved on rollback
- Public users unaffected (always legacy).
- Session suppression, reject memory, alternative reuse, Explore pagination, location consistency intact.
- Spin quota policy unchanged.
- App Check remains OFF.
- `scoringVersion` in diagnostics reflects the active path (`algo2_scoring_v1` or `legacy_scoreAndRank_v1`).
