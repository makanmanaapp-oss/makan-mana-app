# Phase 2.15B — Entry Checklist (physical Calorie Scan QA)

**Do not start 2.15B until every box is checked.** The remediation is deployed; what remains is a
clean QA account + a safe image.

## Deployed prerequisites (done in 2.15A-D)
- [x] `saveScanMeal` live (savescanmeal-00001-qek, asia-southeast1)
- [x] `scanCalories` log-sanitized (scancalories-00006-mah)
- [x] Firestore rules with `scan_saves` client deny released (2026-08-04T16:26Z)
- [x] QA client build **0.1.4+5** installed on the designated device (app opens, login intact)

## Account (Part J) — REQUIRED, currently NOT met
- [ ] Owner account **blp6g3…e153** logged **OUT** (it was signed in during 2.15A-D build verify)
- [ ] **mYGira…JAC3** logged in — plan **Pro**, cohortId **4e5a9f33bd**, mode **beta_allowlist**,
      `diagnosticsAllowed=false`
- [ ] verify resolver: a Home request logs `getSuggestions.rollout` → beta_allowlist / 4e5a9f33bd
- [ ] **no concurrent use** of mYGira anywhere else (2.15 was corrupted by concurrent owner use)
- [ ] record baseline: `meal_logs` where `userId==mYGira` , `calorie_scan` event count, today's
      `fitness_metrics` (caloriesIn / mealCount)
- Do **not** use owner blp6g3…e153 or Free df2nhV…gdU2.

## Safe food image (Part K) — REQUIRED, currently NOT provided
- [ ] exactly one non-sensitive food image ready (newly captured plate, or an owner-approved
      synthetic/stock-like QA food image)
- [ ] no face / screenshot-with-names / receipt / payment value / address / document / private
      gallery image / medical info
- record only **image category + source** (never image bytes)

## 2.15B verification targets (enabled by the remediation)
1. estimate disclosure + allergy/halal/medical disclaimer visible on the result
2. calories + protein/carbs/fat visible with units; absent macro shows "Not estimated"
3. edit a value → save uses corrected value (provenance `user`)
4. negative / malformed / overflow rejected with a clear message
5. save once → one `meal_logs` (+1 mealCount, +caloriesIn); double-tap/retry → still one
   (server `idempotentReplay`, same mealId)
6. account isolation (record belongs to mYGira only); no owner diagnostics
7. History / Weekly Report / Fit Monitor show the one entry
8. privacy: `scancalories` logs show only status/category (no image/body/URL)

## Recommendation
**HOLD_SAFE_ACCOUNT_OR_IMAGE_MISSING** — deploy + hardening complete and healthy; 2.15B begins once
the mYGira Pro account is signed in (no concurrent use) and a safe food image is available.
