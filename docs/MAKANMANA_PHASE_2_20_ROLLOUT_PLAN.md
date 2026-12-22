# Phase 2.20 — Staged App Check Enforcement Plan (NOT enabled)

Each stage: entry criteria · test accounts · build channel · observation · rejection threshold ·
rollback trigger/method. **Enforcement stays OFF until a separate owner-approved gate.**

## Stage 0 — Metrics only (current-ready)
- Client SDK active (already true), enforcement OFF. Observe verified vs unverified rates in
  Firebase App Check console + Cloud Logging warnings.
- Build: debug (sideloaded) + ideally a **Play internal build** for Play Integrity signal.
- Observe ≥ a defined period (e.g. 1–2 weeks of real beta traffic) before any enforcement.
- Rollback: n/a (nothing enforced).

## Stage 1 — One low-risk internal callable, owner/internal only
- Entry: Stage-0 metrics show near-100% verified for internal QA; debug tokens registered.
- Target: `submitPlaceCorrection` (already flag-gated: set `CORRECTION_ENFORCE_APP_CHECK=true`).
- Accounts: owner/internal. Build: internal. Threshold: 0 false rejects of QA.
- Rollback trigger: any valid QA reject → unset env (instant).

## Stage 2 — Tier-1 mutation functions, named beta
- Target: saveScanMeal, nextSuggestion, brain/coupon functions.
- Accounts: the 2 named beta accounts. Build: closed/internal. Observe 72h.
- Rollback: disable `enforceAppCheck` per function.

## Stage 3 — Recommendation/provider functions (Tier-2), closed testing
- Target: getSuggestions, getNearbyPlaces, getWeeklyReport (cost-sensitive).
- Build: closed testing (Play Integrity real). Observe stable low unverified rate.

## Stage 4 — Firestore/Storage App Check where justified
- Only after callable stages stable; Storage (social/profile/wallet) first, then Firestore reads.

## Stage 5 — Broader enforcement after stable metrics + min-version gate.

Order is a recommendation, not mandatory if architecture requires change.
