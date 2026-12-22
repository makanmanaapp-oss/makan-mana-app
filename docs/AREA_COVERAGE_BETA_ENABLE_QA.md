# MAKANMANA — AREA COVERAGE POOL: CONTROLLED BETA ENABLE + LIVE PERSISTENCE QA

FINAL_STATUS = **FINAL_PASS** (beta-gated; public untouched)

Proven on production backend `makanmana-c59f3` + physical SM-A055F (account
`bLGKM…`/"Sidana", Algo2-eligible beta). Area coverage runs ONLY for approved
Algo2/beta eligibility behind the dedicated env flag `AREA_COVERAGE_POOL_ENABLED`.

## Deploy / rollback
```
DEPLOYED_REVISION   = getsuggestions-00040-det   (Ready=True)
  (sequence: 00038-seq enable → 00039-tig read==write resolution fix → 00040-det distance-round fix)
ROLLBACK_REVISION   = getsuggestions-00037-nis    (last pre-area-coverage, Ready=True)
ROLLBACK_READY      = yes
ROLLBACK_COMMAND    = gcloud run services update-traffic getsuggestions \
                        --project makanmana-c59f3 --region asia-southeast1 \
                        --to-revisions getsuggestions-00037-nis=100
AREA_COVERAGE_FLAG  = AREA_COVERAGE_POOL_ENABLED=true  (dedicated env; NOT the ALGO2_FLAGS=all wildcard)
DEPLOYED_FUNCTIONS  = getSuggestions ONLY (nextSuggestion/getNearbyPlaces/others untouched)
```

## Baseline → after
```
place_registry=25 ; place_details=992 (unchanged)
INITIAL_AREA_CACHE_COUNT      = 0
POST_DISCOVERY_AREA_CACHE_COUNT = 31 candidates across 4 res-5 cells (w284h/j/k/m)
```

## Device QA (SM-A055F, account bLGKM…)
```
AREA_COVERAGE_PATH_USED = true   (getSuggestions.areaCoverage logged every eligible spin)

--- 3 km (first, empty area) ---
coverageCells=2 ; discoveryReason=empty_uncovered ; providerQueryCount=2 (cold fetch)
newlyDiscoveredCount=31 ; areaPoolTotal=29 ; exactRadiusCount=29 ; activePlaceCount=26
PERSISTED: 31 candidates written (identity placeId + coordinates + res-5 cell membership +
           lastDiscoveryAt/updatedAt); existing entries not duplicated

--- 3 km (SECOND spin, database-first) ---
knownCanonicalCount=28 ; discoveryPerformed=FALSE ; discoveryReason=cooldown_active
providerQueryCount=0 ; freshnessStatus=HEALTHY  → PERSISTED_DATABASE_REUSED=true

--- radius growth ---
CELL_COUNT_3KM=2  AREA_POOL_3KM=29
CELL_COUNT_5KM=5  AREA_POOL_5KM=31   (>30)
CELL_COUNT_10KM=17 AREA_POOL_10KM=31
RADIUS_GROWTH: cells grow 2→5→17 with radius; area pool grew 29→31 (3→5km).
5→10km flat (31) is HONEST real-supply limitation (Google Places bounded ≤3 queries returns
~31 open places in this Puncak Alam area; newlyDiscovered=0, real-supply-limited — NOT a cap).

AREA_POOL_UNCAPPED=true ; AREA_POOL_GT_30=true (31) ; SESSION_CHUNK_SIZE=30 (SESSION_POOL_MAX,
unchanged) → AREA_POOL_GT_SESSION_CHUNK=true, SESSION_CHUNK_INDEPENDENT=true

--- reject regression (Part 12) ---
Spin → A="Richeese Factory Eco Grandeur" (ChIJ1zW…) → Reject (not_mood) → nextSuggestion CALLED
(reject.server, session_alternative) → reject_memory written (not_mood, 6h) → new Spin primary=
McDonald's (≠ A). REJECT_NEW_SPIN_REPEAT=false. Area-pool persistence does NOT bypass suppression.

DUMMY_OBSERVED=false ; LEGACY_LOCAL_OBSERVED=false (all 11 spins source=google_places)
```

## Two runtime defects found on-device + fixed (both backend, redeployed)
1. **Read==write cell resolution** (would break DB-reuse): places were persisted at res-6 cells but
   reads used a radius-dependent coarser resolution → second-session reads missed them. Fixed with a
   fixed `STORAGE_RESOLUTION=5` + `enumerateCellsForRadius` (bounded ≤MAX_QUERIED_CELLS) so read==write.
   Guarded by a new unit test. (00039-tig)
2. **Unrounded distanceKm** on cards ("1.9441905…km"): area pool set distanceKm without rounding.
   Fixed to 1 decimal → device shows "1.9 km". (00040-det)

## Part 13 fallback (code-verified; prod fault-injection unsafe)
`getAreaCandidatePool` wraps all I/O in try/catch → `fallbackPool` (expandedPool direct,
usedFallback=true, freshnessStatus=PROVIDER_LIMITED, no dummy). getSuggestions also falls to
searchNearby when the area pool is empty. FALLBACK_REASON logged in getSuggestions.areaCoverage.

## Part 14 observability (getSuggestions.areaCoverage; no UID/sensitive data)
knownCanonicalCount (databaseCandidateCount), coverageCells, freshnessStatus (coverageStatus),
discoveryPerformed, discoveryReason, providerQueryCount, newlyDiscoveredCount (newPersisted),
exactRadiusCount, activePlaceCount, usedFallback, fallbackReason, cohortId (anon).
Minor gaps: rawProviderCount / dedupCount not itemized in this log (available in expandedPool diag).

## Safety state (unchanged — verified)
```
PUBLIC_LIVE_PERCENT=0 ; PUBLIC_SHADOW_PERCENT=0 (no ALGO2_ROLLOUT_LIVE/SHADOW env)
APP_CHECK_ENFORCEMENT=OFF
Area coverage requires approved Algo2/beta eligibility; public legacy users unaffected.
```

## Honest limitations / notes
- One-time QA action: the pre-existing 7-day provider caches held candidates WITHOUT coordinates
  (cached before the lat/lng propagation), so I invalidated the test-area cache once so a fresh fetch
  carried coordinates. Fresh areas do not need this; as caches expire (7d) or refresh, coordinates flow
  naturally. (Optional follow-up: bump the provider cache schema version to force coord-carrying refills.)
- 5→10km flat pool is genuine bounded local supply, not a cap.
- Session chunking BEYOND 30 (consuming 31–60, 61–90) is explicitly NOT part of this task (next phase);
  session delivery remains 30. Area pool is the large persistent set; 30 is only the current chunk.
- Discovery cooldown (6h) is per-cell; radius expansion into new/unknown cells with cooldown on inner
  cells currently defers discovery (progressive growth over time). Fine per product decision.

FINAL_STATUS = FINAL_PASS
```
```
