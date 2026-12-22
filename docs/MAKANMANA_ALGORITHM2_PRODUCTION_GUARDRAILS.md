# Algorithm 2 — Production Guardrails (Phase 2.5)

## Module kill switches (Part F)
Independent rollback via `ALGO2_MODULE_OFF` (comma list): expandedPool, explorePagination, sessionSuppression, rejectMemory, alternativeReuse, sessionRotation, unifiedScoring, explainability, aiBrainHydration, mealPlanUnified.

Precedence (proven, test P8/P9):
1. global emergency legacy (`ALGO2_EMERGENCY_LEGACY=true`) → ALL modules off.
2. module emergency switch (`ALGO2_MODULE_OFF`) → that module off.
3. user/cohort decision (resolver).
4. normal feature flag (`ALGO2_FLAGS`).

## Config security (Part G, fail-closed)
Rejects → legacy: unknown cohort mode, invalid percentages, %>100, %>0 without salt, expired config, unsigned client override (impossible — server-only), malformed module map, raised provider cap. Any config read failure → legacy.

## Safety auto-stop (Part J)
Stop conditions (monitored via observability): allergy hard-filter bypass, known non-halal leak (required-halal), repeated-place incident > threshold, rejected-place-return, provider cap exceeded, error rate > threshold, p95 latency sustained > threshold, empty-result regression, location mismatch, cross-page duplicate, malformed config.

Automatic response: set affected module to legacy (ALGO2_MODULE_OFF) OR global emergency legacy for severe cases; write `algorithm_rollout_audit` event; alert owner; stop cohort expansion. **Never auto-modifies scoring weights.**

## Safety parity
Allergy hard-filter and halal requirement are IDENTICAL across all rollout groups (safety runs before scoring, independent of cohort). Verified by hard-safety tests.
