# Phase 2.16A — Fit/Report Data-State Model

A single honest model shared by Fit Monitor and Weekly Report so neither shows sample values.

## States (weekly_report_state.dart)
| State | Meaning | UI |
|---|---|---|
| REAL_DATA | full window + activity | real values + date range |
| INSUFFICIENT_HISTORY | some data, window not full | real values + "N tracked day(s)" + low-data note |
| ZERO_ACTIVITY | tracking on, count = 0 | honest zero, no fabricated trend |
| NOT_TRACKED | metric not collected | "Not tracked" (never 0-as-fact, never sample) |
| PROFILE_INCOMPLETE | profile missing/invalid | "Complete your Fit profile first" |
| ERROR | load failed | "Report could not be loaded" (never sample) |

## Per-metric honesty (weeklyMetric)
- untracked metric → NOT_TRACKED (value null / "Not tracked")
- tracked, genuine 0 → shows `0` (a real measurement)
- tracked, real value → shows the value
- there is **no code path** that emits 7850, 71 or 4/5.

## Parity with Fit Monitor
Both read the same authoritative records (`fitness_metrics`, `meal_logs`, `workout_sessions`,
profile + `nutritionTargets`). Differences are explainable only by **date range** (Monitor = today,
Weekly = current week) or module purpose — no unexplained mismatch. The 2.15B scan meal (560 kcal /
38 g) appears once in both; one completed workout appears once in both.

## Invalid stored profile
`isStoredProfileValid()` gates target/report generation: an invalid legacy profile (height=0) →
PROFILE_INCOMPLETE, no impossible targets, no silent rewrite, no bulk migration.
