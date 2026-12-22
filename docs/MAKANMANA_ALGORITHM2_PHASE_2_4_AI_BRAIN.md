# MakanMana Algorithm 2 — Phase 2.4 AI Brain / Food Memory Learning Loop

Owner/internal cohort. Public legacy. App Check OFF. **No automatic global weight tuning.**

## The loop
```
user action → append-only validated event (events/{id}, client-sanitized, server-consumed)
  → immediate session/reject update (Reject/Next, 2.2D — unchanged)
  → controlled recalculateUserBrain (per-user LOCK + throttle + idempotent)
      → pure computeBrain(events 30d + meals 60d, decay, bounded formulas)
      → user_brain_profiles/{uid} write with brainVersion++
  → getSuggestions hydrates brainVersion → contextHash includes brainVersion
      → NEW session uses new brain; active session finishes on its version
  → later ranking reflects learned signal (when confidence/evidence sufficient)
```

## Modules
| Piece | Responsibility |
|---|---|
| `functions/src/domain/aiBrain/brainCalculator.ts` | PURE, tested. Real-event filter, decay, bounded formulas, confidence, brainVersion, reset boundary |
| `functions/src/callable/recalculateUserBrain.ts` | I/O + per-user lock (60s) + throttle (30s) + observability |
| `functions/src/callable/resetUserBrain.ts` | Reset learned behaviour; preserve safety; boundary; idempotent; audit |
| `sessionEngine.computeContextHash` | Now includes `brainVersion` (bv) → context invalidation |
| `user_brain_service.dart` | Client recalc + `resetFoodMemory` |
| `FoodMemoryScreen` | Honest summary + "still learning" + Reset action |

## Versions
- `BRAIN_SCHEMA_VERSION = 2` (adds brainVersion + decay + reset boundary + privacyVersion).
- `brainVersion` monotonic, +1 per successful recalc or reset.
- `PRIVACY_VERSION = 1`.

## Guarantees
- Duplicate/mock/sample/offline events never train (server `realEventExclusionReason`).
- One action → low confidence (saturation `1-exp(-signals/22)`); repeated evidence → higher.
- Decay (`0.5^(ageDays/halfLife)`; event 14d, meal 30d) → newer matters more; old cannot dominate.
- Declared allergy/halal/profile NEVER stored in brain (safety cannot be learned away).
- Client cannot write brain totals (Firestore `write:false`; server Admin SDK only).
- No production scoring-weight is auto-tuned by the brain.

See companion docs: EVENT_CONTRACT, FORMULAS, PRIVACY, RESET_AND_CORRECTION, ROLLBACK.
