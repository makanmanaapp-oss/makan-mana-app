# Phase 2.13 — Named External Beta Wave_2 Plan

**READ-ONLY PLANNING. Wave_2 is NOT activated. No membership / rollout / config / deploy change.**

## Entry status (from Phase 2.12)
Wave_1 = **TECHNICAL_STABILITY_PASS** (270,674 s, 2 owner-controlled accounts, all activity
owner-QA). External validation **NOT_STARTED**. Public live% 0, shadow% 0. Wave_1 proved
**technical stability only** — no Algorithm 2 superiority or public-readiness claim is made.

## Purpose
Design a **named external beta Wave_2** with real, independent testers to obtain the external
validation Wave_1 could not provide. This document is the master plan; activation happens later
through a **separate explicit owner gate** (see ACTIVATION_GATE).

## A. Cohort size
- **Minimum 5** external testers; **preferred initial maximum 10**. **Do not exceed 10** in the
  first external wave.
- Every tester must be: individually named or given an approved tester label; explicitly owner-
  approved; aware this is beta software; using **their own** account; able to withdraw at any time;
  **never silently enrolled**.
- **Owner-controlled accounts (df2nhV, mYGira) are reported separately and DO NOT count as
  external independent testers.**
- **Current named external testers: 0** → activation blocked until owner names ≥5 (see Gate).

## B. Cohort diversity (target coverage — not every tester covers every category)
Plan practical spread across:
- **Plan:** Free · Plus *(if an approved Plus account becomes available)* · Pro.
- **Profile maturity:** new/sparse · established.
- **Preferences / budget / location:** varied cuisines, varied budgets, different supported
  Malaysian areas.
- **Usage style:** Home-primary · Explore-primary · Spin+feedback willing.

Safety-profile rule: **do not create fake allergy/health profiles; do not recruit someone solely
for sensitive health data; do not record raw allergy/health details** in any cohort report —
only aggregate safety coverage where consent permits.

Realistic first-wave target mix (5–10 testers), illustrative:
| Slot | Plan | Profile | Usage | Notes |
|---|---|---|---|---|
| T1 | Free | new/sparse | Home | baseline new-user |
| T2 | Free | established | Explore | pagination + reject |
| T3 | Pro | established | Home+Spin | Meal Plan / AI Coach |
| T4 | Pro | new/sparse | Explore | Pro tools cold-start |
| T5 | Free | established | Spin+feedback | quota + upgrade funnel |
| T6–T10 | Free/Pro | mixed | mixed | fill diversity gaps |
| — | **Plus** | — | — | **BLOCKED_NO_ACCOUNT** |

## C. Consent
Consent + onboarding message defined in TESTER_CONSENT.md. Recorded per tester: consent status,
consent timestamp, approved account, beta duration, withdrawal status. **No unnecessary identity
information collected.**

## D. Account & plan matrix (fields per tester)
tester label · masked UID (**only after account exists**) · plan · profile maturity · general
location category · expected primary modules · consent status · owner approval status · proposed
expiry · rollback priority.
**Never expose:** full UID, full email, OAuth data, exact GPS, raw health profile, payment info.
**Plus:** `PLUS_COVERAGE_BLOCKED_NO_ACCOUNT` (Firestore `users where plan==plus` = 0). Plus
coverage is **not manufactured**.

## E. Wave_2 experience scope
Core (all plans): Home AI Pick · Explore expanded pool · Explore pagination · Spin · Reject/Next ·
stored alternatives · Food Memory · History · account-scoped AI Brain.
Plan-dependent (Pro; Plus per entitlement): Meal Plan · AI Food Coach · Weekly Report · Calorie
Scan · Diet Goal · Fit Coach · Sport Mood · Fit Monitor.
**Diagnostics stay hidden** for external testers (`diagnosticsAllowed=false`, already enforced for
beta_allowlist). **No owner/admin privileges granted.**

## F. Observation window
**Minimum 7 continuous days; preferred 14** if activity is low. Start from an **exact server
timestamp after activation**. Membership expiry must cover the full window + monitoring + closeout
buffer (recommend expiry = activation + 21 days for a 14-day window). **No silent renewal**; any
extension needs explicit owner approval.

## G. Meaningful activity targets (whole 7-day cohort)
≥5 active independent testers · ≥100 successful recommendation requests · ≥20 Spin sessions ·
≥10 Accept · ≥10 Reject · ≥5 Skip (where supported) · ≥10 pagination actions · ≥10 stored-
alternative uses · ≥5 structured feedback submissions · activity across ≥3 separate days.
Evaluation targets, **not** a licence to spam. Report separately: organic · guided-task · owner-QA
· system-generated.

## H. Feedback
Form defined in FEEDBACK_FORM.md; classification: positive / neutral / quality / safety / privacy /
performance / usability. **No exact health or allergy details requested.**

## I. Safety stop rules
See SAFETY_RUNBOOK.md. Immediate removal / emergency rollback for confirmed: allergy hard-filter
bypass · non-halal where halal required · cross-account leakage · unauthorized public Algo2 ·
client self-enable · severe repeated crashes · rollback failure. Urgent investigation for false
"Open now", closed-place, misleading safety wording, wrong location, rejected-place-return, extreme
cost spike. **Never auto-change scoring in response.**

## J. Performance & cost monitoring
See MONITORING report. Wave_1 gaps (latency not tracked, Place Details not distinct, cache partial).
**None classified REQUIRED_BEFORE_WAVE_2** (safety monitoring already works via existing logs);
latency + Place-Details cost = **RECOMMENDED**, cache = **OPTIONAL**. **No instrumentation added in
this planning phase.**

## K. AI Brain monitoring
Account-scoped events, dedup, Accept/Reject attribution, brainVersion attribution, confidence
honesty, sparse-user limits, negative-signal isolation, Food Memory bounds, no global auto-tuning,
reset behavior — all to be watched via existing per-account telemetry. Wave_1 Free brainVersion
41→42 = benign delayed async processing of earlier events (account-scoped, no formula change) →
**DOCUMENTATION_ONLY + light observability note**; no pre-Wave_2 investigation required. **Brain
formula unchanged.**

## L. Wave_1 membership disposition
Wave_1 memberships auto-expire **2026-08-07T16:40:33.791Z**. Recommended: **allow automatic
expiry** (do nothing). Early removal only via a separately approved action; retention only with
explicit owner approval. **Not changed in this phase. Wave_1 accounts must never be silently
counted as external Wave_2 testers.**

## M. Activation gate
See ACTIVATION_GATE.md. Current: **BLOCKED_NO_TESTERS** (0 named external testers < 5). All other
planning artifacts are ready.

## N. Safe state (verified unchanged)
public live% 0 · public shadow% 0 · emergencyLegacy false · owner owner_internal · Wave_1
memberships unchanged (2, expiry 2026-08-07T16:40:33.791Z) · non-members legacy · App Check OFF ·
scoring/mood/brain unchanged · no canonical migration · no Play upload.
