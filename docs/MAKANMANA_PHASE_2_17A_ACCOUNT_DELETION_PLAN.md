# Phase 2.17A — Account Deletion & Cleanup Plan (design only)

**No deletion is performed in this phase.** Current state: only social `deleteUserPost` /
`deleteUserComment` exist; no full-account Fit deletion, no orphan cleanup.

## K. User-initiated deletion (granular)
- Delete one meal / workout / body entry: a callable `deleteFitRecord({type, recordId})` that
  verifies `record.userId == request.auth.uid`, deletes the raw doc, and **re-enqueues** recompute
  of the affected day + parent week/month/year (so summaries stay consistent). Idempotent.
- Deleting a record never touches another user's data (UID check).

## K. Full-account deletion
A single trusted callable `deleteMyAccount()` (or admin `deleteUserData(uid)`), run as a
resumable, batched Admin job that removes ALL of the user's data:
1. UID-scoped **subcollections**: `body_measurements/{uid}/entries/*`, `users/{uid}/scan_saves/*`,
   `fit_profile_history/{uid}/entries/*`, `diet_goal_history/{uid}/entries/*`,
   `sport_mood_history/{uid}/entries/*`, `workout_plan_versions/{uid}/versions/*`.
2. UID-keyed **docs**: `fitness_profiles/{uid}`, `user_profiles/{uid}`, `sport_preferences/{uid}`,
   `user_brain_profiles/{uid}`, `algorithm_rollout_members/{uid}`.
3. `where('userId','==',uid)` **collections** (paginated deletes): `meal_logs`, `workout_sessions`,
   `activity_daily`, `fitness_metrics`, `weekly_reports`, `monthly_summaries`, `yearly_summaries`,
   `fit_daily_adherence`, `events`, social content (reuse existing delete paths).
4. Auth user record (last), after data removal succeeds.
- **Ordering:** derived summaries first, then raw, then current-state, then auth — so a mid-run
  failure never leaves a summary referencing deleted raw (and is resumable via a cursor doc).

## L. Derived-summary, cached-report & orphan cleanup
- Because summaries are UID-keyed and deterministic, deleting the user's summaries is exhaustive by
  key prefix. A nightly **orphan sweep** can detect summaries whose owner no longer exists and purge
  them (defense-in-depth).
- `scan_saves`: TTL (retention decision) + included in account deletion.

## M. Security & isolation
- All deletion callables authenticate and operate ONLY on `request.auth.uid` (self-service) or via
  an ADMIN_UIDS-gated admin path. Rules keep these collections client-read-own / no-client-write, so
  deletion is Admin-side and cannot be triggered cross-account.
- Deletion is logged (masked uid + counts) to an audit collection for accountability — no raw
  health content in the audit.

## Blockers
- Deletion UX + "grace period / soft-delete vs hard-delete" is a **PRODUCT_DECISION_REQUIRED**.
- Legal "right to erasure" timelines are **LEGAL_REVIEW_REQUIRED**.
