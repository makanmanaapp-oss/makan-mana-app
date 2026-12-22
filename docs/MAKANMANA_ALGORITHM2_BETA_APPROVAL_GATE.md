# Algorithm 2 — Beta Approval Gate (Phase 2.5)

Public Algorithm 2 is **OFF by default**. No percentage cohort activates without explicit owner approval. This document is the gate.

## Preconditions before ANY live percentage (all must be YES)
1. Resolver + config unit tests pass (16/16 rollout, backend green).
2. `getSuggestions.rollout` telemetry verified live on device (owner=owner_internal, enabled, anon cohortId, emergencyLegacy=false). ✔ captured.
3. Public isolation proven: normal (non-owner) account resolves legacy (livePercent=0, allowlist empty). Unit-proven (P3/P6); multi-account device proof = PENDING.
4. Safety parity confirmed (allergy/halal identical across groups). ✔ (safety before scoring, cohort-independent).
5. Privacy confirmed: no UID, no health/allergy/wallet/precise-location in rollout analytics. ✔.
6. Rollback runbook validated (module + emergency precedence). ✔ unit (P8/P9); live drill = env+redeploy, documented.
7. Cost guardrails in place; provider caps ≤3/≤8 unchanged. ✔.
8. Shadow observation window (≥30 min on approved test accounts) reviewed. PENDING (no shadow users yet).

## Activation procedure (owner-gated, do NOT perform without written owner approval)
1. Owner approves in writing (this doc + target percent).
2. Set `ALGO2_ROLLOUT_SALT` (stable), then `ALGO2_ROLLOUT_SHADOW_PERCENT` first (shadow before live).
3. Observe shadow ≥30 min → review shadow report.
4. Only then set small `ALGO2_ROLLOUT_LIVE_PERCENT` (e.g. 1–5%), redeploy getSuggestions.
5. Monitor safety auto-stop + cost; expand gradually; emergency legacy on any breach.

## Current decision
**HOLD at 0% public.** owner_internal + shadow-capable framework LIVE and safe. Live percentage NOT activated (per directive). Awaiting owner approval + multi-account QA + shadow window.
