# Phase 2.16B — Entry Checklist

## Prerequisites (2.16A-D)
- [x] Firestore rules with Fit bounds deployed (2026-08-04T18:53Z)
- [x] QA build 0.1.5+6 built
- [ ] **QA build installed on SM-A055F** — BLOCKED this phase (device disconnected); reconnect + `adb install -r`
- [ ] on-device UI smoke (validation errors, insufficient-history wording, tracked-days, not-tracked, profile-incomplete)

## Account / device
- [ ] mYGira…JAC3 · Pro · beta_allowlist · diagnosticsAllowed=false; no concurrent use
- [ ] device reconnected; login intact; existing data preserved

## Baseline (recorded 2026-08-04T18:53Z, do not mutate)
profile 170/70/25 · dietGoal seimbang · sportMoods [homeWorkout,fighterCamp] · workout_sessions 1
(completed 1) · meal_logs 1 · calorie_scan 1 · brainVersion 20 · fm_today {560/38/mealCount1/
workoutCompleted true}

## 2.16B verifies
1. height=0 (+ other impossible values) rejected with localized error; not saved (rules now enforce too)
2. valid height persists
3. Weekly Report shows NO samples (4/5, 7850, 71%); actual tracked date range + low-history disclosure
4. steps "Not tracked" when no source (not 0/sample)
5. one Calorie Scan meal + one workout reconcile once in Fit Monitor AND Weekly Report
6. PROFILE_INCOMPLETE honest if profile invalid/missing
7. account isolation + privacy/safety intact

## Time gate
Membership expiry 2026-08-07T16:40:33.791Z; ~69.8h remaining at 2026-08-04T18:53Z (sufficient).
