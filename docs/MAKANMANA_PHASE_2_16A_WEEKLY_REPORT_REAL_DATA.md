# Phase 2.16A — Weekly Report Real-Data Honesty Remediation

Fixes the 2.16 defect where the Weekly Report card showed sample values (4/5, 7,850, 71%) and did
not disclose low-data state. **Not deployed.** No scoring/mood/brain change.

## Root cause
`buildWeeklyReport()` computes REAL values from `fitness_metrics` over the current week, but when the
Fit **profile is null** `fitWeeklyReportProvider` returned an empty map lacking the metric keys. The
UI then fell back to hard-coded samples: `?? 4` / `?? 5` (training), `?? 7850` (steps), `?? 71`
(protein) in `history_screen.dart`. These fake numbers were shown as if real.

## Changes
- **Removed** the `?? 4 / ?? 5 / ?? 7850 / ?? 71` sample fallbacks in `history_screen.dart`.
- NEW `lib/features/fit/weekly_report_state.dart` — pure `resolveWeeklyReportState()` +
  `weeklyMetric()`. Never emits a sample/placeholder number.
- `fitWeeklyReportProvider` — incomplete OR **invalid** stored profile → `{state:'profileIncomplete'}`,
  never sample values.
- `buildWeeklyReport()` — now carries honest signals: `trackedDays`, `dataDays`, `hasActivity`,
  `stepsTracked`, `weekEndDate`, `profileValid`.
- Weekly card renders per state (see DATA_STATE_MODEL): real values or an honest disclosure +
  actual tracked-day count; steps show **Not tracked** when no step source exists (not 0-as-fact).
- +6 localized state strings × 4 languages.

## Real-data sources (account-scoped, authenticated UID only)
`fitness_metrics/{uid}_{date}` (calories/protein/steps/meals/workout flags), `meal_logs`,
`workout_sessions`, active profile + `nutritionTargets`. One Calorie Scan meal counts once; one
completed workout counts once; a skipped workout is not counted as completed.

## Honest states
`REAL_DATA` · `INSUFFICIENT_HISTORY` (window not full → shows actual tracked days, no full-week
claim) · `ZERO_ACTIVITY` (tracking on, nothing logged) · `NOT_TRACKED` (metric not collected) ·
`PROFILE_INCOMPLETE` · `ERROR`. No state is replaced by sample values.

## Tests
- `test/weekly_report_state_test.dart` (10) — error/profile-incomplete/insufficient/zero/one-day/
  full-week resolution; metric not-tracked vs genuine-zero vs real; samples never produced.
- Existing viewport tests still render the card (full flutter suite 769 PASS).
