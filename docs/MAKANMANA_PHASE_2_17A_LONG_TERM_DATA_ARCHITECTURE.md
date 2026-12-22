# Phase 2.17A — Long-Term Fit Data Architecture (design only)

Read-only, implementation-ready design. **No code, no deploy, no migration, no deletion.** Grounds
on the real schema (2.17 audit) and existing MYT `dateKey`/`weekKey` helpers.

## A. Canonical collections & document keys
All Fit data is **UID-scoped** and MYT-date-keyed. Two kinds of store:

**Immutable raw (append-only, never overwritten):**
| Collection | Doc key | Notes (existing/new) |
|---|---|---|
| `meal_logs` | auto-id (+`userId`,`date`) | EXISTS — raw per meal |
| `workout_sessions` | auto-id (+`userId`,`date`,`status`) | EXISTS — raw per session |
| `fit_profile_history` | `{uid}/entries/{effectiveAt}` | NEW — one doc per profile change |
| `diet_goal_history` | `{uid}/entries/{effectiveAt}` | NEW — one doc per goal change |
| `sport_mood_history` | `{uid}/entries/{selectedAt}` | NEW — one doc per mood selection |
| `workout_plan_versions` | `{uid}/versions/{versionId}` | NEW — one doc per generated/edited plan |
| `body_measurements/{uid}/entries` | `{dateKey}` | EXISTS (empty) — one per day |

**Replaceable current state (overwrite is intended):**
| Collection | Doc key | Notes |
|---|---|---|
| `fitness_profiles` | `{uid}` | EXISTS — current profile; write ALSO appends `fit_profile_history` |
| `user_profiles.dietGoal` | `{uid}` field | EXISTS — current goal; write ALSO appends `diet_goal_history` |
| `sport_preferences` | `{uid}` | EXISTS — current mood; write ALSO appends `sport_mood_history` |
| `fitness_metrics` | `{uid}_{dateKey}` | EXISTS — current daily aggregate (idempotent recompute) |

**Derived summaries (recomputable, overwrite-on-rebuild):**
| Collection | Doc key |
|---|---|
| `fit_daily_adherence` | `{uid}_{dateKey}` (NEW) |
| `weekly_reports` | `{uid}_{weekKey}` (EXISTS, hybrid) |
| `monthly_summaries` | `{uid}_{yyyyMM}` (NEW) |
| `yearly_summaries` | `{uid}_{yyyy}` (NEW) |

## B. Immutable raw vs replaceable current state
- **Raw** (`meal_logs`, `workout_sessions`, `*_history`, `body_measurements`) is **append-only**;
  edits create a new record, never mutate old ones → true history + auditability.
- **Current state** (`fitness_profiles`, `dietGoal`, `sport_preferences`) is a fast-read snapshot;
  every write ALSO appends the corresponding `*_history` entry (the history is the source of truth).
- **Derived summaries** are pure functions of raw+current; safe to delete and rebuild.

## C. Version identifiers & effectiveAt/endedAt
Each history entry: `{ userId, versionId, effectiveAt (serverTimestamp), endedAt (null until
superseded), payload, changedFields[], source }`. On a new change: write new entry with
`effectiveAt=now`, then set the previous entry's `endedAt=now` (in a transaction) → non-overlapping
intervals; the entry with `endedAt==null` is "current". `versionId` = `${effectiveAtMillis}` or a
short ULID passed in (idempotency, see AGGREGATION_PIPELINE §E).

## D. Aggregation flow (detail in AGGREGATION_PIPELINE.md)
`raw → fitness_metrics (daily) → fit_daily_adherence (daily) → weekly_reports → monthly_summaries
→ yearly_summaries`. Each higher level reads only the level below (monthly reads dailies/weeklies,
not raw) to bound reads. All keyed by MYT boundaries.

## M. Security model (Firestore rules + Admin SDK)
- Raw history + summaries + adherence: **client read own (`isOwner`), NO client write** — written
  ONLY by trusted callables/triggers (Admin SDK bypasses rules), same pattern as
  `algorithm_rollout_members`, `scan_saves`.
- `fitness_profiles` keeps the 2.16A bounded client write; the history append is Admin-side.
- `weekly_reports`/`monthly_summaries`/`yearly_summaries`: client read own, write `if false`.
- No full UID in broad telemetry; summaries carry `userId` (for the owner filter) but never GPS/
  payment/raw health flags.

## P. Honest UI states while history is incomplete
Reuse the 2.16A `WeeklyReportState` model at every level:
`REAL_DATA / INSUFFICIENT_HISTORY / ZERO_ACTIVITY / NOT_TRACKED / PROFILE_INCOMPLETE / ERROR`.
Monthly/yearly views show the **actual covered range + number of tracked days/weeks/months**,
never a full-period claim on partial data, never a sample value. A metric with no source shows
NOT_TRACKED (not 0).
