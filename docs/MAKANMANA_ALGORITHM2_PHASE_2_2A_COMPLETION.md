# MakanMana — Algorithm 2 / Phase 2.2A Completion

Closes the Phase 2.2 gaps. All cohort-gated; public stays legacy; scoring weights
and mood formulas unchanged; emergency rollback active.

## Gaps closed (proven against real infra)
1. **True alternative queue** — `getSuggestions` now returns a stored alternative
   **directly** via `consumeStoredAlternative` (a Firestore transaction that pops
   the first valid item from `remainingAlternativeIds`), **before** any
   `searchNearby`/`scoreAndRank`. Proof: consume1 `p_20`,
   `responseSource=session_alternative`, `providerQueryCount=0`,
   `rankingExecuted=false`, ≠ primary; consume2 `p_21` (queue advances).
2. **Session lifecycle + rotation** — session doc carries `sessionId`, `startedAt`,
   `expiresAt`, `status`, `rotationSeed`, and stored `candidates` (8). Active
   session reuses id+seed; expired/finalized → new id+seed. Proof:
   `crossSessionRotationDiff=true` (new session reorders near-equal; big gaps
   preserved).
3. **Live expanded pool** — `getExpandedPool` (cohort + `expandedPool` flag):
   cache v3 (`places_pool_v3/{cell}`) first, else ≤3 non-overlapping `searchNearby`
   rings → `mergeDedupe`. Proof (real KL): **36 unique from 40 raw with 2 provider
   calls** — pool > 20, cap ≤3 respected.
4. **Explore pagination** — backend `getNearbyPlaces(cursor)` → `paginateRanked`
   (12/page, `nextCursor`, `endOfResults`, cache-first, 0 provider calls). Flutter
   `ExplorePaginationController` + Explore screen load-more / pull-to-refresh /
   end-of-results / retry; dedupe across pages; concurrent guard. 5 controller
   tests pass. Public (no cursor) → unchanged 12 + endOfResults.

## Deployed
getNearbyPlaces, getSuggestions, submitFeedback (asia-southeast1, ACTIVE).
`ALGO2_FLAGS=all` (cohort-gated → public legacy). No unrelated function changed.

## Regression
Backend tsc 0 · unit 607 · emulator 44 · rules 147. Flutter: 5 new controller
tests + full suite + analyze + debug APK (see final report). Cache v3 collection
`places_pool_v3` is server-only (Admin SDK; client never reads it).

## Safety / scope
No scoring-weight or mood-formula change. Public unchanged (cohort gate). Canonical
stays 25 (no migration). App Check enforcement OFF. No Play upload. Rollback:
`ALGO2_EMERGENCY_LEGACY=true` or clear `ALGO2_FLAGS`.

## Owner device QA (Part F — physical device, owner-run)
Backend deploy is live; **no reinstall needed for Spin behaviour** (server-side),
but reinstall the new debug APK for the Explore load-more UI. Then, signed in as
owner:
- **Home**: 12 initial cards, no duplicate visible cards.
- **Explore**: page 1 (≤12) → Load more → page 2 (different places), no duplicate
  across pages (expandedPool must be populated for >12).
- **Spin** (≥10 actions: Spin/Reject/Next/new session/context change): no
  same-session repeat; rejected place never returns; Next shows
  `responseSource=session_alternative`, `providerQueryCount=0`,
  `rankingExecuted=false` while alternatives remain; a new session rotates at least
  one near-equal result.
- **Non-owner**: unchanged legacy. **Emergency**: set `ALGO2_EMERGENCY_LEGACY=true`
  → immediate legacy.
