# Algorithm 2 — Shadow Privacy (Phase 2.5C)

Shadow telemetry is **aggregate-only**. No identity, no location, no health/wallet data.

## Emitted (log `getSuggestions.shadowComparison`)
Anonymous `cohortId` (sha256 hash, NEVER the UID) · `rolloutVersion` · `scoringVersion` ·
`mode=percentage_shadow` · counts/ratios/booleans (candidateCount*, overlap*, top*Agreement/
Overlap, rankCorrelation, empty flags, safetyFilteredCountAlgorithm2) · `algorithm2TopScore`
(number) · latencies · success/skipped/reason/errorCode.

## NEVER stored / logged
- full UID
- restaurant names
- raw place IDs in metrics (place IDs are **sha256-hashed to 16 hex** for overlap math and
  only the hashes/counts survive; raw IDs never leave the function)
- exact GPS / coordinates
- raw allergy / dietType / halal profile
- health / fitness raw data
- wallet transactions / balances
- raw Food Memory profile
- auth token / request payload

## Enforcement
- The engine returns only hashed IDs + aggregate metrics (test P1: every id is `^[0-9a-f]{16}$`,
  never `s_*`; metrics contain no raw string IDs).
- The callable log spreads `shadow.metrics` (counts only) — it does NOT log
  `algorithm2RankedCandidateIdsHashed`.
- `maskForLog` is used elsewhere; shadow never logs `recCtx` raw.

## Storage
Cloud Logging only (no Firestore doc) → no new collection, no rules change. Log retention
follows the project's default Cloud Logging retention. `cohortId` is anonymous and not
reversible to a UID without the server salt (which is not logged).
