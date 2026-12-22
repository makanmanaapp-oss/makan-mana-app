# Phase 2.16A-D — Rollback Plan

## Rules
- Roll back by re-releasing the prior `firestore.rules` (the 2.15A-D version WITHOUT
  `fitProfileInBounds`) via `firebase deploy --only firestore:rules`.
- **Rollback must NOT reintroduce cross-UID access** (keep `isOwner`) and must NOT knowingly permit
  impossible-profile corruption — prefer fixing forward. The prior rules still deny cross-UID; they
  simply lack the numeric bounds (the pre-2.16A behavior).
- Keep the `scan_saves` deny (2.15A-D) intact in any rollback.

## Client
- Reinstall prior QA build **0.1.4+5** if required (`adb install -r`). No Play rollback (no upload).
- The 0.1.5+6 build was not installed this phase, so there is nothing to revert on-device yet.

## Triggers
valid profiles cannot save · Sport Mood partial merge breaks · cross-UID access appears · Weekly
Report crashes · sample data reappears · real Fit data disappears · account mixing · major startup
regression.

## Independence
This rollback is independent of the Algorithm 2 kill-switches (`ALGO2_EMERGENCY_LEGACY`, membership
removal), which remain available and unaffected.
