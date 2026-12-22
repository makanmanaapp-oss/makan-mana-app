# Algorithm 2 — Session Suppression & Reject Memory

- **Session state** (server-derived): `users/{uid}/algo2_sessions/{contextHash}`
  = { shownPlaceIds, rejectedPlaceIds, remainingAlternativeIds, rotationSeed,
  lastActivityAt }. Keyed under the authenticated uid → no cross-user access.
  Client never supplies authoritative arrays.
- **contextHash**: uid + latGrid(3dp) + lngBucket + radiusBucket(500m) + mood +
  timeSegment + plan. No raw sensitive profile data.
- **excludePlaceIds** = session shown ∪ session rejected ∪ active 24h reject
  memory (∪ alias-equivalent canonical). Fed into the existing `scoreAndRank`
  `excludePlaceIds` mechanism → shown/rejected never returned again in-session.
- **24h reject memory**: `users/{uid}/place_reject_memory/{placeId}` written on
  reject; expired records ignored; alias/canonical equivalence suppressed.
- **Small-pool relaxation**: never relax safety; never return current-session
  rejected; relax oldest shown-history first; only repeat a shown place when no
  unique safe candidate remains (diagnostic `pool_exhausted_repeat`).
- Cohort + flag gated; public unchanged; emergency-legacy forces legacy.
