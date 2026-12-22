# Phase 2.10 — Chinese & Tamil Localization Review Guide

Read-only review-pack prep. No translations rewritten, no native approval claimed,
no production change. **All zh/ta strings remain machine-translated → REVIEW_REQUIRED
until a native speaker approves them.**

## Inventory
- Total keys: **1512** (× 4 languages: ms/en/zh/ta).
- Deliverables:
  - `reports/algorithm2_phase_2_10_zh_inventory.json`
  - `reports/algorithm2_phase_2_10_ta_inventory.json`
  - `reports/algorithm2_phase_2_10_safety_terms.json`
  - `reports/algorithm2_phase_2_10_layout_risks.json`
  - `reports/algorithm2_phase_2_10_native_review_sheet.csv` (1512 rows, UTF-8-BOM for Excel)

## Structural classification (heuristic aids — NOT approval)
| Signal | Chinese | Tamil |
|---|---|---|
| Structurally valid → REVIEW_REQUIRED | 1498 | 1491 |
| Parameter risk (placeholder mismatch) | **0** | **0** |
| Safety-sensitive | 152 | 152 |
| Layout risk (length heuristic) | 5 | 244 |
| Contains latin / brand tokens | 45 | 78 |
| English == English (brand-preserved) | 14 | 21 |

Notes:
- **0 parameter risk** — placeholders `{x}` match Malay across all keys (parity test also enforces this).
- The "English == English" set is **intentional brand/product names**, NOT untranslated
  defects: MakanMana, Free/Plus/Pro, PRO/PLUS badges, Food Memory, Fit Coach, Meal Wallet,
  Spin, Check-in, Tong-Tong Bill, App Style, Spin Theme, theme names (Magic Plate, Roda
  Misteri, Shuffle Card, Nearby Radar), AI Food Coach, `your_username` hint. **Reviewer
  decides keep-as-brand vs localize** per language.
- Tamil shows many more layout risks (244) — Tamil renders longer; verify chips/buttons/cards.

## Special terminology — reviewer must set ONE consistent term per concept
Current zh/ta values are in the CSV/inventory. Reviewer confirms a single canonical term for:
`Makan mana?`, Food Memory, AI Food Coach, Meal Plan, Weekly Report, Calorie Scan, Diet Goal,
Fit Coach, Sport Mood, Fit Monitor, Spin, Reject, Skip, Suggest another, Around your location,
Default location, Free, Plus, Pro, Pro Trial, Coupon Trial. **Preserve brand names where
translation is inappropriate** (product names may stay English; be consistent).

## Safety wording — highest priority (152 keys)
See `safety_terms.json`. Native reviewer MUST verify the translation does NOT convert:
- "Halal status uncertain" → a halal confirmation
- "Allergy data incomplete" → guaranteed allergy safety
- calorie/nutrition "estimate" → a factual value
- "general suggestions, not medical advice" → medical diagnosis
- "Opening hours not verified" → verified "Open now"
- unknown/unverified → verified

These map to keys flagged `SAFETY_SENSITIVE` (e.g., halal/allergy/menu warnings, calorie
disclaimers, "not medical advice", open-status/hours). Do not soften uncertainty.

## Layout QA
Use existing widget/viewport tests only (no production build):
- `test/typography_qa_test.dart`, `test/fit_screens_viewport_test.dart`,
  `test/sport_mood_viewport_test.dart` — cover zh/ta rendering + no-overflow at 412dp,
  bright + dark, text-scale. These currently pass. The 244 Tamil layout-risk keys are
  length-heuristic flags for extra reviewer attention (buttons/chips/cards).

## Reviewer sheet columns
key · english_source · malay_source · current_chinese · current_tamil · module ·
classification · safety_sensitive · suggested_terminology_note ·
native_reviewer_chinese_status · native_reviewer_tamil_status · reviewer_comments.
All reviewer-status cells are **PENDING_NATIVE_REVIEW** — none marked approved.

## Process
1. Native Chinese + native Tamil reviewers fill their status columns + comments.
2. Prioritize: (a) 152 safety-sensitive, (b) terminology consistency, (c) 244 Tamil
   layout-risk, (d) brand keep-vs-localize decisions, (e) remainder.
3. Corrections applied in a separate future phase (with tests + review), NOT here.
