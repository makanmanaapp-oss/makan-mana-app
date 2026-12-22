# Phase 2.13 — Wave_2 Tester Feedback Form

**Planning artifact.** Simple form for external testers. **Do not request exact health or allergy
details.** Keep it short so testers actually complete it.

## Form (per tester, may submit multiple times)
Rate each; optional short comment at the end.

1. **Recommendation useful?** — Yes / Somewhat / No
2. **Location correct?** — Yes / No / Not sure
3. **Mood fit?** — Yes / Somewhat / No
4. **Price fit?** — Yes / Somewhat / No
5. **Cuisine fit?** — Yes / Somewhat / No
6. **Any place repeated too often?** — No / Yes (which, optional)
7. **Did a place you rejected come back?** — No / Yes
8. **Was any place closed when suggested?** — No / Yes
9. **Explanation ("Why picked this") clear?** — Yes / Somewhat / No
10. **Any halal concern?** — No / Yes (describe **without** medical detail)
11. **Any allergy concern?** — No / Yes (describe **without** medical detail)
12. **App speed?** — Fast / OK / Slow
13. **Any crash or error?** — No / Yes (what were you doing?)
14. **Overall satisfaction** — 1–5
15. **Optional comment** — free text (please no private medical details)

## Classification (operator applies on intake)
Each submission tagged one or more:
- **positive** — favourable, no issue
- **neutral** — mixed / no strong signal
- **quality_issue** — repeated place, rejected-return, poor fit, unclear explanation
- **safety_concern** — halal/allergy/closed/false-open-now (→ Safety Runbook triage)
- **privacy_concern** — data exposure / leakage worry
- **performance_issue** — slow / timeout
- **usability_issue** — confusing UI / flow

## Handling rules
- Any **safety_concern** or **privacy_concern** → immediately route to SAFETY_RUNBOOK triage
  (Tier 1 / Tier 2) with masked evidence.
- Aggregate the rest weekly; **systemic** vs **isolated** patterns noted separately.
- Store feedback **without** raw health/allergy specifics; if a tester volunteers medical detail,
  redact it before storage.
