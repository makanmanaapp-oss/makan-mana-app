# Phase 2.17A — Aggregation Pipeline (design only)

Daily→weekly→monthly→yearly, idempotent, MYT-safe. No implementation in this phase.

## D. Flow & ownership
- **Daily** `fitness_metrics/{uid}_{dateKey}`: already recomputed idempotently from that day's raw
  (`meal_logs`, `workout_sessions`, `activity_daily`). ADD `fit_daily_adherence/{uid}_{dateKey}` =
  {planned, completed, skipped, pending, source} derived from workout_sessions + plan.
- **Weekly** `weekly_reports/{uid}_{weekKey}`: reads the 7 dailies (bounded 7 gets — already so).
- **Monthly** `monthly_summaries/{uid}_{yyyyMM}`: reads that month's dailies (≤31 gets) OR the
  ≤6 weeklies overlapping the month; store both totals and tracked-day/tracked-week counts.
- **Yearly** `yearly_summaries/{uid}_{yyyy}`: rolls up the ≤12 monthlies (12 reads, not raw).

Each level reads ONLY the level below (yearly never scans raw) → bounded reads at every tier.

## E. Idempotency keys & locks
- Each aggregate doc is **keyed deterministically** (`{uid}_{periodKey}`) and written with
  `set(..., {merge:false})` after a full recompute → recompute is naturally idempotent (same inputs
  → same doc). No duplicate summaries possible (deterministic key).
- For concurrent recompute of the same key, use a short transaction reading a `rev` counter, or a
  create-lock `{uid}_{periodKey}_lock` (same create-as-lock pattern as `scan_saves`) so two workers
  don't double-write; last-writer-wins is acceptable because the computation is pure.
- Aggregation is **triggered** by: (a) a raw write (meal/workout) enqueues a recompute of the
  affected `dateKey` + its week/month/year; (b) a scheduled nightly sweep (backfill/self-heal).

## F. Late-arriving / corrected events
- A meal/workout written or edited for an older `dateKey` re-enqueues recompute of that day + its
  parent week/month/year (idempotent). Because aggregates are deterministic functions of raw, a
  late event simply changes the recomputed result — no double counting.
- Raw edits are new append-only records; the daily recompute uses the latest raw set for that day.

## G. Rebuild & backfill
- Any summary can be **dropped and rebuilt** from raw+dailies (they are pure derivations).
- Backfill job: for each `dateKey` with raw data (bounded by the user's `meal_logs`/
  `workout_sessions` min..max range), recompute daily→weekly→monthly→yearly. Small-batch, resumable
  by cursor (see MIGRATION_ROLLBACK).

## H. MYT timezone & boundaries
- All keys use the existing MYT `dateKey` (`malaysiaNow`, UTC+8, server-tz-independent).
- `weekKey = dateKey(Mondayof(day))` (EXISTS). NEW: `monthKey = yyyyMM`, `yearKey = yyyy` from the
  same MYT date. Week/month/year boundaries are computed on the MYT calendar so a meal at 00:30 MYT
  falls on the correct MYT day even though it is the previous UTC day.

## I/N. Query & cost controls
- Every history read is UID-scoped + date-range bounded + paginated (see report `indexes`/`cost`).
- Aggregates make long-range views O(12) (yearly) / O(31) (monthly) reads instead of scanning
  thousands of raw docs. Max reads/writes per recompute documented in `cost` report.
