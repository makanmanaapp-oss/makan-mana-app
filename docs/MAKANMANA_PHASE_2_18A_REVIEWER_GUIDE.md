# Phase 2.18A — Native Reviewer Guide (Chinese & Tamil)

Read-only review pack. **No production string was changed; nothing is marked native-approved.**
1543 canonical keys × 4 languages (ms/en/zh/ta), full parity, placeholders locked.

## Files (in `review/`)
| File | Rows | Purpose |
|---|---|---|
| `MAKANMANA_ZH_TIER1_NATIVE_REVIEW.csv` | 233 | **Chinese — safety-critical first** |
| `MAKANMANA_TA_TIER1_NATIVE_REVIEW.csv` | 233 | **Tamil — safety-critical first** |
| `MAKANMANA_ZH_FULL_NATIVE_REVIEW.csv` | 1543 | Chinese — full set |
| `MAKANMANA_TA_FULL_NATIVE_REVIEW.csv` | 1543 | Tamil — full set |

## Columns
`key · feature · screen_context · safety_tier · malay_source · english_source ·
current_machine_translation · reviewer_approved_wording · status · reviewer_note · ambiguity ·
placeholder_lock · length_layout_warning`

## How to review
1. Fill **`reviewer_approved_wording`** with natural, correct native text (or copy the machine
   value if it is already correct — but you still set status).
2. Set **`status`** to one of: `PENDING_NATIVE_REVIEW` (default), `NATIVE_APPROVED`,
   `NATIVE_APPROVED_WITH_NOTE`, `BLOCKED_AMBIGUOUS_SOURCE`, `REJECTED_NEEDS_REVISION`,
   `NOT_APPLICABLE`.
3. **Never change `placeholder_lock` tokens** (e.g. `{days}`) — keep them exactly, same count, same
   name; approval is rejected on import if placeholders differ.
4. Preserve **disclaimer strength** — see the safety rules below.
5. Add a `reviewer_note` / `ambiguity` where meaning is unclear.

## Priority order
- **Batch 1:** the Tier-1 file (233 rows) — safety-critical. Release review needs Batch 1 only.
- **Batch 2:** authentication / validation / permissions / errors / plan-gating / honest states.
- **Batch 3:** general UX labels & descriptions.
You do NOT need to finish all 1543 keys before a Tier-1 release review.

## Absolute safety rules (both languages)
- Do NOT imply **halal certification**, **allergy safety guarantee**, or **medical certainty**.
- Keep estimates honest ("estimate", "not exact"); keep "not medical advice".
- Keep **zero**, **not tracked**, and **insufficient data** as three DISTINCT meanings.
- Keep destructive/deletion wording unambiguous.
