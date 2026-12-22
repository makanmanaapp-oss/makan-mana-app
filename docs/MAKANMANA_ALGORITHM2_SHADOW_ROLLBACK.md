# Algorithm 2 — Shadow Rollback (Phase 2.5C)

Shadow is OFF for the public by default and trivially disableable.

## What turns shadow ON
- a member with `cohort=beta_shadow, enabled=true, not expired` → `percentage_shadow`, OR
- `ALGO2_ROLLOUT_SHADOW_PERCENT > 0` (default 0) with a salt set.

## Disable shadow (any of)
1. **Remove membership** — delete `algorithm_rollout_members/{uid}` (server-only). Next
   request → legacy, no shadow. (Proven live: add→percentage_shadow, remove→legacy.)
2. **Set `ALGO2_ROLLOUT_SHADOW_PERCENT=0`** (default) — no percentage shadow.
3. **Global emergency** `ALGO2_EMERGENCY_LEGACY=true` — resolver returns `emergency_legacy`,
   `shadowEnabled=false` for everyone (test R4).
4. **Module kill** — the shadow block is additionally gated `if (rollout.shadowEnabled)`;
   emergency/invalid-config force `shadowEnabled=false` (fail-closed).

## Code rollback
Shadow is isolated in `shadowComparison.ts` + one guarded block in `getSuggestions.ts`.
Reverting = remove the block; legacy/owner paths are unaffected (block is skipped when
`shadowEnabled=false`, i.e. for ALL non-shadow users).

## Safety
- No shadow write exists → nothing to clean up on rollback.
- Removing shadow never affects the visible response (it was always legacy).
- No Firestore telemetry doc (Cloud Logging only) → no orphaned data.

## Effective
Next request. No redeploy needed for membership/percentage changes; a redeploy of
`getSuggestions` only if the code block itself is reverted.
