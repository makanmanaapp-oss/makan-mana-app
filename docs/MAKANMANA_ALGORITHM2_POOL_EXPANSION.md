# Algorithm 2 — Bounded Pool Expansion (engine ready)

- Target 40–60 unique candidates; ≥25 eligible in dense areas; graceful sparse.
- **Provider query cap = 3** per cold location; **0** while a valid cache pool
  exists (`searchNearby` is cache-first, 7-day TTL). `planProviderQueries`
  returns 0 when cache is sufficient.
- Merge strategy: cache → area index → bounded extra nearby queries (rings/cells)
  → `mergeDedupe` by provider ID (+ canonical alias) → cache combined pool.
- **Status**: pure logic implemented + unit-tested (`planProviderQueries`,
  `mergeDedupe`). Live multi-ring expansion is **not force-run** in this phase
  (real API cost + depends on owner location); steady-state provider calls remain
  unchanged. Enabling live expansion is a bounded owner-cohort follow-up behind
  `expandedPool`.
