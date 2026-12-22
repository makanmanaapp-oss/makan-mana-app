# Phase 2.15A — Physical QA Readiness Checklist (for a later Phase 2.15B)

**Do not run physical QA in this phase.** This is the entry checklist for 2.15B, once the
remediation is deployed through a controlled deploy gate.

## Required account
- masked UID **mYGira…JAC3** (the isolated beta Pro QA account)
- plan **Pro**, cohortId **4e5a9f33bd**, mode **beta_allowlist**, `diagnosticsAllowed=false`
- **Owner account logged OUT** — Phase 2.15 was corrupted by concurrent live use of the owner
  account (`owner_internal`); do not use it.

## Required image (safe)
- exactly one **non-sensitive food image** (e.g. nasi ayam, roti canai, fried noodles)
- **no** face, receipt, address, phone, payment info, personal screenshot, medical or private
  gallery image
- prefer a freshly-taken food photo OR a clearly-synthetic QA food image placed as a QA asset
  (never the owner's private gallery — Phase 2.15 confirmed the gallery holds personal screenshots)

## Required session conditions
- **no concurrent use** of the QA account during the run (single active session)
- record **baseline** `meal_logs` count (where `userId==QA uid`), `calorie_scan` event count and
  today's `fitness_metrics` (caloriesIn / mealCount) before scanning
- stable network initially available; controlled offline only for the failure/retry step

## Deploy prerequisite
- `saveScanMeal` + the `scanCalories` log-sanitization must be **deployed** (functions) and the
  client build shipping the new screen must be installed. The client save now depends on the
  `saveScanMeal` callable — deploy backend first.
- (RECOMMENDED) apply the `users/{uid}/scan_saves/**` rules-deny hardening first.

## 2.15B verification targets (what the remediation enables)
1. estimate disclosure + allergy/halal/medical disclaimer visible on the result
2. calories **and** protein/carbs/fat visible with units; absent macro shows "Not estimated"
3. edit a value → save uses the corrected value (provenance `user`)
4. negative / malformed / overflow rejected with a clear message
5. save once → exactly one `meal_logs` (+1 `mealCount`, +caloriesIn); double-tap/retry → still one
   (server `idempotentReplay`, same mealId)
6. account isolation (record belongs to the QA uid only); no owner diagnostics
7. History / Weekly Report / Fit Monitor pick up the one entry
8. privacy: no image/URL/body in logs (spot-check `scancalories` logs show only status/category)
