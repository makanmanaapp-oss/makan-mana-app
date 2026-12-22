# Phase 2.15A-D — Rollback Plan

Separate rollback for backend, rules and client. No Play upload occurred, so no Play rollback.

## Backend (Cloud Functions, asia-southeast1)
- **scanCalories** — previous revision **scancalories-00005-kix** (current **scancalories-00006-mah**,
  log-sanitization only). Roll back:
  `gcloud run services update-traffic scancalories --region=asia-southeast1 --to-revisions=scancalories-00005-kix=100`
  (or redeploy the prior source). The 00006 change is privacy-positive and low-risk.
- **saveScanMeal** — newly created **savescanmeal-00001-qek**. If it must be disabled:
  `firebase functions:delete saveScanMeal --region asia-southeast1 --project makanmana-c59f3`
  (or route traffic to a no-op). Note: the shipped client save then fails gracefully with the
  localized "save failed / retry" error (no crash, no duplicate) — the scan result still displays.

## Rules
- **Retain the `scan_saves` client deny even if the client is rolled back.** Do NOT reopen direct
  client access to support an old UI — no old client needs it. If a full rules rollback is ever
  required, re-apply at minimum the `scan_saves` deny block on top of the prior rules.

## Client
- QA build `0.1.4+5` (debug) is installed on the designated QA device only. Roll back by
  uninstalling the QA build or installing the prior approved build (`0.1.3+4`). No Play rollback
  (no Play upload).

## Rollback triggers
- meal duplication (same actionId → 2 meals)
- cross-account result or cross-account scan_saves access
- failed entitlement enforcement (Free/Plus saving a scan meal)
- malformed payload creating a meal
- direct client scan_saves read/write succeeding
- event / Fit-metric duplication on retry
- privacy regression (image / base64 / URL appearing in logs)
- production callable instability (elevated error/timeout rate)

## Emergency note
This rollback is independent of the Algorithm 2 rollout kill-switches
(`ALGO2_EMERGENCY_LEGACY`, membership removal), which remain available and unaffected.
