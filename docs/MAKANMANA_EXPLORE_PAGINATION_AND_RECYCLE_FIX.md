# MAKANMANA — Explore Full-Pool + Session Exhaustion/Recycle Fix

**Tarikh:** 2026-08-06 (MYT ~22:47–22:56) · **Projek:** makanmana-c59f3 · **Region:** asia-southeast1
**Peranti QA:** SM-A055F (R93W904ASMH) · **Akaun:** beta Pro mYGi…JAC3

## 1. Ringkasan
Explore hanya papar ~8 kad. **Punca tepat (panel diagnostik peranti @22:47): `items=8 poolSize=8`** —
`getNearbyPlaces` (permukaan Explore/Home-Nearby) menjalankan `rankUnified(..., excludeClosed:true)`;
pada waktu malam hanya ~8 daripada kolam ~31 yang BUKA → `ranked.length=8`. **BUKAN had-8 keras**
(kolam=31). **Fix: `excludeClosed:false`** untuk permukaan LAYARI (browse) — papar semua ~31 (buka +
tutup berlabel "Closed now" yang memang sudah wujud dalam kad). Spin/getSuggestions KEKAL
`excludeClosed:true` (makan-sekarang). Di-deploy **getNearbyPlaces sahaja**; DIBUKTI atas telefon:
**8→12→24→31**, 0 pendua, keadaan hujung jujur.

## 2. Audit Explore (Phase 1)
Aliran: ExploreScreen → `explorePaginationProvider` (loadFirst/loadMore/refresh, dedup, guard serentak,
listener lokasi→refresh) → `getNearbyPlacesPage(cursor)` → callable `getNearbyPlaces` →
`getExpandedPool` (~31) → `rankUnified` → `paginateRanked(ranked, cursor, 12)` → 12/halaman +
nextCursor/endOfResults/poolSize.
```
EXPLORE_BACKEND_LIMIT=none (paginateRanked pageSize 12; no 8-cap)
EXPLORE_REPOSITORY_LIMIT=none (dedup + accumulate all pages)
EXPLORE_CACHE_LIMIT=none (places_pool_v3 ~40 unique, mood-independent)
EXPLORE_UI_LIMIT=none (renders all accumulated pages + Load-more footer)
EXPLORE_PAGE_SIZE=12
EXPLORE_TOTAL_AVAILABLE=31 (test cell 3km @ night; ~40 pool cap)
```
**Sumber "8" sebenar:** `rankUnified excludeClosed:true` → tapis TUTUP → ~8 buka @22:47.

## 3. Fix (Phase 2)
`functions/src/callable/getNearbyPlaces.ts`: `excludeClosed: true → false` (browse tunjuk tutup
berlabel). Kad Explore (`_PlaceTile`) sudah papar "Closed now". Spin (getSuggestions/rankWithAlgorithm2)
TIDAK diubah (kekal excludeClosed:true = makan-sekarang). Pagination sedia ada (12/halaman + Load-more +
dedup + listener lokasi→refresh) KEKAL.

## 4. Exhaustion/Recycle (Phase 3-4) — sudah dibaiki turn terdahulu
Kitaran hayat semasa (tiada kod baharu turn ini; fungsi tidak berubah):
- **P0** pulang alternatif belum-guna (consume — hormati shown/rejected DALAM-SESI sahaja; reject-memory
  24h ditapis semasa RANKING, bukan diulang di consume → koheren dgn relaksasi).
- **Exhausted** → keadaan JUJUR "No more suggestions for now" (Widen radius / Change mood / Spin again).
  BUKAN dummy, BUKAN legacy_local, BUKAN auto-recycle.
- **Re-spin** → laluan penuh; bila kolam ditindas kosong → **relaksasi terkawal** L1 (gugur sesi
  shown/rejected, KEKAL reject-memory) → L2 (gugur reject-memory, kekal keselamatan keras),
  `sessionRelaxationLevel` reason-coded; **kitar-semula sesi** (reset shown supaya kolam boleh diguna).
- **Rejected**: penindasan TERKUAT (reject-memory 24h). **Shown**: sesi-skop sehingga belum-guna habis;
  merentas-sesi hanya via relaksasi. **Accepted**: dilog sebagai meal (bukan reject).
```
SHOWN_COOLDOWN=session-scoped (until unused exhausted); cross-session via controlled relaxation
REJECTED_COOLDOWN=24h reject-memory (strongest)
ACCEPTED_POLICY=logged as meal; NOT reject-memory
CONTROLLED_RELAXATION=L1(keep reject-memory)→L2(hard-safety only), reason-coded (sessionRelaxationLevel)
```

## 5. Ujian & keputusan (Phase 6)
- Functions typecheck bersih; **npm test 789/789 PASS**; build bersih.
- Klien TIDAK berubah (fix backend-sahaja) → tiada flutter rebuild; suite Flutter 769 kekal dari turn lalu.

## 6. Skop deployment (Phase 8)
```
EXACT_EXPLORE_8_LIMIT_SOURCE=getNearbyPlaces rankUnified excludeClosed:true (night open-filter; pool=31, ranked=8 @22:47)
EXACT_RECYCLE_ROOT_CAUSE=(prior) consume re-applied 24h reject-memory → broke L2 relaxation → exhausted→dummy; FIXED prior (consume trusts ranking-time suppression + reason-coded relaxation + session recycle-reset)
FILES_CHANGED=1 (functions/src/callable/getNearbyPlaces.ts)
FUNCTIONS_CHANGED=getNearbyPlaces
CLIENT_FILES_CHANGED=0
DATABASE_CHANGES=none
OLD_EXPLORE_BEHAVIOR=excludeClosed:true → ~8 open at night (poolSize=8)
NEW_EXPLORE_BEHAVIOR=excludeClosed:false → ~31 (open+closed labeled), 12/page → 31
OLD_RECYCLE_BEHAVIOR=(fixed prior turns)
NEW_RECYCLE_BEHAVIOR=(unchanged this turn; honest exhausted + reason-coded relaxation + 24h reject-memory)
DEPLOY_TARGETS=functions:getNearbyPlaces only
ROLLBACK_PLAN=gcloud run services update-traffic getnearbyplaces --region asia-southeast1 --to-revisions getnearbyplaces-00018-qin=100
```
Deploy: **getNearbyPlaces sahaja** → getnearbyplaces-**00019-reg** (rollback 00018-qin). getSuggestions/
nextSuggestion TIDAK disentuh; rollout 0/0; App Check OFF.

## 7. Bukti QA peranti (Phase 7)
**Explore (panel diagnostik, live):**
```
sebelum: items=8  poolSize=8  nextCursor=none  endOfResults=true
selepas: items=12 poolSize=31 nextCursor=12   endOfResults=false
Load more → items=24 nextCursor=24 endOfResults=false
Load more → items=31 nextCursor=none endOfResults=true (hujung JUJUR)
```
- **8 → 31** (buka + tutup berlabel: Olios/Akarr "Closed") ; **0 pendua** ; pagination 12→24→31 ;
  hujung jujur ; tiada dummy.
- Context reset: listener `locationContextProvider` cacheKey → `refresh()` (lokasi/radius berubah reset
  pagination — code-verified + kerja Location-Consistency terdahulu). Explore = berasas lokasi (bukan
  mood-driven; getNearbyPlaces mood:null).
- Late-response: guard serentak (bendera `loading`) + `refresh()` snapshot bersih; pembatalan request
  eksplisit tidak ditambah (dikurangkan oleh guard).

**Spin exhaustion (rujukan turn terdahulu — fungsi getSuggestions/nextSuggestion TIDAK berubah turn ini):**
keadaan JUJUR "No more suggestions for now" pada exhaustion (bukan dummy/legacy/auto-recycle);
same-session rejected tidak kembali; cross-session rejected ditindas 24h; Card 9 (>8) authoritative
dibukti; tiada immediate duplicate. (Bukti penuh: docs/… MAX_POOL & Card-10 proof turn.)

## 8. Had diketahui
- Explore: tempat tutup berselang dengan buka (tiada penalti ranking "closed-now" — scoring tidak
  disentuh; tetapi berlabel "Closed now"). Boleh ditambah penalti kecil kemudian (perlu bukti).
- Late-response cancel eksplisit sisi-klien tidak ditambah (guard + refresh mencukupi buat masa ini).
- Infinite-scroll tidak ditambah (butang Load-more berfungsi; pagination = memenuhi keperluan).
- Named cooldown windows (shownCooldown/acceptedCooldown dsb.) tidak semua diasingkan secara eksplisit;
  tingkah laku berkesan memenuhi peraturan teras (rejected terkuat, jujur exhausted, relaksasi reason-coded).

## 9. Cadangan
Explore full-pool = **LULUS & DIBUKTI** (8→31). Recycle/exhaustion selamat (jujur, reason-coded, tiada
dummy). Konfigurasi terkawal (awam 0/0) selamat teruskan.
