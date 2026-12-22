# MakanMana — Algorithm 2 / Phase 2.1
## Candidate Retrieval Audit (forensic; zero production change)

This phase only **reads code + adds test-only fixtures/tests/diagnostics + docs**.
No production ranking, scoring, weights, limits, migration, or rollout changed.

## The complete candidate funnel
```
Google searchNearby (maxResultCount = 20)          ← HARD provider cap (code)
   → places_cache (7-day TTL)                       ← static pool for a week
   → toCandidate() map → PlaceCandidate[]
   → scoreAndRank():
        filter(isOpen && !excludePlaceIds)           ← excludePlaceIds is EMPTY from callers
        score (budget/distance/rating/variety/mood/userPref/goal/safety − historyPenalty)
        .sort(b.score − a.score)                      ← deterministic, no rotation
   → getNearbyPlaces: ranked.slice(0,12)  → Home Nearby + Explore (shared)
   → getSuggestions : ranked.slice(0,5)   → Spin primary + 4 alternatives
   → session: candidatePlaceIds(5), shownPlaceIds=[primary], rejectedPlaceIds=[]  ← written, never re-read
```

## Funnel counts (deterministic 40-place fixture; production shape identical)
| Stage | Count |
|-------|-------|
| Provider raw max | **20** (production) / 40 (fixture) |
| Unique | 40 |
| Duplicates removed | 0 |
| Closed removed | 5 |
| Excluded removed | **0** (callers pass none) |
| Eligible | 35 |
| Ranked | 35 |
| Home returned | **12** |
| Explore returned | **12** (shared pool) |
| Spin primary + alternatives | **1 + 4** |
| Session candidate IDs | 5 |
| topScoreGap (#1 vs #2) | **1** (near-equal top) |
| Unique cuisines | 14 |

## Hard limits (classified)
- `maxResultCount: 20` (placesService.ts) — **provider limit set in code**; caps the entire universe.
- `CACHE_TTL_DAYS = 7` — backend cache; static pool for a week.
- `ranked.slice(0,12)` (getNearbyPlaces) — **presentation slice**; 12 is NOT the full pool (pool ≤20).
- `ranked.slice(0,5)` (getSuggestions) — algorithm/presentation.
- session candidatePlaceIds = 5; meals history window = 5.
- **shown/reject exclusion window = ABSENT** (accidental/missing).

## Pools per surface
- **Home Nearby + Explore**: shared `nearbyPlacesProvider → getNearbyPlaces` (same 12).
- **Home AI Pick + Spin**: `getSuggestions` (preview / spin).
- `nearbyPlacesProvider` is not autoDispose (keyed on radius+mood); rebuilds on radius/mood change, else cached.

## Is "12" the full pool? — No.
12 is a **presentation slice**. The effective unique universe is `maxResultCount=20` minus closed/filtered (~15–18 typical). So the pool itself is small (provider cap), and only 12 are shown.

## Weights (DEFAULT_WEIGHTS)
budget 1.0 · distance 1.0 · rating 0.8 · variety 0.6 · mood 1.0 · userPreference **1.2** (dominant). Rating uses log10 confidence; historyPenalty 0.5 (meals only).

Full evidence: `reports/algorithm2_candidate_funnel.json`, `algorithm2_hard_limits.json`.
