# Algorithm 2 — Beta Safety Runbook (Phase 2.6)

## Monitor (aggregate/masked only)
- allergy hard-filter bypass
- known non-halal result for required-halal user
- closed-place recommendation / false "Open now"
- misleading halal/allergy reason
- unsafe profile leakage / wrong account context
- exact location or full UID in rollout logs (must be absent)

## Critical auto-stop conditions
- confirmed allergy hard-filter bypass
- confirmed known non-halal leak (required-halal user)
- confirmed cross-account data leakage
- confirmed client self-enablement
- emergency rollback failure

## Critical response (in order)
1. `ALGO2_EMERGENCY_LEGACY=true` (global) OR remove the affected tester's membership.
2. Preserve evidence (log excerpts, masked).
3. Write `algorithm_rollout_audit` record.
4. Notify owner.
5. Stop beta expansion.
6. **Do NOT adjust scoring automatically.**

## Rollback controls (all server-side, effective next request, no reinstall)
- remove membership → tester returns legacy (proven live 2.5B/2.5D)
- `ALGO2_MODULE_OFF=<module>` → per-module legacy (proven test P9)
- `ALGO2_EMERGENCY_LEGACY=true` → all cohorts legacy (proven LIVE on device 2.5A)

## Safety invariants (unchanged from public)
Allergy hard-filter, required-halal exclusion, closed-place exclusion, honest
unknown-state warnings — identical for beta and public (safety runs before scoring,
cohort-independent). Verified: owner Spin showed honest "halal uncertain"/"allergy
incomplete" warnings (2.5F); shadow observation showed Algo2 stricter safety, never a
bypass (2.5D avg safetyFiltered 7.8, never empty).

## Data protection
Removing membership / rollback never deletes Food Memory or brain data.
