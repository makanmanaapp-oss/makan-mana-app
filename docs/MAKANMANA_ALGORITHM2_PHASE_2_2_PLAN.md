# MakanMana — Algorithm 2 / Phase 2.2 Plan (proposed; NOT implemented)

Bounded, flag-gated plan to fix repetition + the small pool, without changing the
recommendation *math* recklessly. Each item maps to a Phase 2.1 root cause.

## Retrieval & pool
1. **Target retrieval pool**: 40–60 unique eligible per location via a bounded
   multi-query search (e.g. 2–3 radius rings or paged `searchNearby`), **cache-first**.
2. **Target unique eligible**: ≥40.
3. **Max provider queries**: ≤3 per *cold* location refresh; steady-state ~0 (cache).
4. **Cache reuse**: keep the 7-day pool but **rotate output** via session suppression
   (don't refetch just to vary results).

## Output & surfaces
5. **Home card count**: keep 12, but sourced from the larger pool + "load more".
6. **Explore**: incremental pagination (12/page) over the larger cached pool.
7. **Spin**: primary + **6–8** alternatives (from a wider pool).

## Repetition fixes (the core)
8. **Wire `excludePlaceIds`**: pass `session.shownPlaceIds` + `rejectedPlaceIds`
   into `scoreAndRank` (mechanism already exists) — the single biggest fix.
9. **Shown suppression**: current session until the unseen pool is exhausted, then relax.
10. **Reject suppression**: session + 24h.
11. **Session reuse**: serve unseen pool members before any new provider query.
12. **Diversity**: cuisine cap per page + session cuisine spread.
13. **Tie-break/rotation**: deterministic **session-seeded** rotation among near-equal
    scores (stable within a session, varies across spins) — keeps testability.
14. **Small-pool fallback**: relax suppression when unseen < N so the app never dead-ends.

## Safety, cost, rollout
15. **Keep all hard safety filters** (allergy/halal/diet), quota, subscription gating.
16. **Latency**: extra cost is bounded cache reads; provider calls capped at ≤3 cold.
17. **API cost**: ≤3× provider calls on a cold location; ≈0 steady-state.
18. **Rollback**: everything behind a flag (`algo2PoolExpansionEnabled`); revert to the
    current slice/no-exclude behavior instantly.
19. **Scoring math**: do NOT change weights in 2.2 first cut — only wire suppression +
    rotation + pool size. Weight tuning is a later, separately-gated step.

## Gate
`reports/algorithm2_phase_2_2_gate.json` → **READY_FOR_PHASE_2_2**. Implementation
is deferred to an explicitly-approved Phase 2.2; this document is a plan only.
