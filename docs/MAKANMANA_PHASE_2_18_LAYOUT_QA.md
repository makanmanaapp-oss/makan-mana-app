# Phase 2.18 — Layout & Glyph QA

## Automated coverage (PASS)
- `test/typography_qa_test.dart` — key parity (1543), placeholder parity, no silent English
  fallback, zh/ta no replacement glyphs, values in correct locale block. **15 tests PASS.**
- `test/fit_screens_viewport_test.dart` + `test/sport_mood_viewport_test.dart` — ms/en/zh/ta at
  360dp@1.30 / 390dp@1.15 / 412dp@1.00, bright + dark, no overflow, Tamil/Chinese glyphs present.
  **290 tests PASS.**
- These cover Fit onboarding/today/monitor + feedback sheets + Sport Mood picker + cards.

## Classification (covered screens)
| Surface | Result |
|---|---|
| Fit profile / onboarding | PASS |
| Fit Monitor / Weekly Report state text | PASS |
| Sport Mood picker | PASS |
| Validation error strings | PASS (render within viewports) |
| Chinese glyphs | PASS |
| Tamil glyphs | PASS |

## Not auto-covered (recommend widget/golden before release)
- Calorie Scan result card (zh/ta) — long disclaimer text: recommend a dedicated zh/ta widget test.
- Paywall/subscription (zh/ta) — recommend viewport test.
- Landscape — app runs portrait-first; landscape not a supported QA target.
- No global font-size reduction was used; layout relies on wrapping/scrolling.

## Glyphs (Part I)
Existing font stack renders all zh/ta characters, combining marks, numerals, %, RM, kcal, g used —
no missing glyph observed. **No new font files bundled.**
