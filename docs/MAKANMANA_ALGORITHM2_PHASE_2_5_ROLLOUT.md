# MakanMana Algorithm 2 — Phase 2.5 Controlled Rollout

No algorithm change. Public Algorithm 2 stays OFF by default. App Check OFF. No Play upload. No live public percentage.

## Authoritative resolver
`functions/src/domain/rollout/rolloutResolver.ts` (pure, tested) → one `Algorithm2RolloutDecision` per request. Server-authoritative; the client cannot self-enable.

Precedence (fail-closed):
1. `emergencyLegacy` OR invalid config → `emergency_legacy` (all modules off).
2. owner/internal (claims/ADMIN_UIDS) → `owner_internal` (enabled, diagnostics).
3. allow-list member (server doc, enabled, not expired) → `beta_allowlist` (live) or `percentage_shadow` (cohort=beta_shadow).
4. deterministic bucket(uid+salt) → `percentage_live` if bucket<livePercent; `percentage_shadow` if <live+shadow; else `legacy`.
5. default `livePercent=0` → NO public user gets Algorithm 2.

## Decision fields
enabled, mode, cohortType, cohortId (anon hash, NOT uid), rolloutVersion, assignmentReason, modules{...}, emergencyLegacy, shadowEnabled, diagnosticsAllowed (owner-only), assignedAt, decisionHash, providerCapPerRequest/Session.

## Config (server env, validated, fail-closed)
`functions/src/config/rolloutConfig.ts`: ALGO2_EMERGENCY_LEGACY, ALGO2_SCORING_EMERGENCY_LEGACY, ALGO2_FLAGS, ALGO2_ROLLOUT_SALT, ALGO2_ROLLOUT_LIVE_PERCENT (0), ALGO2_ROLLOUT_SHADOW_PERCENT (0), ALGO2_ROLLOUT_VERSION, ALGO2_MODULE_OFF, provider caps (bounded ≤3/req, ≤8/session). Invalid (bad %, %>0 without salt, cap raised) → valid=false → legacy.

## Integration
getSuggestions computes the decision; `eligible = decision.enabled` gates Algorithm 2 flags/scoring/overlay. For current traffic (owner enabled, public legacy, livePercent=0) behavior is IDENTICAL to 2.4. Adds allow-list + percentage capability. Per-request `getSuggestions.rollout` telemetry (mode, anon cohortId) proves public isolation.

## Allow-list
`algorithm_rollout_members/{uid}` — server/admin-only (Firestore write:false, read:false). Fields: cohort, enabled, expiresAt, reason, createdAt, createdBy, rolloutVersion.

## Current permitted state
owner_internal active · beta_allowlist prepared+empty · percentage_shadow available · percentage_live 0% · emergency_legacy available.

See: COHORT_MODEL, SHADOW_MODE, PRODUCTION_GUARDRAILS, COST_CONTROLS, ROLLBACK_RUNBOOK, BETA_APPROVAL_GATE.
