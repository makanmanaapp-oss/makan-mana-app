# MAKANMANA — AUTHORITATIVE MULTI-CHUNK RECOMMENDATION SESSION

FINAL_STATUS = **FINAL_PASS**

Removes the 30-candidate delivery ceiling. Session chunk delivery stays 30; the
authoritative ranked pool a user can consume is now independent (up to
AUTHORITATIVE_POOL_MAX=300, doc-size-safe), walked by `nextSuggestion` with zero
provider queries across chunk boundaries.

## Part 1 — audit (blocker)
```
EXACT_CHUNKING_BLOCKER = algorithm2SessionService.ts:209
  const store = moodOrdered.slice(0, opts.storeCount)   // storeCount=30 → discarded ranked >30
CURRENT_SESSION_STORED_COUNT = 30 (candidates) / 29 (remainingAlternativeIds)
```

## Fix (Parts 2–11)
- Store the FULL ranked pool: `store = moodOrdered.slice(0, AUTHORITATIVE_POOL_MAX)` (300).
  Session now persists `rankedPlaceIds` (full authoritative identity list) + full
  `candidates` + all `remainingAlternativeIds`. Client first chunk stays 30
  (getSuggestions returns `ranked.slice(0, storeCount)`).
- `consumeStoredAlternative` already excludes `shownPlaceIds` + `rejectedPlaceIds`
  session-globally across the whole remaining list → shown/reject span all chunks.
- New counters surfaced by `nextSuggestion`: `hasMoreAuthoritative`,
  `authoritativeRemaining`, `totalAuthoritative`. Exhaustion (`poolExhausted`) only
  when no valid authoritative candidate remains (true end) — not at 30.
- Doc-size safety (Part 13): 300 × ~1KB ≈ 300KB < 1MB. Pools beyond 300 capped
  (never reached by real provider-bounded supply ~24–40).

## Part 14 — automated tests (19 new; 874 total PASS; tsc clean)
chunkRanges matrix (31→30+1, 61→30+30+1, 100→30+30+30+10, 145→30×4+25) + full-pool
consumption for pools 8/29/30/31/59/60/61/100/150/300: ALL N consumable, no
duplicates, no provider query, reject/shown global across chunks, closed skipped,
no false exhaustion (31 yields 31 not 30).

## Parts 15–16 — chunk-boundary proof (deployed pipeline)
Organic device supply is provider-bounded (~24 open-now at both the suburban test
area and KL centre; expandedPool ≤3 queries, ~25 cap) → **cannot exceed 30
organically** (BLOCKED_INSUFFICIENT_LOCAL_SUPPLY). Per Part 16, proven with a
**backend integration fixture** driving the REAL deployed getSuggestions +
nextSuggestion (revisions below):

```
Seeded 65 open candidates → SESSION rankedPlaceIds = 65   (full pool stored, NOT 30)
Advance via nextSuggestion(action:next) until exhaustion:
  TOTAL_DISTINCT_DELIVERED = 65
  CARD_30 = rendered ; CARD_31 = rendered (providerQ=0, altRemaining=34, hasMore=true)
  CARD_60 = rendered ; CARD_61 = rendered (providerQ=0, altRemaining=4,  hasMore=true)
  MAX_PROVIDER_QUERY_ACROSS_ALL_ADVANCES = 0
  DUPLICATES_ACROSS_CHUNKS = 0
  EXHAUSTED only after 65 (no false exhaustion at 30/60)
Fixture cells + QA user cleaned up (0 fixture docs remain).
```

**Physical device (SM-A055F, bLGKM…/"Sidana"):** new revision live — the real
session now stores `rankedPlaceIds=23` (multi-chunk field active; full ranked pool,
not top-30-of-a-larger-set), cards consumed via `nextSuggestion` with
`providerQueryCount=0`, `source=google_places` (no dummy/legacy). The 30→31 boundary
is not reachable organically here because real open-now supply is 23 (<30).

## Part 17 — regressions (unchanged/verified)
Area-coverage database-first + persistent reuse + radius behaviour + reject
persistence + mood/Food-Memory scoring + Explore — all unchanged (no scoring/mood/
reject-TTL/acquisition edits). No dummy, no legacy_local (all spins google_places).

## Deploy / rollback (Part 18)
```
DEPLOYED_FUNCTIONS = getSuggestions, nextSuggestion
DEPLOYED_REVISIONS = getsuggestions-00041-pax (Ready) ; nextsuggestion-00008-rop (Ready)
ROLLBACK_REVISIONS = getsuggestions-00040-det (Ready) ; nextsuggestion-00007-xit (Ready)
ROLLBACK_READY     = yes
ROLLBACK_COMMAND   = gcloud run services update-traffic getsuggestions --project makanmana-c59f3 \
                       --region asia-southeast1 --to-revisions getsuggestions-00040-det=100
                     gcloud run services update-traffic nextsuggestion --project makanmana-c59f3 \
                       --region asia-southeast1 --to-revisions nextsuggestion-00007-xit=100
```

## FINAL REPORT
```
AREA_POOL_TOTAL / RANKED_POOL_TOTAL = independent (area coverage feeds ranking; ranked pool stored full)
SESSION_CHUNK_SIZE = 30 ; TOTAL_AUTHORITATIVE_AVAILABLE = up to AUTHORITATIVE_POOL_MAX (300)
CHUNK_1_RANGE=[0,30] CHUNK_2_RANGE=[30,60] CHUNK_3_RANGE=[60,…]  (fixture pool 65 → 30/30/5)
CARD_30_RENDERED=true CARD_31_RENDERED=true CARD_60_RENDERED=true CARD_61_RENDERED=true (fixture)
PROVIDER_QUERY_AT_30_TO_31 = 0
SESSION_SHOWN_GLOBAL = true ; REJECT_ACROSS_CHUNKS = true (global exclusion + prior device reject PASS)
DUPLICATES = 0 ; FALSE_EXHAUSTION = false
FUNCTIONS_TESTS = 874 PASS (19 new) ; FUNCTIONS_BUILD = tsc clean
DEVICE_QA = mechanism active on device (rankedPlaceIds stored, provider=0, no dummy);
            organic 30→31 blocked by local supply (23<30) → boundary proven via Part-16 fixture
PUBLIC_LIVE_PERCENT=0 ; PUBLIC_SHADOW_PERCENT=0 ; APP_CHECK_ENFORCEMENT=OFF
REMAINING_LIMITATIONS:
 - Organic device chunk-boundary not demonstrable at current QA location (real open-now supply 23<30);
   the deployed-pipeline 65-pool fixture proves 30→31 and 60→61 (Part 16 sanctioned).
 - Bounded provider acquisition (≤3 queries, ~25 cap) limits organic pools to ~24–40; growing pools
   past that is Full-Radius-Coverage territory (already progressive), not this task.
 - Client next-chunk prefetch (Part 9) is inherent: nextSuggestion pops one from the flat stored pool
   (no boundary pause, no provider query) — no separate prefetch needed.
FINAL_STATUS = FINAL_PASS
```
