# Phase 2.13 — Wave_2 Safety & Rollback Runbook

**Planning artifact.** Operating rules for the owner/operator during an (later, separately approved)
Wave_2. No scoring is ever auto-changed in response to an incident.

## Severity tiers

### TIER 1 — IMMEDIATE tester removal AND/OR emergency rollback
Trigger on **confirmed**:
- allergy hard-filter bypass (an allergen result served to an allergy-required context)
- known **non-halal** result served where **halal is required**
- **cross-account data leakage** (one tester sees another's data)
- **unauthorized public Algorithm 2 exposure** (non-beta/non-owner served Algo2)
- **client self-enablement** (client forces Algo2 without server grant)
- **severe repeated crash** pattern
- **rollback failure**

**Action:**
1. **Emergency rollback (global):** set `ALGO2_EMERGENCY_LEGACY=true` on getSuggestions +
   getNearbyPlaces via `gcloud run services update … --update-env-vars` → all traffic resolves
   `emergency_legacy` (fail-closed). *(Proven live in Phase 2.5A: 00028-kfk ON, restored 00029.)*
2. **OR targeted removal:** delete the offending tester's `algorithm_rollout_members` doc →
   that account resolves `legacy`. *(Proven in 2.5B/2.5D: remove → legacy, 0 residual.)*
3. Preserve evidence (server timestamp, masked cohort, log excerpt). **Do not edit scoring/mood/
   brain formulas.** Notify owner. File an incident record.

### TIER 2 — URGENT investigation (not automatic rollback)
- false "Open now" / closed-place recommendation
- misleading halal/allergy safety explanation
- wrong location context
- rejected place returning
- extreme provider or cost spike

**Action:** reproduce, capture masked evidence, assess blast radius, decide (continue / remove one
tester / escalate to Tier 1). Root-cause in a **separate fix phase** with tests — never a live hot
edit to formulas.

## Incident record fields
server_timestamp · masked_cohort · category · severity(TIER_1/TIER_2) · evidence(log excerpt,
masked) · confirmed(true/false) · action_taken · owner_notified(true/false).

## Rollback readiness (verified available — Phase 2.12)
- **Global kill-switch:** `ALGO2_EMERGENCY_LEGACY` env → `emergency_legacy` for everyone.
- **Per-account:** remove `algorithm_rollout_members/{uid}` → `legacy`.
- **Scoring kill-switch:** `ALGO2_SCORING_EMERGENCY_LEGACY` (scoring-only fallback).
- Fail-closed resolver: invalid config / bad % / missing salt → legacy automatically.
- No reinstall required; recovery proven (2.5A ~3 min).

## Absolute guardrails during Wave_2
Never, in response to an incident: change scoring/mood/AI-Brain formulas, enable public live/shadow
percentages, enable App Check enforcement improperly, migrate canonical records, or upload to Play.
Safety parity (allergy/halal/closed) must remain **identical** across rollout groups.
