# AI Brain Rollback (Phase 2.4)

All server-side; no client authority.

1. Stop learning writes — the brain is only written by `recalculateUserBrain`/`resetUserBrain`. To halt, disable/gate those callables; recommendations fall back to profile + prior brain doc (read-only).
2. contextHash brainVersion — additive (bv field). To revert context invalidation, remove `brainVersion` from `computeContextHash` input in getSuggestions; sessions then ignore brain changes (2.3 behaviour).
3. Schema — brainVersion/decay are additive to `user_brain_profiles`; old readers ignore unknown fields. Legacy `topCuisines`/`avoidedCuisines` kept for back-compat.
4. No global weight tuning exists — nothing to roll back on the scoring side; `algo2_scoring_v1` unchanged.
5. Full Algorithm 2 emergency — `ALGO2_EMERGENCY_LEGACY=true` reverts scoring/session behaviour; public already legacy.

Guarantees preserved on rollback: safety profile intact (never in brain), public unchanged, scoringVersion algo2_scoring_v1, quota/pagination/location/session unaffected.
