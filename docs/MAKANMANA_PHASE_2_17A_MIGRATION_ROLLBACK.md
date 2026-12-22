# Phase 2.17A — Migration, Backfill & Rollback (design only)

**No migration or data change in this phase.** The design is additive and backfill-safe.

## O. Additive, non-destructive migration
- New collections (`*_history`, `*_summaries`, `fit_daily_adherence`, `workout_plan_versions`) are
  **additive** — no existing document is modified or moved. Existing `meal_logs`/`workout_sessions`/
  `fitness_metrics`/`weekly_reports` keep their shape and keep working.
- New rules blocks (client-read-own/no-write) are additive alongside existing rules; the 2.16A
  `fitness_profiles` bounded write is unchanged.

## Backfill (dry-run → small batch → full)
1. **Dry-run:** iterate a small sample of users; compute (but do NOT write) daily→weekly→monthly→
   yearly + adherence; log counts + spot-check reconciliation against known values (meal 1, cal 560,
   protein 38, workout 1) without writing. Emit a diff report.
2. **Small batch:** enable writes for N users (e.g. the 2 beta accounts) behind a flag; verify
   summaries reconcile with Fit Monitor/Weekly Report; verify no cross-account writes.
3. **Full backfill:** resumable by cursor; bounded per-user by their raw min..max date range;
   rate-limited; re-runnable (idempotent by deterministic keys).

## Rollback
- Because all new data is **derived and additive**, rollback = **delete the new collections**
  (summaries/history/adherence/plan-versions) and revert the rules/functions release. No existing
  raw/current data is touched, so rollback cannot lose user data.
- History collections (`*_history`) once populated ARE source-of-truth for versions — rollback of
  the *pipeline* keeps them; rollback of the *feature* would fall back to current-state-only
  behavior (the pre-2.17A state) without data loss.

## Existing-data compatibility
- Pre-existing `weekly_reports` (hybrid, overwritten) are compatible: the pipeline recomputes and
  overwrites them with the same deterministic key; the 2.16A honest signals are already present.
- Accounts with no history (activity_daily/body empty) simply produce INSUFFICIENT_HISTORY/
  NOT_TRACKED states — honest, no fabricated backfill.

## Critical blockers before implementation
1. Product/legal retention + deletion decisions (RETENTION_MATRIX, ACCOUNT_DELETION_PLAN).
2. Firestore composite indexes for range queries (see indexes report) must be created before
   enabling range-paginated history reads.
