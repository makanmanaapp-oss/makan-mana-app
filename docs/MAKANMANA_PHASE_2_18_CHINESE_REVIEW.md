# Phase 2.18 — Chinese (Simplified) Review Status

- Keys: 1543 (parity with canonical set). Structurally complete; renders with no replacement glyphs
  (typography + viewport tests PASS).
- **Native review: NOT DONE.** All zh values are MACHINE_TRANSLATED_PENDING. This audit does NOT
  approve them.
- Heuristic checks only (NOT approval): Simplified script used (no unintended Traditional in the
  machine set per 2.10); placeholders match; brand names (MakanMana, Free/Plus/Pro, Fit Coach…)
  intentionally kept English.
- A native Simplified-Chinese (Malaysia-appropriate) reviewer must confirm: natural terminology,
  food/restaurant/subscription terms, and — highest priority — the Tier-1 safety disclaimers
  (no medical/halal/allergy certainty; honest estimate; zero-vs-not-tracked). Prioritize the ~176
  safety-sensitive keys.
- No zh string may be shipped as "approved" until a native reviewer signs it off.
