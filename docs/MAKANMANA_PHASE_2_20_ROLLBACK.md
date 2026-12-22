# Phase 2.20 — App Check Rollback Design

## Rollback methods (fast → full)
1. **Per-function:** set `enforceAppCheck:false` (or unset `CORRECTION_ENFORCE_APP_CHECK`) and
   redeploy that function — instant relief, no auth/rules touched.
2. **Console:** flip enforcement OFF per product (Functions/Firestore/Storage) in the Firebase
   App Check console (no code deploy).
3. **Client provider revert:** the bootstrap already fails safe (monitoring); no client change is
   needed to roll back — enforcement lives server/console-side.
4. **QA access:** keep registering debug tokens so internal QA is never blocked during staged
   enforcement.

## Rollback triggers
valid users blocked · Play build cannot obtain a token · unsupported-device impact · token-refresh
failures · large missing-token rate · production callable outage · false rejection of beta users ·
loss of observability · privacy regression.

## Rules
- **Never** disable Firebase Authentication or Firestore rules as a "rollback" — App Check is
  additive; auth+rules remain the primary protection.
- **No permanent insecure bypass.** Any emergency bypass must be time-boxed and observable.
- Older app versions that predate App Check: gate enforcement behind a **minimum app version** so
  old clients are not hard-blocked without a forced-update path.

## Independence
App Check rollback is independent of the Algorithm 2 kill-switches
(`ALGO2_EMERGENCY_LEGACY`, membership removal) and does not affect rollout percentages.
