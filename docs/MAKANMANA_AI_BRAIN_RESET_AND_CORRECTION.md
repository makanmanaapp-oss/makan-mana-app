# AI Brain Reset and Correction (Phase 2.4)

## Reset (resetUserBrain callable)
1. Deletes LEARNED behaviour only (cuisines, distance, budget, rates, recent lists).
2. PRESERVES safety: `user_profiles` (allergies, halal, diet, budget, favourites) is NOT touched.
3. Marks `supersededBrainVersion`; `brainVersion += 1`.
4. Sets `resetBoundaryMs = now` — future recalculation ignores events/meals before the boundary (pre-reset learning excluded).
5. Writes low-confidence brain (`insufficientData: true`, confidence 0).
6. Idempotent by `actionId` (`lastResetActionId`); rate-limited (30s); audited to `brain_audit/{actionId}`.
7. Client cannot write brain totals (Firestore write:false) — reset only via callable (server-authorized).

## Correction (bounded)
The reset boundary + recompute is the primary correction path; a corrected preference is re-learned only from post-boundary real events. Client never overwrites totals.

## UX (FoodMemoryScreen)
- Honest summary + "still learning" state when confidence < 0.15.
- Refresh (force recalc) + Reset (confirm dialog: allergies, halal and profile stay safe).
- BM/EN/ZH/TA. No technical internals, no medical/personality claims.
