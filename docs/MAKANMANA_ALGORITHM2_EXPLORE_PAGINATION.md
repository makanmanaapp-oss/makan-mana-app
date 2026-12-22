# Algorithm 2 — Explore Pagination (backend ready)

- `getNearbyPlaces` accepts optional `cursor` (cohort + `explorePagination` flag).
- `paginateRanked(ranked, cursor, 12)` → deterministic page + `nextCursor` +
  `endOfResults`; **no duplicates across pages**; cache-first (0 provider calls).
- Public (no cursor) → unchanged 12-card behaviour.
- **Limit**: the ranked pool is currently ≤20 (provider cap), so full 12+12
  pagination needs `expandedPool` live. Backend cursor + no-dup + end-state are
  implemented and unit-tested (`paginateRanked`). The Flutter Explore "load more"
  UI wiring is a follow-up.
