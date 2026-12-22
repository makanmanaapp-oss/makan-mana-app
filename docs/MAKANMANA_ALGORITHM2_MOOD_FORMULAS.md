# Algorithm 2 — Mood Formulas (Phase 2.3)

Each mood has **(a)** a `moodFit` component (cuisine/tag/price/time compatibility, 0..1) and
**(b)** weight multipliers on base weights (`MOOD_WEIGHT_MULTIPLIERS`). Both are deterministic and
proven to reorder in `unifiedScoring.test.ts` (O7–O14).

| Mood | moodFit signal | Weight multipliers | Safety notes |
|---|---|---|---|
| moodNearby | ≤1.5km → 1, ≤3km → 0.55, else 0.2 | distance ×1.9, availability ×1.3 | confirmed-open still matters |
| moodHighRating | ≥4.5 → 1, ≥4.0 → 0.6, else 0.2 | ratingConfidence ×2.2, placeQuality ×1.6 | rating uses review-count confidence (no 5.0/2 blind win) |
| moodJimat | price≤1 → 1, ==2 → 0.55, else 0.15 | budget ×2.0, spendingContext ×1.6 | overspend promotes cheaper valid options |
| moodHealthy | healthy tags → 1 else 0.3 | dietCompatibility ×1.9, fitContext ×1.4 | never fabricates nutrition |
| moodCafe | cafe/bakery/dessert tags → 1 else 0.3 | cuisinePreference ×1.2 | atmosphere only when tag evidence exists |
| moodLapar | filling cuisines → 0.9 else 0.65 | distance ×1.3, availability ×1.4 | confirmed open + closer; no invented portions |
| moodPedas | spicy tags → 1; if spicyPref≤1 & spicy → 0.6 | — | respects spice sensitivity |
| moodSupper | late/24h/mamak tags → 1 else 0.45 | availability ×1.8, distance ×1.2 | unknown-hours penalized (`hours_unverified`) |
| moodHujan | comfort/soup/noodle tags → 1 else 0.45 | distance ×1.1 | manual mood (no live weather); sensible distance |
| moodSurprise | 0.7 flat | exploration ×2.2, variety ×1.5 | never violates safety/budget hard constraints |

`moodFit` is weighted by `WEIGHTS_V2.mood = 1.2`. Reject-reason multipliers stack on top
(`too_far` → distance ×1.4, `too_expensive` → budget ×1.4, spending ×1.2).

Proven reorders (tests): Nearby vs HighRating flip the top result (O7); Jimat → cheap first (O9);
Healthy → healthy first (O10); Cafe → cafe first (O11); Supper → verified-open late first (O13).
