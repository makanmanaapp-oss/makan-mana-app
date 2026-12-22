# MakanMana — Algorithm 2 / Phase 2.1
## Repetition Root-Cause Analysis (why the same restaurants keep showing)

Ranked by severity, each with code evidence. No fix applied in this phase.

## CRITICAL 1 — No shown/rejected suppression across spins
`getSuggestions` writes `session.shownPlaceIds = [primary.placeId]` and
`rejectedPlaceIds = []`, but the **next spin never reads them back**: the
`ScoringContext` passed to `scoreAndRank` has **no `excludePlaceIds`**. The
mechanism exists (`scoreAndRank` honours `excludePlaceIds` — baseline test 8) but
is never wired. Result: every spin re-ranks the same pool and returns the same
deterministic primary.

## CRITICAL 2 — Tiny static candidate universe
`searchNearby` sets `maxResultCount: 20` and caches for **7 days**. So a location
has ≤20 unique candidates for a week. Small pool + deterministic ranking =
inevitable repetition.

## HIGH 3 — Deterministic sort, no rotation / tie-break
`scoreAndRank` ends with `.sort((a,b) => b.score - a.score)`. Baseline test 5:
identical context → identical order every call. `topScoreGap = 1` (fixture) means
the top places are near-equal, yet the same one always wins (no rotation among
ties).

## HIGH 4 — Diversity/history keyed on meals, not the session
`variety` penalty uses `lastCuisines` (from meals); `historyPenalty` (0.5) uses
`recentPlaceIds` (last 5 **meals**). Nothing penalizes a place shown *this
session* — so browsing/spinning doesn't diversify.

## MEDIUM 5 — Home Nearby & Explore share one 12-pool
Both consume `nearbyPlacesProvider → getNearbyPlaces`, so the same 12 appear on
both surfaces.

## MEDIUM 6 — `userPreference` weight dominant (1.2)
Favorite cuisines persistently float to the top.

## LOW 7 — `nearbyPlacesProvider` not autoDispose
Cached until radius/mood change or explicit invalidate; compounds the 7-day
backend cache staleness.

## Not a cause
Alias/branch duplication is handled by canonical identity (Algorithm 1); in the
legacy path distinct branches survive (baseline test 16). Safety filters
(allergy/halal/diet) are active and must stay (tests 14–15).

## The one-line summary
**Small provider-capped pool (20) + week-long cache + deterministic ranking with
no session-level shown/rejected suppression and no rotation** ⇒ the same top
places every time. Full evidence: `reports/algorithm2_repetition_analysis.json`.
