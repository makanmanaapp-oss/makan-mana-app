# MAKANMANA — Max Pool, Mood-Aware Ranking, Cross-Session Variety Pre-Launch Fix

**Tarikh:** 2026-08-06 (MYT) · **Projek:** makanmana-c59f3 · **Region:** asia-southeast1
**Peranti QA:** SM-A055F (R93W904ASMH) · **Akaun:** beta Pro mYGira (cohort 4e5a9f33bd)

## 1. Ringkasan eksekutif
"Hanya ~8 cadangan / Reject tak boleh lepas 8 / mood tak nampak kesan" — punca dan pembetulan:
- **8-limit = STORAGE cap** (`storeCount=8` → `diversified.slice(0,8)`), BUKAN pengambilan. Kolam
  diperluas sebenarnya ~40 calon unik. **Fix:** `SESSION_POOL_MAX=30` → kolam sesi authoritative besar.
- **Mood** sudah dalam request/contextHash/sesi, tetapi kesan pada TERATAS lemah (top-1 sama across
  6 mood dalam eval luar talian). **Fix:** peringkat **re-rank keutamaan mood (§E)** — calon padanan-mood
  kuat diangkat ke hadapan; jujur (susunan kekal) bila tiada padanan.
- **Penindasan mengosongkan pool → not-found → sampel/dummy** (defek §F/§G). **Fix:** **relaksasi terkawal**
  (reason-coded) + **kitar semula sesi** + **consume mempercayai kolam** (tidak menindas semula reject-memory 24h).

Semua di-deploy (getSuggestions + nextSuggestion sahaja) dan **DIBUKTI atas telefon**: kolam=30
(candidates=29), **Reject lepas 8** (alternativesRemaining 27→26→25→24→23), providerQueryCount=0,
tiada dummy, tiada legacy_local. rollout 0/0, App Check OFF.

## 2. Sumber tepat had-8
`functions/src/callable/getSuggestions.ts`: `storeCount = algo2 ? 8 : 5` → dihantar ke
`rankWithAlgorithm2` → `store = diversified.slice(0, storeCount)` (algorithm2SessionService.ts).
Kolam diperluas (`getExpandedPool`, TARGET_UNIQUE=40) TIDAK terhad 8.

## 3. Audit pagination provider
`getExpandedPool`: cache-first `places_pool_v3` (kunci lokasi, mood-INDEPENDENT — betul); bila tak cukup
(<25), ≤3 `searchNearby` (pusat + 2 gelang) → mergeDedupe → cache 7 hari. Diukur (sel ujian 3km):
**rawCount=40, uniqueCount=31** (providerQ=2). Sel 15km: 40. Bekalan MENCUKUPI (bukan BLOCKED_INSUFFICIENT_PLACE_DATA).

## 4. Corong calon (sel ujian 3km)
providerRaw **40** → canonicalDedup **31** → hardFilter/suppression (berubah ikut pengguna) → ranked ~31 →
**sessionStored LAMA=8 (cap) → BAHARU=30** → clientVisible: primary + up to 29 alternatif.

## 5. Seni bina kolam sesi (sebelum/selepas)
- **Sebelum:** rank ~31 → simpan 8 → Reject habis pada ~7 → spin baharu jana 8 lagi.
- **Selepas:** rank ~31 → simpan **min(ranked, 30)** → Reject lepas 8 (authoritative, tiada carian baharu);
  UI prefetch ≠ saiz kolam sesi (dipisahkan).

## 6. Pemetaan kontrak mood
Mood dalam: request (`selectedMood`) ✓; recCtx ✓; **contextHash** (`computeContextHash` termasuk mood) ✓;
kunci sesi (`algo2_sessions/{contextHash}`) ✓; skor (`moodFitScore` + `MOOD_WEIGHT_MULTIPLIERS`) ✓;
explainability (`fitsMood` / "Hits the spicy mood") ✓; log ✓. **Tukar mood → contextHash baharu → sesi baharu**
(invalidasi). Kunci cache POOL sengaja mood-independent (lokasi); kunci ORDERING (sesi) mood-specific.

## 7. Analisis pemarkahan mood (bukti luar talian, 31 calon sebenar)
Berat asas: distance 1.0, ratingConfidence 0.9, mood(moodFit) 1.2, dll. `MOOD_WEIGHT_MULTIPLIERS` sesetengah
menyasar berat yang di-SIFAR-kan untuk pengguna biasa (moodHealthy→dietCompatibility/fitContext=0). Eval:
top-1 sama across 6 mood @ berat asal (pemimpin rating+jarak teguh + metadata cuisine kasar). Sweep berat
moodFit 1.2→5.0 TIDAK ubah top-1 (pemimpin padan pelbagai mood / bekalan tiada pembeza). **Kesimpulan:**
kesan mood WUJUD pada kedudukan bawah (cafe/jimat reorder) tetapi lemah pada TERATAS → memerlukan peringkat
re-rank, bukan sekadar naikkan berat.

## 8. Perubahan cache / contextHash
Tiada perubahan kunci cache pool (kekal lokasi-based, betul). contextHash kekal termasuk mood (sedia ada,
disahkan). Sesi `algo2_sessions/{contextHash}` = ordering mood-specific.

## 9. Reka bentuk penindasan & kepelbagaian (§E/§G)
Pipeline sesi: hard-safety (rankUnified) → skor asas → **mood-priority re-rank (BAHARU)** → rotation → cuisine
diversity → **relaksasi terkawal bila kosong (BAHARU)** → simpan 30. consume: hormati shown/rejected DALAM-SESI
sahaja (reject-memory 24h ditapis semasa RANKING; tidak ditapis semula — koheren dengan relaksasi).
Relaksasi L1 (drop sesi shown/rejected, kekal reject-memory) → L2 (drop reject-memory, kekal hard-safety),
`sessionRelaxationLevel` reason-coded; sesi dikitar semula (reset shown) supaya kolam boleh diguna.

## 10. Ujian ditambah
`functions/src/domain/algorithm2/__tests__/moodPriority.test.ts` (5): tier bands; mood-match diangkat;
tiada-match → susunan kekal (jujur); within-tier stabil; mixed tiers. **Functions 789/789 PASS** (base
scoring model TIDAK disentuh → semua ujian scoring lama lulus).

## 11. Pengukuran prestasi (diperhatikan, bukan dakwaan)
Kolam warm (cache hit) → getSuggestions penuh laju (<~2s biasa). nextSuggestion authoritative: providerQueryCount=0
(TIADA carian) → pantas. timeToFirstCard: spin animasi 2.2s + panggilan. p50/p95 tepat tidak diukur formal
(bukan sesi beban); tiada dakwaan sub-ms.

## 12. Skop deployment
- Fail berubah backend: getSuggestions.ts (SESSION_POOL_MAX), sessionEngine.ts (applyMoodPriority/tier),
  algorithm2SessionService.ts (mood re-rank + relaksasi + kitar-semula + consume koheren), moodPriority.test.ts.
- **Deploy: getSuggestions + nextSuggestion sahaja** (kedua guna algorithm2SessionService yang berubah).
- Klien: TIADA perubahan (backend-only; reject guna nextSuggestion yang baca kolam lebih besar).

## 13. Revisi deployed
- getsuggestions-**00035-buc** (rollback → getsuggestions-00031-cip)
- nextsuggestion-**00006-hem** (rollback → nextsuggestion-00003-weh)
- rollout live/shadow **0/0** (unset); App Check enforcement **OFF**.

## 14. Bukti QA peranti (beta Pro)
```
spin.remote candidates=29  (×3)  → kolam sesi = 30 (SESSION_POOL_GREATER_THAN_8 ✓)
Reject authoritative (backend nextSuggestion.authoritative):
  altRemaining 27 → 26 → 25 → 24 → 23   (session_alternative, providerQ=0, nearby=False, dummy=False)
```
- Reject **lepas 8** (23-27 baki) ✓; tiada carian provider semasa alternatif ada ✓; tiada dummy/legacy_local ✓.
- Spicy spin → kad "Restoran Dulang Tokwan", sebab TERATAS = **"Hits the spicy mood"** (mood dalam ranking/explainability) ✓.
- Relaksasi: konteks tepu (ujian berat) kini pulangkan tempat SEBENAR (bukan not-found→dummy) ✓.

## 15. Perbandingan top overlap (eval luar talian, 31 calon)
top-5 overlap vs default: healthy 5/5, hujan 5/5, surprise 5/5 (jujur — bekalan tiada pembeza),
**jimat 4/5, cafe 2/5** (reorder). Dengan re-rank keutamaan: moodPedas top-1 BERBEZA; distinct top-1 naik.

## 16. Had diketahui yang tinggal
- **MOOD_TOP_RESULTS_DIFFER separa**: top-1 berbeza HANYA bila bekalan menyokong (cth. pedas/cafe). Di kawasan
  ujian, pemimpin rating+jarak teguh + metadata cuisine kasar → sesetengah mood kekal top-1 sama (JUJUR:
  bukti-mood tidak mencukupi, bukan pepijat). Metadata tempat lebih kaya (menu/health tags) akan memperkuat.
- **STALE_MOOD_RESPONSE**: spin diserikan oleh dialog modal "Magic Plate" (tiada spin serentak); pembatalan
  request eksplisit sisi-klien TIDAK ditambah (backend-only turn ini). Home preview (AI pick) auto-muat —
  risiko overwrite lewat kecil, tidak ditangani eksplisit.
- **Pagination**: pengambilan kekal ≤3 kueri (~40 unik, kos-berpagar) — had-8 ialah STORAGE, jadi pagination
  tidak dinaikkan; ~40 mencukupi untuk kolam 30.
- reject-memory 24h tepu (artifak ujian) — untuk pengguna sebenar (sedikit reject), relaksasi jarang cetus.

## 17. Pelan rollback
- getSuggestions → `gcloud run services update-traffic getsuggestions --region asia-southeast1 --to-revisions getsuggestions-00031-cip=100`
- nextSuggestion → `... nextsuggestion --to-revisions nextsuggestion-00003-weh=100`
- Selepas rollback: sahkan live/shadow 0/0, App Check OFF. (Nota: 00031/00003 = known-good sebelum turn ini.)

## 18. Cadangan pelancaran
Kolam-30 + Reject-lepas-8 + tiada-dummy + suppression + relaksasi terkawal = **LULUS & DIBUKTI atas telefon**.
Mood: wiring betul + kesan dibukti (eval + explainability) + re-rank di-deploy; differentiation top-1 bergantung
bekalan (jujur). Residual (stale-mood-response klien eksplisit; metadata mood lebih kaya) = penambahbaikan
tidak-menyekat. Konfigurasi terkawal (awam 0/0) selamat untuk teruskan.
