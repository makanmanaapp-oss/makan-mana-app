# Phase 2.20A — Rollback Validation (metrics-only)

Enforcement is already OFF, so **no production rollback is executed**. This validates the rollback
path is available and safe.

## Validated rollback levers (none needed now)
1. **Function flag:** `enforceAppCheck:false` / unset `CORRECTION_ENFORCE_APP_CHECK` → instant.
2. **Console:** flip App Check enforcement OFF per product (Functions/Firestore/Storage) — no deploy.
3. **Client:** bootstrap already fails safe (monitoring); revert client activation ONLY on a severe
   startup regression (not observed).
4. **QA build:** reinstall prior 0.1.5+6 if 0.1.6+7 regresses.
5. **Older versions:** allowed to keep working during investigation (no forced block pre-gate).

## Must NOT do as "rollback"
- Disable Firebase Auth · weaken Firestore rules · expose public data · delete App Check
  registration · create a permanent debug bypass.

## Triggers (for a future enforced stage)
valid users blocked · Play build can't get token · unsupported-device impact · token-refresh
failures · high missing-token rate · callable outage · false beta reject · lost observability ·
privacy regression.

Logging must stay token-free during any rollback.
