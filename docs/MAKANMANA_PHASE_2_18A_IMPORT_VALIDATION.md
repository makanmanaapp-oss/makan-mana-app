# Phase 2.18A — Import Validation Design (for a LATER import phase)

**No import is performed in this phase.** When completed reviewer files come back, a future import
tool must validate each row BEFORE touching production strings:

1. `key` exists in the canonical set (1543); reject unknown keys.
2. No duplicate `(key, language)` row.
3. If `status` ∈ {NATIVE_APPROVED, NATIVE_APPROVED_WITH_NOTE} then `reviewer_approved_wording` is
   non-empty; otherwise the row does not change production.
4. `status` is one of the allowed values only.
5. `placeholders(approved)` == `placeholders(canonical ms/en)` — same names, same count, none
   translated/renamed/duplicated → else reject.
6. Approved wording is not accidentally the source language (zh row must be Chinese script, etc.),
   except intentional brand tokens.
7. No invisible/control characters; normalize newlines (reject unsupported patterns).
8. **CSV formula-injection guard:** reject/deprefix cells starting with `= + - @` (the generated
   files already single-quote such cells).
9. Retain `status` + `reviewer_note` + `ambiguity`.
10. **Archive the original machine wording** alongside the approved wording for diff/audit.

Only rows that pass ALL checks AND are NATIVE_APPROVED(_WITH_NOTE) may later update
`app_localizations.dart` — in a separate, tested, gated phase.
