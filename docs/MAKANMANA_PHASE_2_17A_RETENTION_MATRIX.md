# Phase 2.17A — Retention Matrix (design only)

**No retention duration is invented here.** Each dataset gets a retention *category*; the actual
duration/behavior is classified as a decision to be made, not assumed.

Classes: `PRODUCT_DECISION_REQUIRED` · `LEGAL_REVIEW_REQUIRED` · `IMPLEMENTATION_DEFINED` ·
`NOT_APPLICABLE`.

| Dataset | Sensitivity | Retention class | Notes |
|---|---|---|---|
| `meal_logs` (nutrition) | personal, health-adjacent | **PRODUCT_DECISION_REQUIRED** + **LEGAL_REVIEW_REQUIRED** | how long to keep eating history |
| `workout_sessions` | personal, health-adjacent | **PRODUCT_DECISION_REQUIRED** + **LEGAL_REVIEW_REQUIRED** | |
| `body_measurements` (weight) | health data | **LEGAL_REVIEW_REQUIRED** | weight = health data; jurisdiction-dependent |
| `fitness_profiles` + `*_history` | personal + health-adjacent | **PRODUCT_DECISION_REQUIRED** + **LEGAL_REVIEW_REQUIRED** | |
| `fitness_metrics` (daily) | derived | **IMPLEMENTATION_DEFINED** | derivable; can be rebuilt or TTL'd |
| `fit_daily_adherence` | derived | **IMPLEMENTATION_DEFINED** | derived |
| `weekly/monthly/yearly summaries` | derived | **IMPLEMENTATION_DEFINED** | recomputable; keep or TTL by product |
| `sport_mood_history` | preference | **PRODUCT_DECISION_REQUIRED** | low sensitivity |
| `diet_goal_history` | preference | **PRODUCT_DECISION_REQUIRED** | |
| `workout_plan_versions` | derived-ish | **IMPLEMENTATION_DEFINED** | regenerable |
| `scan_saves` (idempotency locks) | technical | **IMPLEMENTATION_DEFINED** | short TTL safe (e.g. days) — value is only dedup |
| `events` (telemetry) | masked | **PRODUCT_DECISION_REQUIRED** | existing append-only |

## Retention mechanism (when durations are decided)
- Firestore **TTL policy** on a `expireAt` field for derived/technical datasets
  (`scan_saves`, optionally summaries) — `IMPLEMENTATION_DEFINED`, cheap.
- Raw/health datasets: TTL only AFTER product+legal set a duration — do NOT enable TTL on
  health-adjacent raw data without that decision.

## Required decisions (blockers to enabling retention)
1. Retention duration for raw meal/workout/body history — **PRODUCT + LEGAL**.
2. Whether weight is "health data" under the target market's law — **LEGAL**.
3. Whether summaries are kept indefinitely (small) or TTL'd — **PRODUCT**.
4. `scan_saves` TTL length — **IMPLEMENTATION_DEFINED** (safe default: purge after N days once the
   save is no longer retryable).
