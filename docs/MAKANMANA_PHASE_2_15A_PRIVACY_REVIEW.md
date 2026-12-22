# Phase 2.15A — Calorie Scan Privacy Review

Scope: the Calorie Scan scan + save path after remediation.

## Image handling
- The image is read as bytes and sent **inline (base64) to Vertex** for a single analysis request
  (`scanCalories`). It is **not written to Cloud Storage**; there is no bucket object and no
  storage URL anywhere. `maxWidth: 1024, imageQuality: 70` on the client bounds size.
- `saveScanMeal` accepts **no image** — only the (edited) numeric result + name. The idempotency
  lock stores no image content.

## Logging (remediated)
- `scanCalories` previously logged `Vertex ${status}: ${body.slice(0,500)}` and the parsed model
  text on parse failure. **Both removed** — it now logs only `vertex_error status=<code>` and
  `parse_error` (no body, no model text, no image-derived content).
- `saveScanMeal` logs no request content; the `meal_logged` event metadata is `{source, mealTime}`
  only (no image, no nutrition payload dump, no UID beyond the standard event `userId`).

## Broad telemetry
- No full image, no base64 body, no storage URL, no exact GPS, no payment/health profile in
  rollout or general logs.
- Event `userId` is the standard per-event owner field (consistent with all other events); rollout
  logs continue to use the anonymous `cohortId`, never the raw UID.

## Correction transparency
- Edited values carry provenance (`model` / `user` / `not_estimated`) on the stored meal
  (`calorieSource`, `macroSource`), so a correction is auditable and never masquerades as a model fact.

## Certainty / safety wording
- Result explicitly states values are **estimates**, serving size affects the result, and the scan
  **does not** confirm allergy safety, certify halal, or provide medical advice. No certainty
  language (exact / guaranteed / verified / allergy-safe / halal-certified).

## Deletion
- Meals are standard `meal_logs` documents owned by the user (same lifecycle as any logged meal);
  History/Fit deletion applies. No new image artifact is created, so there is no image-deletion gap.
  *(Documented: no separate scan-image retention exists to purge.)*

## Verdict
**PRIVACY PASS.** Strong prior behavior preserved and improved (error-body logging removed). No
cross-account image or result path exists (save is UID-scoped; idempotency lock is UID-scoped).
