# Algorithm 2 — Rollback

Instant, non-destructive rollback of all Phase 2.2 behaviour:

1. **Emergency**: set env `ALGO2_EMERGENCY_LEGACY=true` (redeploy or Cloud Run env
   update) → `algorithm2FlagActive` returns false for everyone → pure legacy.
2. **Flag off**: clear `ALGO2_FLAGS` (or remove `functions/.env.makanmana-c59f3`)
   and redeploy → all algo2 flags OFF.
3. Public was never affected (cohort gate), so rollback only restores the owner
   cohort to legacy.
4. No data deletion needed; `algo2_sessions` / `place_reject_memory` are additive
   per-user docs that simply stop being read when flags are off.
5. Scoring weights, quota, safety, canonical overlay were never changed → nothing
   to revert there.
