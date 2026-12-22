# Phase 2.18 — Tamil Review Status

- Keys: 1543 (parity). Renders with combining marks, no replacement glyphs (typography + 290
  viewport tests PASS, incl. Tamil at 360/390/412 dp, bright+dark, text-scale).
- **Native review: NOT DONE.** All ta values are MACHINE_TRANSLATED_PENDING. Not approved here.
- 2.10 flagged ~244 Tamil layout-risk strings (Tamil renders longer). Current viewport tests show
  no overflow on the covered screens, but a native reviewer should still verify chips/buttons/cards
  for the long safety/validation strings.
- A native Malaysian-Tamil reviewer must confirm: natural phrasing (no literal MT artifacts),
  food/health terminology, respectful concise validation wording, correct unit/number placement,
  and the Tier-1 safety meanings (no misleading medical/halal/allergy certainty).
- No ta string may be shipped as "approved" until a native reviewer signs it off.
