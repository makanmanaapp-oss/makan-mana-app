# Algorithm 2 — Phase 2.6 Controlled Beta Plan

Controlled beta = Algorithm 2 for a **named, owner-approved allow-list ONLY**.
NOT a public percentage rollout. `percentage_live=0`, `percentage_shadow=0` remain.

## Cohort (wave_1)
Owner-approved, owner-controlled test accounts only (no unrelated public users). Recommended 3–10.
Coverage targets: owner/internal, sparse-profile, established-brain, halal-requirement,
allergy-profile, Free, Pro, alternate location.

Available owner-controlled test accounts (masked):
- `beta_free_sparse` — Lust Specter, Free, sparse (cohortId 6eb4a05772)
- `beta_pro_established` — Ruff 2nd acct, Pro (cohortId 4e5a9f33bd)
- owner blp6g3…e153 — internal (owner_internal, NOT a beta tester)

> Cohort is below the recommended minimum (only 2 owner-controlled testers available; no
> owner-approved external testers). See Expansion Gate → HOLD.

## Membership schema (`algorithm_rollout_members/{uid}`, server-only)
```
cohort: "beta_allowlist"
enabled: true
reason: "phase_2_6_controlled_beta"
rolloutVersion: <current>
createdAt: <server ts>
createdBy: <owner/admin uid>
expiresAt: <ts>            # 7-day fail-safe expiry
betaWave: "wave_1"
```

## Resolution (proven with real Firestore data in 2.5A/2.5B)
- member enabled + not expired + cohort=beta_allowlist → `beta_allowlist, enabled=true, shadowEnabled=false, diagnosticsAllowed=false`
- owner → `owner_internal` (precedence over allowlist)
- non-member → `legacy, enabled=false`
- expired member → `legacy` (server time authoritative)
- global emergency → `emergency_legacy` (overrides all)

## Activation procedure
1. Owner names + approves accounts (written).
2. Server-side add membership with full metadata (client cannot self-add — rules `write:if false`).
3. Verify each resolves `beta_allowlist` via telemetry.
4. First-session device QA per tester.
5. Observe ≥72h (preferred 7 days). Do NOT auto-tune scoring from beta metrics.
6. Classify via Expansion Gate.

## Absolute holds
`percentage_live=0`, `percentage_shadow=0`, App Check OFF, no canonical migration, no
auto-tuning, no auto-publish scoring, no Play upload. Emergency legacy always available.
