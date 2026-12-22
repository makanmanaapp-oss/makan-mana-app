# Phase 2.16B — Physical QA Entry Checklist (after 2.16A deploy)

**Do not run in this phase.** Verify after the 2.16A remediation is deployed (firestore rules +
client build).

## Account / build
- [ ] mYGira…JAC3 · Pro · cohortId 4e5a9f33bd · beta_allowlist · diagnosticsAllowed=false
- [ ] owner/Free/Sharing-Jeff logged out; no concurrent use
- [ ] build contains 2.16A (Fit validation + honest Weekly Report)
- [ ] deployed firestore.rules include `fitProfileInBounds`

## Existing data
- [ ] mYGira Fit profile still height=170 (valid, unchanged)
- [ ] 2.15B scan meal (560/38) present; one completed workout present

## 2.16B must verify
1. height=0 (and other impossible values) **rejected** with a localized error — not saved
2. valid height persists
3. Weekly Report no longer shows 4/5, 7850, 71%
4. Weekly Report shows actual tracked date range + low-history disclosure when < 7 days
5. steps show "Not tracked" (not 0/sample) when no step source
6. one Calorie Scan meal + one workout reconcile once in Fit Monitor AND Weekly Report
7. PROFILE_INCOMPLETE shown honestly if the profile were invalid/missing
8. account isolation preserved; privacy/safety wording intact
