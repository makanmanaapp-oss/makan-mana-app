# Phase 2.18 — Safety-Copy Matrix (Tier-1) — review status

Every Tier-1 safety string must keep its Malay/English intent, with NO weakened disclaimer, NO
accidental guarantee. Current zh/ta status = **MACHINE_TRANSLATED_PENDING** for ALL rows (no native
review). Approved wording columns are intentionally empty — do not fabricate.

| Intent (key family) | ms/en intent | zh status | ta status |
|---|---|---|---|
| Estimated calories (`scanEstCalories`) | "estimate, not exact" | PENDING | PENDING |
| Estimated nutrition (`scanEstNutrition`) | estimate | PENDING | PENDING |
| Serving-size uncertainty + edit (`scanEstimateDisclosure`) | estimate, edit if wrong | PENDING | PENDING |
| Not medical / no allergy / no halal (`scanSafetyDisclaimer`) | no medical/allergy/halal certainty | PENDING | PENDING |
| Not estimated (`scanNotEstimated`) | honest "not estimated" | PENDING | PENDING |
| Invalid calories/macros (`scanInvalidCalories/Macro`) | bounded validation | PENDING | PENDING |
| Fit invalid height/weight/age/... (`fitInvalid*`) | bounded validation | PENDING | PENDING |
| Incomplete Fit profile (`fitProfileIncomplete`) | complete profile first | PENDING | PENDING |
| Insufficient history (`fitInsufficientHistory`) | not a full week | PENDING | PENDING |
| Not tracked (`fitNotTracked`) | not collected (not zero) | PENDING | PENDING |
| Report unavailable (`fitReportUnavailable`) | load error, not sample | PENDING | PENDING |
| Location fallback (`locDefaultArea`,`locFallbackNotice`) | default area, not your location | PENDING | PENDING |
| Camera/gallery permission | honest denial + settings | PENDING | PENDING |
| Halal/allergy/open-status uncertainty (152 keys, 2.10) | uncertain != verified | PENDING | PENDING |
| Account deletion warning | N/A — feature not implemented (2.17A) | NOT_APPLICABLE | NOT_APPLICABLE |

**Requirement to release:** every non-N/A row must become NATIVE_APPROVED (or _WITH_NOTE) by a
native reviewer. None are today.
