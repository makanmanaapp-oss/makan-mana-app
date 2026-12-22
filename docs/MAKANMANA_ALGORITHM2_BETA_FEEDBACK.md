# Algorithm 2 — Beta Feedback (Phase 2.6)

Feedback is collected **separately from automatic learning**. It MUST NOT directly edit
scoring config, weights, or the AI Brain.

## Structured categories
recommendation_good · too_far · too_expensive · wrong_mood · repeated_place ·
place_closed · location_wrong · cuisine_wrong · explanation_unclear · halal_concern ·
allergy_concern · app_slow · other

## Severity
- `info` — preference/quality note
- `minor` — quality issue, no safety impact
- `major` — repeated quality issue or location mismatch
- `critical` — halal/allergy/closed-place/safety concern → investigate immediately (see Safety Runbook)

## Serious safety reports
- collect ONLY necessary evidence (place, category, severity)
- do NOT request private medical details
- mark severity=critical, investigate immediately

## Privacy
- no raw feedback containing sensitive personal/medical info is stored
- feedback linked to anonymized cohortId, never full UID
- feedback is advisory only; any scoring change is a separate, owner-approved, tested change

## Handling
1. Triage by severity.
2. critical → Safety Runbook critical response.
3. major/minor → log for review; do NOT auto-change scoring.
4. Aggregate for the Expansion Gate decision (descriptive only).
