# Phase 2.16A — Fit Profile Validation Remediation

Fixes the 2.16 defect where an impossible Fit profile (height=0) was accepted and persisted.
**Not deployed.** No scoring/mood/AI-Brain/rollout change.

## Root cause
`fit_onboarding_screen._save()` built `FitnessProfile(heightCm: double.tryParse(text) ?? 170, …)`.
`"0"` parses to `0.0`, so it was saved. The `?? default` only caught empty/malformed text, not 0
or out-of-range values. `fitness_profiles` rules were `allow read, write: if isOwner(uid)` with no
numeric bounds.

## Documented product-safe ranges (FitProfileBounds)
| Field | Min | Max |
|---|---|---|
| height (cm) | 100 | 250 |
| weight (kg) | 25 | 400 |
| age (yr) | 10 | 120 |
| target weight (kg, optional) | 25 | 400 |
| training days/week | 1 | 7 |
| session duration (min) | 5 | 240 |
| step target | 0 | 100000 |

NaN / Infinity / malformed text / empty required fields are rejected. Values are **never silently
clamped** — a clear localized error is shown and editable input is preserved.

## Changes
- NEW `lib/features/fit/fit_profile_validation.dart` — pure `validateFitProfileInput()` +
  `isStoredProfileValid()` (for legacy invalid-data handling).
- `fit_onboarding_screen.dart` — validate before persist; on failure show the localized error and
  do **not** save/navigate. `double.parse`/`int.parse` used only after validation passes.
- `firestore.rules` — `fitProfileInBounds()` enforced on `fitness_profiles` write when body-basics
  fields are present; non-body partial merges (e.g. sport mood) still allowed; cross-UID denied.
  This is validation **beyond the UI** (a client bypass cannot persist height=0).
- +7 localized error strings × 4 languages (zh/ta machine-translated, pending native review).

## Existing invalid data (Part D)
`isStoredProfileValid()` marks a stored invalid profile as **PROFILE_INCOMPLETE**; dependent
targets/report are not generated until corrected. No bulk migration, no silent rewrite. The 2.16
QA profile (corrected from height=0 to 170) remains 170 — unchanged.

## Tests
- `test/fit_profile_validation_test.dart` (13) — height=0/negative/extreme, zero/negative weight,
  impossible age, malformed/empty, invalid days/duration/step-target, valid persists, optional
  target-weight, stored-invalid → incomplete.
- `functions/.../fitProfile/__tests__/rules-emulator/fitProfileRules.test.ts` (5, **real Firestore
  emulator, PASS**) — valid accepted, height=0 rejected, impossible weight/age rejected, non-body
  merge allowed, cross-UID denied.
