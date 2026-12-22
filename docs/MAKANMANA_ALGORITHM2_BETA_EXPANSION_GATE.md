# Algorithm 2 — Beta Expansion Gate (Phase 2.6)

Classify at the end of the ≥72h observation.

## READY_FOR_NEXT_BETA_WAVE — only when ALL:
- no critical safety incident
- no cross-account leakage
- no client self-enable
- emergency rollback functional
- repeated-place incidents within documented threshold
- rejected-place-return = 0 or fully explained
- provider cap intact (≤3/request, ≤8/session)
- error + latency within documented guardrails
- public isolation complete (live%=0, shadow%=0, non-member legacy)
- no systemic defect in beta feedback

## HOLD — when any:
- cohort too small
- insufficient observation duration (<72h)
- insufficient real activity
- metrics incomplete
- results inconclusive

## ROLLBACK — when any:
- safety issue / privacy leak / cost spike / severe latency / repeated crashes /
  incorrect public exposure / rollback failure

## Current classification: **HOLD**
Reasons: cohort too small (only owner-controlled test accounts; no owner-approved external
testers); insufficient observation duration (72h window not run in-session); insufficient
real activity (no real beta traffic). Framework + mechanics validated; live activation is a
gated production grant pending explicit owner go-ahead + named testers.

**Do NOT activate `percentage_live` from this phase.**
