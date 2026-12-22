# Phase 2.15A — Calorie Scan Remediation (code + tests, NOT deployed)

Controlled remediation of the Phase 2.15 findings. **Not deployed.** No Algorithm 2
scoring / mood / AI-Brain / rollout change. Changes are confined to the Calorie Scan surface.

## Findings addressed (from Phase 2.15)
1. No user correction flow → **added** an edit/correction flow before save.
2. Protein/carbs/fat not shown on result → **now displayed** with units + honest "Not estimated".
3. No prominent estimate/uncertainty disclosure on the result → **added** on the result card.
4. `logMeal` used a fresh auto-ID with no server idempotency → **new `saveScanMeal` callable**
   with a UID-scoped create-lock (proven on the Firestore emulator).
5. Silent fallback macros (P20/C50/L30) presented as facts → **removed**; missing macros are
   `null` ("not estimated") with explicit provenance.

## Files (all Calorie-Scan-scoped)
**Backend**
- NEW `functions/src/domain/calorieScan/scanMealValidation.ts` — pure bounds/shape validation,
  meal-doc + metric builders. Missing macros stay `null` (never coerced to 0).
- NEW `functions/src/domain/calorieScan/idempotentSave.ts` — pure idempotency orchestration over
  an injected transactional store (UID-scoped lock).
- NEW `functions/src/domain/calorieScan/firestoreScanStore.ts` — Firestore adapter (injectable).
- NEW `functions/src/callable/saveScanMeal.ts` — onCall: Pro-gate → validate → idempotent save →
  one `meal_logged` event on `created` only.
- EDIT `functions/src/callable/scanCalories.ts` — **privacy**: error logs no longer include the
  Vertex response body or model text (status/category only).
- EDIT `functions/src/index.ts` — export `saveScanMeal`.
- EDIT `functions/package.json` — wire calorieScan unit + emulator tests.
- NEW tests: `__tests__/scanMealValidation.test.ts` (12), `__tests__/idempotentSave.test.ts` (8),
  `__tests__/emulator/saveScanMeal.emulator.test.ts` (4, real Firestore emulator).

**Client**
- NEW `lib/features/pro/calorie_scan_result.dart` — result model + edit draft + pure validation
  (bounds mirror the server) + macro provenance.
- EDIT `lib/features/pro/calorie_scan_screen.dart` — show calories + macros + estimate disclosure
  + allergy/halal/medical disclaimer; edit/correction flow (cancel restores); validation messages;
  save via `saveScanMeal` with a stable per-result `actionId`.
- EDIT `lib/app/localization/app_localizations.dart` — +18 keys × 4 languages (zh/ta machine-
  translated, pending native review).
- NEW tests: `test/calorie_scan_result_test.dart` (11), `test/calorie_scan_screen_test.dart` (7);
  `test/typography_qa_test.dart` msKeys 1512→1530.

## Result-model (Part A)
`CalorieScanResult` carries: meal name, foods, calories + `calorieSource`, protein/carbs/fat as
`MacroValue{grams|null, source}`, note, isHealthy, `scanId`. `MacroValue.fromModel` → `model`
when a finite ≥0 number is present, else `not_estimated`. **Fallback fabrication removed.**

## Result-card honesty (Parts B/C)
- "Estimated calories" label on the calorie card; "Estimated nutrition" over the macro row.
- Macros shown as `<n> g`; absent macros show **"Not estimated"** (never `0 g`).
- Disclosure beside the result: *"…estimates only. Serving size can change the result — edit the
  result if the detected portion is inaccurate."* + *"…does not confirm allergy safety, does not
  certify halal status, and is not medical advice."* No certainty words (exact/guaranteed/verified/
  allergy-safe/halal-certified).

## Correction flow (Part D)
Edit form pre-filled with the estimate; edited values become `source: user` and are distinguishable
from the original; **Cancel restores** the original; editing is pure client state (no re-scan, no
scan-quota use); save uses corrected values. Account state is per-screen (fresh navigation clears it).

## Validation (Part E)
Client + server reject: negative, NaN, Infinity, malformed numeric strings, empty meal name, and
overflow. **Bounds:** calories `0 < c ≤ 20000` kcal; each macro `0 ≤ m ≤ 2000` g; name ≤ 120 chars.
Empty macro = "not estimated" (allowed). No silent clamping — a clear message is shown and input
is retained.

## Save idempotency (Part F) — see IDEMPOTENCY_DESIGN.md
Client mints one `actionId` per result (reused on retry). Server create-locks
`users/{uid}/scan_saves/{actionId}` inside a transaction; the same actionId can never create a
second meal/event/metric; retries return the same `mealId`. UID-scoped — no cross-UID replay.

## Not changed
Algorithm 2 scoring, mood formulas, AI-Brain weights, rollout memberships/config, App Check,
canonical data. `firestore.rules` unchanged (the new callable writes via Admin SDK). Other
`logMeal` callers (manual/quick_log/restaurant) untouched.
