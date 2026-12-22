# Algorithm 2 — Cost Controls (Phase 2.5)

## Limits (bounded, cannot be raised beyond safe defaults)
- provider query cap per request: ≤3 (config-validated; >3 → invalid config → legacy).
- provider query cap per session: ≤8.
- expanded-pool cold-cache: ≤3 ring searches (existing planProviderQueries).
- Firestore event write cap per logical action: 1 (append-only; brain dedupes via lock).
- recalc throttle: 30s + 60s per-user lock (Phase 2.4).
- shadow calculation: reuses the already-fetched candidate pool → 0 extra provider call.
- daily shadow sample cap + logging sampling: documented; shadow only for approved test accounts.

## Guarantees
- warm expanded-pool request → 0 provider query (7-day cache).
- stored alternative (Reject/Next) → 0 provider query, rankingExecuted=false (Phase 2.2D).
- shadow mode reuses existing candidate pool → no duplicate provider query.
- request stops safely when a cost cap is reached (fallback to fewer candidates / dummy, honest).

## Diagnostics (owner-only)
costGuardTriggered, providerCalls, firestoreReadsEstimated, firestoreWritesEstimated, shadowSkippedReason (surfaced in canonicalDiagnostics/logs; no sensitive data).

## Spin quota
UNCHANGED. Rollout does not alter Spin quotas. Shadow does not consume quota twice (shadow users are legacy for output + quota).
