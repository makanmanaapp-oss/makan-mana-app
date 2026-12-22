# MAKANMANA — Final Mood + Diet/Fit + Nutrition Suitability Fix

**Tarikh:** 2026-08-07 (MYT) · **Projek:** makanmana-c59f3 · **Region:** asia-southeast1
**Peranti QA:** SM-A055F (R93W904ASMH) · **Akaun:** beta Pro mYGira

## 1. Ringkasan eksekutif
Audit mendapati kebanyakan infrastruktur Mood + Diet/Fit + Keselamatan SUDAH wujud dan betul.
Satu **defek keselamatan-relevan terbukti** dibaiki: isyarat keselamatan/diet/fit TIDAK termasuk
dalam `computeContextHash`, jadi menukar alahan/diet/fitGoal TIDAK membatalkan sesi → laluan
guna-semula/consume boleh menyajikan calon LAMA (pra-perubahan, mungkin bercanggah alahan). **Fix:
`computeSafetyKey` dimasukkan ke contextHash.** Di-deploy getSuggestions sahaja; disahkan (799 ujian +
eval luar talian + regresi peranti). Awam 0/0, App Check OFF, tiada perubahan klien.

## 2. Audit sumber-kebenaran (Part A) — ringkas
| Signal | Source | recCtx | Scoring | Hard/Soft | Status |
|---|---|---|---|---|---|
| allergies | user_profiles.allergies | ✓ | safetyFilter (exclude) | **HARD** | sedia ada ✓ |
| halalPreference | user_profiles.halalPreference | ✓ | safetyFilter non-halal exclude + halalConfidence | **HARD** (explicit non-halal) | sedia ada ✓ |
| dietTypes/dietType | user_profiles | ✓ | dietCompatibility (0.2 mismatch) | SOFT + honest label | sedia ada ✓ |
| spicyPreference | user_profiles | ✓ | moodFit (pedas hormati sensitiviti) | SOFT | sedia ada ✓ |
| fitGoal | fitness_profiles.mainGoal | ✓ | fitContext (evidence-gated ≤0.85) | SOFT (evidence) | sedia ada ✓ |
| sportMood/trainingDay | fitness_profiles | ✓ | sportContext (evidence-gated) | SOFT (evidence) | sedia ada ✓ |
| calorie/proteinTarget | fitness_profiles | ✓ | (target hydrated; lihat §8) | — | sedia ada (soft) |
| mood | client selectedMood | ✓ | moodFit + MOOD_WEIGHT_MULTIPLIERS + mood-priority re-rank | SOFT | sedia ada ✓ |
| recent meals | users/{uid}/meals | ✓ | variety/foodMemory/repeat | SOFT | sedia ada ✓ |
| **contextHash safety** | — | — | — | — | **DEFEK → FIXED** |

## 3. Konteks pengesyoran kanonikal (Part B)
Satu `RecommendationUserContext` (recommendationContext.ts) + pembina tunggal
`buildRecCtxFromHydration` digunakan oleh getSuggestions + getNearbyPlaces → makna kanonikal sama
merentas Home/Spin/Explore. Normalisasi: mood ID (client), diet (dietTypes+dietType→set),
fitGoal (fitness.mainGoal), allergy set, meal context (timeSegment), sport (sportMood/trainingDay).

## 4-7. Mood / Diet / Allergy-Halal / Fit
- **Mood**: moodFit (moodJimat/Pedas/Cafe/Healthy/Nearby/HighRating/Lapar/Supper/Hujan/Surprise) +
  MOOD_WEIGHT_MULTIPLIERS + **peringkat mood-priority re-rank** (calon padanan-mood kuat diangkat;
  jujur bila tiada padanan).
- **Allergy**: `safetyFilter.hasAllergyConflict` → **HARD exclude** (token seafood/shellfish/kacang/
  telur/susu/gluten). Bukan penalti.
- **Halal**: `hasExplicitNonHalal` + halalPreference → **HARD exclude** (pork/babi/lard/char siu…) +
  halalConfidence boost untuk halal-positive.
- **Diet**: SOFT (dietCompatibility 0.2 mismatch) + label jujur — restoran-level tidak cukup untuk
  hard-exclude satu hidangan (Part I); alahan (risiko silang-cemar) = hard, diet-pilihan = soft.
- **Fit goal**: evidence-gated fitContext (tag klasifikasi = level 1 → ≤0.85; level 2 nutrisi disahkan
  TIDAK PERNAH dicapai → tiada dakwaan makro). muscle_gain→protein, lose_weight→healthy-tag, dll.

## 8. Keyakinan nutrisi (Part D) — DATA LIMIT JUJUR
Tiada nutrisi per-item disahkan dalam data tempat. Tahap bukti: 0 (tiada tag) / 1 (tag klasifikasi,
≤0.85) / **2 tidak pernah dicapai**. Isyarat jujur `nutrition_not_verified` ditambah bila Fit/Sport
aktif. **Ranking bajet-kalori-baki TIDAK dibina** (akan memerlukan nutrisi disahkan → melanggar
"jangan reka ketepatan"). Fit mempengaruhi ranking melalui fitContext berpagar-bukti sahaja.

## 9. Calorie Scan (Part J)
saveScanMeal simpan meal (idempoten, Pro-gated). Meal → recentMealPlaceIds/cuisines → mempengaruhi
variety/repeat-suppression + Food Memory pada cadangan seterusnya. **TIDAK** dijadikan bajet kalori
(nutrisi tak disahkan). Pembetulan pengguna override anggaran; padam meal pulihkan sejarah. Ini
propagation JUJUR (sejarah-makanan), bukan dakwaan-kalori.

## 10. Sport Mood (Part K)
sportMood + trainingDay + recoveryContext dihidrat → sportContext (evidence-gated: pre→carb,
post/recovery→protein, endurance→energy). Kini JUGA dalam safetyKey→contextHash (tukar training
context → sesi baharu).

## 11. Matriks konflik Mood × Diet (Part G)
Bukti eval luar talian (31 calon):
| Konflik | Keputusan |
|---|---|
| Pedas mood + dairy allergy | allergen HARD-removed (30/31); mood rerank calon SELAMAT → top1 Meokja. Hard safety > mood ✓ |
| Halal-required | rerank top ke Malay halal-friendly (Sambal Bakar) ✓ |
| muscle_gain | protein places naik (Ayam Gepuk →#4) ✓ |
| vegetarian | daging-berat turun (Ayam Gepuk keluar top5) ✓ |
| lose_weight / healthy (tiada supply sihat) | susunan kekal + sebab jujur (INSUFFICIENT_MOOD_METADATA / no healthy supply) ✓ |
Spicy-sensitiviti = SOFT (spicyPreference≤1 turunkan moodFit pedas); tiada medan medikal "gastritis"
(app tiada) → sekatan pedas dikendali sebagai keutamaan lembut, bukan hard.

## 12. Seni bina ranking (Part H)
hard-safety (allergy/halal + closed utk eat-now) → unified V2 score (diet/fit/mood/budget/quality) →
mood-priority re-rank → rotation → cuisine diversity → controlled relaxation (reason-coded) → store.
Rating/distance tidak boleh menghapus mood (mood-priority tier); mood tidak dipaksa bila metadata
tidak menyokong (sebab jujur).

## 13. ContextHash / cache (Part L) — THE FIX
`computeSafetyKey({allergies,halal,dietTypes/dietType,fitGoal,sportMood,trainingDay})` (hash 12-hex,
tiada nilai mentah) dimasukkan ke `computeContextHash` (sk). getSuggestions hidrat profile+fitness
AWAL, kira safetyKey, guna dalam KEDUA-DUA computeContextHash (early-reuse + full). Kesan:
```
MOOD_IN_CONTEXT_HASH=true  DIET_IN_CONTEXT_HASH=true  ALLERGY_IN_CONTEXT_HASH=true
HALAL_IN_CONTEXT_HASH=true  FIT_GOAL_IN_CONTEXT_HASH=true  TRAINING_CONTEXT_IN_CONTEXT_HASH=true
```
(NUTRITION_BAND: tidak dimasukkan — soft, tiada nutrisi disahkan; dikira semula setiap spin penuh.)
Menukar mana-mana sekatan keras → contextHash baharu → sesi di-rank semula → tiada calon lama
bercanggah via guna-semula/consume.

## 14. Explainability (Part N)
matchReasonKeys (fitsMood/withinBudget/matchesFavourite/highRating/suitsFitGoal/halalFriendly/…) +
negativeSignals JUJUR (price_estimated/hours_unverified/halal_status_unknown/nutrition_not_verified/…).
Tiada dakwaan medikal/kalori-tepat/allergen-free.

## 15. Ujian (Part R)
- Functions: typecheck bersih; **npm test 799/799 PASS** (+10 contextSafetyKey; +5 moodPriority prior;
  safetyFilter/scoring/rollout/session sedia ada).
- Klien: TIDAK berubah (fix backend-sahaja) → 769 Flutter kekal dari turn lalu.

## 16. Offline evaluation (Part S) — 31 calon sebenar, sel 3km
```
baseline            eligible=31 top1=Andra
allergy_dairy       eligible=30 removed=1(allergy)     ← HARD FILTER
halal_required      eligible=31 top1=Sambal Bakar      ← HALAL RERANK
vegetarian          top5 reorder (Richeese in, Ayam Gepuk out)
fit_muscle_gain     top5 reorder (Ayam Gepuk →#4 protein)
mood_pedas          top1=Meokja, top5 fully different  ← MOOD EFFECT
mood_healthy        = baseline (honest: no healthy supply)
conflict pedas+dairy eligible=30 (allergen removed) + mood rerank ← SAFETY > MOOD
```

## 17. Device QA
- **Regresi selepas safetyKey re-key (PASS):** cold-launch beta → spin contextHash=SET(24) →
  reject **session_alternative altRem=27 providerQ=0 poolExhausted=false nextPlace real** → pool ~30,
  authoritative reject, tiada dummy/legacy dikekalkan.
- **Mood distinct + pool30 + authoritative reject + Explore31:** dibukti turn terdahulu (5 contextHash
  berbeza; 27→…→21 decrement; Explore 8→31).
- **Diet/allergy/fit/scan/sport behavioral:** TIDAK dijalankan atas peranti untuk elak mengubah data
  perubatan owner + dedah alahan sebenar dalam log (arahan). Dibukti via eval luar talian (kolam
  sebenar + profil sintetik) + ujian unit + **kod hard-filter yang di-deploy** + log backend.

## 18. Deployment (Part V)
```
FILES_CHANGED=3 (sessionEngine.ts, getSuggestions.ts, contextSafetyKey.test.ts)
FUNCTIONS_CHANGED=getSuggestions   CLIENT_FILES_CHANGED=0   SCHEMA_CHANGES=none
CONTEXT_HASH_CHANGED=yes (safetyKey added)   SAFETY_FILTER_CHANGED=no (already hard)
DEPLOY_TARGETS=functions:getSuggestions only
```
getsuggestions-**00036-buf** (rollback getsuggestions-00035-buc). nextsuggestion-00006-hem +
getnearbyplaces-00019-reg UNTOUCHED. rollout live/shadow 0/0; App Check OFF.

## 19. Rollback
`gcloud run services update-traffic getsuggestions --region asia-southeast1 --to-revisions getsuggestions-00035-buc=100`
(00035-buc confirmed Ready prior). Rollback if unsafe card / allergy filter fails / dummy-legacy /
pool regress / profile leak / rollout change / error spike.

## 20. Had diketahui
- Tiada nutrisi per-item disahkan → tiada ranking bajet-kalori; Fit = evidence-gated (jujur).
- Calorie Scan → sejarah-makanan (variety/memory), bukan bajet kalori.
- Diet = soft (restoran-level); alahan/halal = hard. (Menu-level hard-filter memerlukan data menu.)
- On-device diet/allergy/fit/scan/sport behavioral QA diganti offline+ujian (lindungi data medikal owner).
- NUTRITION_BAND tidak dalam contextHash (soft; dikira semula setiap spin).

## 21. Cadangan pelancaran
Mood + Diet/Fit menghasilkan perubahan ranking yang NYATA, SELAMAT (hard safety mengatasi mood),
dan JUJUR (evidence-gated, tiada dakwaan nutrisi palsu). Defek cache keselamatan ditutup (safetyKey).
Konfigurasi terkawal (awam 0/0, enforcement OFF) — **selamat untuk teruskan**; pengaktifan rollout
awam kekal keputusan berasingan (di luar skop, tidak diaktifkan).
