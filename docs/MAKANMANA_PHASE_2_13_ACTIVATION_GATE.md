# Phase 2.13 — Wave_2 Activation Gate

**This phase does NOT activate Wave_2.** This gate defines exactly what must be true before the
owner runs a separate, explicit activation.

## Gate classification (current)

### Result: **BLOCKED_NO_TESTERS**
Fewer than 5 proposed external testers currently exist (**named external testers = 0**). All other
planning artifacts are ready. The plan is complete; **activation is blocked on the owner naming
approved external testers.**

## Readiness checklist
| # | Requirement | Status |
|---|---|---|
| 1 | ≥5 proposed external testers exist | ❌ **0 named** → BLOCKED |
| 2 | Consent workflow ready | ✅ TESTER_CONSENT.md |
| 3 | Owner approval mechanism defined | ✅ (see below) |
| 4 | Account + plan coverage documented | ✅ matrix defined; Plus = BLOCKED_NO_ACCOUNT |
| 5 | Safety runbook ready | ✅ SAFETY_RUNBOOK.md |
| 6 | Monitoring plan ready | ✅ monitoring report (no instrumentation REQUIRED_BEFORE) |
| 7 | Expiry duration defined | ✅ 7–14 day window, expiry = activation + 21d |
| 8 | Rollback procedure ready | ✅ emergency env + per-account removal (proven) |
| 9 | No unresolved critical blocker | ✅ none technical (only tester-recruitment gap) |

**→ Becomes `READY_FOR_OWNER_APPROVAL` the moment requirement #1 is met** (owner names ≥5 external
testers who have consented), with all others already ✅.

## Owner approval mechanism (defined, not executed)
When ≥5 consented external testers exist, activation is a **single explicit owner-approved step**:
1. Owner provides the **named/labelled tester list** + confirms each has **AGREED** consent.
2. Owner gives **written activation approval** (as in Phase 2.6) naming the exact accounts.
3. Operator runs the existing `functions/scripts/phase26_beta_activate.js`-style grant with
   `cohort=beta_allowlist`, `betaWave=wave_2`, `rolloutVersion=r2`, `reason=phase_2_13_external_beta`,
   `expiresAt = activation + 21 days`, for **only** the approved accounts.
4. Record activation server timestamp; begin the 7–14 day window.

## Hard constraints at activation (future, separate)
- Public live% and shadow% **remain 0**. App Check enforcement stays OFF unless separately decided.
- Diagnostics stay hidden for external testers. No owner/admin privileges granted.
- Wave_1 accounts (df2nhV, mYGira) **must not** be silently counted as external testers.
- No scoring/mood/brain formula change. No canonical migration. No Play upload.
- Cohort size **≤10** for the first external wave.

## Other gate states (for reference)
- `BLOCKED_CONSENT` — testers proposed but consent not obtained.
- `BLOCKED_MONITORING` — critical safety monitoring missing (currently **not** the case; safety
  logs work).
- `HOLD` — planning incomplete / dependency open.
- `READY_FOR_OWNER_APPROVAL` — all 9 checklist items ✅.
