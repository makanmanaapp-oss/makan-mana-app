# Algorithm 2 — Shadow Invariants (Phase 2.5C)

For EVERY shadow request these MUST hold (enforced by construction + tests):

| Invariant | Value | How guaranteed |
|---|---|---|
| visibleResponse == legacyResponse | equal | shadow runs after legacy `ranked`, only reads; does not touch `outCandidates` |
| additional provider discovery calls | 0 | engine calls only `rankUnified` (pure); reuses `candidatesSource` |
| additional Place Details calls | 0 | no hydration in engine |
| additional Spin quota reservation | 0 | engine never calls `reserveSpin`; `quotaReservationAllowed=false` |
| Algorithm 2 session writes | 0 | engine writes nothing; `sessionWriteAllowed=false` |
| reject-memory writes | 0 | `rejectMemoryWriteAllowed=false` |
| suggestion shown/action training events | 0 | `eventTrainingAllowed=false` |
| AI Brain recalculation triggers | 0 | engine does not call recalc |
| Food Memory writes | 0 | `foodMemoryWriteAllowed=false` |
| meal writes | 0 | no meal path in engine |
| canonical migration/publication writes | 0 | `canonicalWriteAllowed=false` |
| user-facing Algorithm 2 diagnostics | 0 | shadow diagnostics never added to response; `enabled=false` so no canonicalDiagnostics |
| shadow failure impact on user response | 0 | try/catch in callable + engine; timeout → skip |

## Execution mode gate
`shadow_read_only` permissions set every write flag to `false`. `assertShadowAllows`
throws `ForbiddenShadowOperationError` if any write is attempted. Verified by tests
D1–D4 (all 8 write ops denied under shadow, allowed under live).

## Runtime guarantee
The engine's only side-effect-free call is `rankUnified`. It does not import
`db`, `searchNearby`, `reserveSpin`, `rankWithAlgorithm2`, `logEvent`, or any
canonical writer. There is therefore no code path from shadow to a mutation.

## Tests
INV1 (no input mutation), G2 (failure caught), C1–C5/G1 (safe skips), plus the
26-test suite `shadowComparison.test.ts`. Backend 740 pass.
