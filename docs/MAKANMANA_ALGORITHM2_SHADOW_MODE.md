# Algorithm 2 — Shadow Mode (Phase 2.5)

Shadow compares legacy vs Algorithm 2 WITHOUT changing user output.

## Rules
For `percentage_shadow` users:
1. User receives LEGACY output only (`decision.enabled=false`).
2. Algorithm 2 may compute a shadow ranking from the SAME already-fetched candidate pool.
3. Shadow MUST NOT: consume Spin quota twice, call the provider twice, mutate session state, write reject memory, create visible suggestions, train AI Brain, update Food Memory, change canonical records.
4. Shadow calculation is skipped when it would add provider cost (reuses the pool already fetched for legacy).

## Metrics (aggregate-safe only)
candidate overlap, top-1 agreement, top-5 overlap, rank correlation (where valid), safety-filter count, empty-result difference, latency delta, fallback reason, algorithm/scoring versions. **No candidate names, no exact location, no UID.**

## Implementation
The decision carries `shadowEnabled`. When true, the callable ranks the same `candidatesSource` with the unified pipeline (pure, in-memory) and logs a `getSuggestions.shadow` comparison — the user still receives the legacy `outCandidates`. No second Firestore session write, no provider call (pool reused), no brain training. Shadow failure is caught and never affects the user response.

## Current state
No shadow users in production (allow-list empty, percentage 0). Shadow logic is unit-tested and enabled only for explicitly approved test accounts (cohort=beta_shadow). Daily shadow sample cap + logging sampling documented in COST_CONTROLS.
