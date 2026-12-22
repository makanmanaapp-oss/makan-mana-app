# AI Brain Privacy (Phase 2.4)

privacyVersion=1. Principles: unknown data is never a positive preference; safety is never learned; no sensitive raw data anywhere.

## Never stored (events or brain)
- email, phone
- exact GPS lat/lng (only coarse locationGrid ~1km where needed)
- raw allergy notes (only allergyFlagCount in events; NOTHING in brain)
- raw health/body/injury notes
- receipt image / OCR text
- access/ID tokens, passwords

## Brain excludes safety
`user_brain_profiles` contains ONLY learned behaviour + bounded scores + confidence. It has NO allergies, NO halal flag, NO GPS, NO health fields (those stay in `user_profiles`/`fitness_profiles`). Verified by tests B30/B31.

## Access
- `user_brain_profiles/{uid}`: read owner-only; write server-only (write:false).
- `brain_audit/{id}`: read owner-only; write server-only.
- Global metrics: aggregate-only, min cohort, no raw UID, not used to change personal scoring.

## Observability (owner logs)
Only counts + versions + booleans (excludedByReason, source counts, brainVersion, confidence). Never raw allergy/health/GPS/receipt/token.
