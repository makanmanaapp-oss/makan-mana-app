# MakanMana — Algorithm 2 / Phase 2.2 Implementation

Status: **PARTIAL PASS** (per directive). The repetition core — session
suppression, 24h reject memory, session-seeded rotation, cuisine diversity, and
spin storing 8 — is **implemented, tested, and deployed live for the owner
cohort**. Pool expansion (engine ready, live env-limited) and Explore pagination
(backend ready, Flutter load-more UI is a follow-up) remain environment-limited,
with rollback active and public behaviour unchanged.

## What changed (cohort + flag gated; public = legacy, byte-identical)
- `config/algorithm2Flags.ts` — 6 flags + `emergencyLegacy`; env-driven
  (`ALGO2_FLAGS`), OFF by default, gated by cohort. Emergency wins.
- `domain/algorithm2/sessionEngine.ts` (pure) — contextHash, reject-memory expiry,
  `buildExcludeIds`, session-seeded rotation (near-equal band 8 ≈ 0.08), cuisine
  diversity, alternative pick, bounded query planning, pagination. 19 tests.
- `services/algorithm2SessionService.ts` — server-derived session state
  (`users/{uid}/algo2_sessions/{contextHash}`) + 24h reject memory
  (`users/{uid}/place_reject_memory/{placeId}`); `rankWithAlgorithm2` (uses the
  existing `excludePlaceIds` mechanism — **scoring weights unchanged**).
- `callable/getSuggestions.ts` — cohort+flag: exclude shown/rejected + rotation +
  diversity + store 8; quota/session/canonical-overlay preserved.
- `callable/submitFeedback.ts` — reject writes 24h reject memory (cohort+flag).
- `callable/getNearbyPlaces.ts` — optional `cursor` → Explore pagination over the
  ranked pool (cohort+flag; cache-first, 0 provider calls); public unchanged.

## Deployed
getNearbyPlaces, getSuggestions, submitFeedback (asia-southeast1, ACTIVE). Env
`ALGO2_FLAGS=all` → cohort only. submitPlaceCorrection + others untouched.

## Proven (real Firestore, throwaway uid, cleaned)
spin1 primary `p_24` → spin2 primary `p_21` (**different**); spin1's primary
**excluded** from spin2 (excludedShownCount 1); rotation applied; reject memory
written. Backend 607/44/147, tsc 0.

## Scope honesty
No scoring-weight change. No public rollout. No extra migration. App Check OFF.
No Play upload. Rollback: `ALGO2_EMERGENCY_LEGACY=true` or clear `ALGO2_FLAGS`.
