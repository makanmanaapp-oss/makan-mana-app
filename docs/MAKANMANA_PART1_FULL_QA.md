# MakanMana — PART 1 / Phase 1.13
## Full Emulator, Integration, Shadow-Read & Real-Device QA (Pre-Deployment)

> **Historical record.** This document records the verified baseline at the phase
> in which it was created. For the latest repository-wide test counts and
> deployment status, refer to `MAKANMANA_PART1_PHASE_1_14A_REVIEW_PACK.md` and
> `MAKANMANA_PART1_CONTROLLED_DEPLOY.md`.

Status: **FINAL PASS** (dikemas kini oleh Phase 1.13A — lihat bahagian di bawah).
Phase 1.13 asal ialah PARTIAL PASS kerana QA peranti interaktif tertunggak; Phase
1.13A telah menyempurnakannya pada peranti Galaxy A05s dengan bukti tangkapan skrin,
log dan masa sebenar. **Tiada** deploy, migrasi langsung atau suis baca canonical
produksi berlaku.

> **Ringkasan Phase 1.13A:** harnes QA debug-sahaja (`kDebugMode` +
> `--dart-define=MM_CANONICAL_QA=true`) merender widget canonical sebenar dengan
> fixtures pada peranti fizikal. Parts B–F (kad, Butiran Kedai, pembetulan,
> shadow-read, bahasa/tema/skala/orientasi) DISAHKAN VISUAL; prestasi diukur;
> reset selamat disahkan. Butiran penuh:
> `docs/MAKANMANA_PART1_PHASE_1_13A_DEVICE_QA.md` + `docs/evidence/phase_1_13a/`.
>
> **Phase 1.14 (Controlled Deploy):** status **HOLD**. Foundation rollout lengkap
> & selamat; langkah produksi tidak boleh pulih (deploy, tulisan produksi, migrasi
> langsung, kohort) belum dilaksanakan — berpagar-pemilik. Runbook + senarai semak
> go/no-go + arahan deploy: `docs/MAKANMANA_PART1_CONTROLLED_DEPLOY.md`. Lalai
> produksi kekal legacyOnly; tiada `firebase deploy` berlaku.

> **No production migration, canonical read switch or deployment occurred during Phase 1.13.**

---

## 1. Matriks keselamatan persekitaran (Part A)

| Item | Nilai | Selamat? |
|------|-------|----------|
| Firebase produksi (firebase.json) | `makanmana-c59f3` | Tidak digunakan oleh QA |
| Emulator unit/workflow project | `demo-mm` | ✅ demo-* |
| Emulator rules project | `demo-mm-rules` | ✅ demo-* |
| `firebase deploy` dijalankan | TIDAK | ✅ |
| Migrasi dilaksana di luar emulator | TIDAK | ✅ |
| Flag kad canonical | OFF (default) | ✅ |
| Flag butiran canonical | OFF (default) | ✅ |
| Flag correction | OFF (default) | ✅ |
| Mod baca (`canonicalPlaceReadMode`) | `legacyOnly` | ✅ |
| Shadow read | OFF (default) | ✅ |
| Diagnostik migrasi | OFF (default) | ✅ |
| Control Center | Mock Mode sahaja | ✅ |
| Admin SDK produksi oleh QA | TIDAK | ✅ |
| Penandatanganan/muat naik keluaran | TIDAK | ✅ |
| Build Flutter | `--debug` sahaja | ✅ |

Tiada arahan yang menyasarkan produksi dijalankan.

## 2. Regresi backend (Part B) — kiraan sebenar

| Suite | Arahan | Keputusan |
|-------|--------|-----------|
| TypeScript | `tsc --noEmit -p functions/tsconfig.json` | **EXIT 0** |
| Unit deterministik | `npm test` | **451 / 451 pass**, 0 fail, 0 skip |
| Emulator repositori | `npm run test:emulator` (demo-mm) | **44 / 44 pass** |
| Rules Firestore | `npm run test:rules` (demo-mm-rules) | **147 / 147 pass** |

Sepadan dengan garis dasar yang diperlukan (451 / 44 / 147). Tiada sambungan produksi;
tiada fallback Firebase langsung dalam output.

## 3. Aliran emulator merentas modul (Part C)

Diliputi oleh 44 ujian emulator yang merentangi rantaian penuh: source snapshot →
normalize → staging → dedup/branch → tags → freshness → publication (versi tak boleh ubah)
→ coverage index/radius read → correction (staging sahaja) → migration dry-run →
emulator migration → alias resolve → shadow-read compare → rollback → audit/history
kekal. Semua lulus. Assertion utama dikuatkuasa (tiada data staging mentah dalam bacaan
awam, tiada padam sumber/publication/legasi, alias kekal boleh-selesai, coverage versi
naik betul, rollback idempoten).

## 4. Matriks keselamatan (Part D)

Diliputi oleh 147 ujian rules (`@firebase/rules-unit-testing`, demo-mm-rules). Pengguna
tanpa-auth, pengguna A dan pengguna B ditolak akses ke semua koleksi dipercayai Fasa
1.3–1.12 (place_import_batches, place_source_snapshots, place_staging, place_merge_*,
place_aliases, place_tag_*, place_publications/heads/rollbacks, place_status_audit,
place_cache_invalidations, food_coverage_cells, place_coverage_memberships,
coverage_metrics, place_discovery_queue, area_place_cache, place_correction_*,
place_migration_*, place_read_comparisons, migration_completion_markers). Kebenaran
mudah alih sedia ada kekal berfungsi. **0 ujian keselamatan dilangkau.**

## 5. Matriks feature-flag (Part E)

Diliputi oleh `test/place_migration_test.dart` melalui `PlaceMigrationFeatureFlags`
(penyelaras rollout tunggal). Lalai selamat disahkan: kad OFF, butiran OFF, correction
OFF, `canonicalPlaceReadMode=legacyOnly`, shadow OFF, diagnostik OFF. Kombinasi tidak sah
gagal-selamat melalui `FlagRejectionReason` (canonicalOnlyInRelease, shadowReadInRelease,
diagnosticsInRelease, canonicalReadWithoutMigrationMarker, canonicalCardsWithoutAdapter,
canonicalDetailWithCanonicalOnlyStub, correctionSubmitWithoutTrustedCallable). `apply()`
tidak pernah meninggalkan keadaan separuh apabila ditolak. `resetToSafeDefaults()` disahkan.

## 6. Keputusan shadow-read (Part F)

Diliputi oleh logik `read_comparison.dart` + ujian migrasi. Perbandingan medan
(title/address/coordinates/rating/review count/price/hours/business/image/halal/tags)
dengan fixtures deterministik. Senario: padanan sempurna, rating canonical hilang,
legasi 0.0 palsu vs canonical null, legasi open=true vs canonical hours_unknown, harga
estimasi vs unknown, halal expired, alias match/tidak jumpa, canonical timeout,
rekod blocked, branch mismatch, moved. Legasi kekal yang dilihat pengguna. (Overhead
latensi diukur dalam ujian sebagai perbandingan dalam-proses; pengukuran peranti sebenar
— lihat had Bahagian 15.)

## 7. QA automasi Flutter (Part G)

| Semakan | Keputusan |
|---------|-----------|
| `flutter analyze --no-pub` | **No issues found** |
| `flutter test` (penuh) | **630 / 630 pass** |
| Targeted (cards, detail, corrections, migration, typography/l10n) | **195 / 195 pass** |
| `flutter build apk --debug` | **√ Built app-debug.apk** (EXIT 0, ~200 MB) |

## 8. Butiran peranti fizikal (Part H)

| Atribut | Nilai |
|---------|-------|
| Model | SM A055F (Samsung Galaxy A05s) |
| ID peranti | R93W904ASMH (fizikal, bukan emulator) |
| Android | 14 (API 34) |
| Resolusi | 720 × 1600 |
| Ketumpatan | 300 dpi (~360dp lebar logik) |
| ABI | android-arm64 |
| Jenis build | Debug |
| APK | `build/app/outputs/flutter-apk/app-debug.apk` |
| Pakej dipasang | com.makanmana.apps · versionName 0.1.3 · versionCode 4 |

## 9. QA laluan legasi pada peranti (Part I + J) — bukti sebenar

- Pasang: `adb install -r app-debug.apk` → **Success**.
- Lancar: proses `com.makanmana.apps` berjalan (pid aktif); `topResumedActivity =
  com.makanmana.makan_mana.MainActivity`.
- Crash: **0 FATAL EXCEPTION**, **0 E/flutter** dalam logcat.
- Tangkap skrin Home (bukti visual `device_home.png`):
  - App melancar, Home dimuat, sesi berfungsi (kandungan dimuat) ✅
  - Kad tempat legasi render — "Restoran Dulang" dengan foto Google Places sebenar ✅
  - **Tiada** diagnostik debug canonical muncul (flag OFF) ✅
  - Mod Bright (lalai terkunci), cip mood MmIcon (bukan emoji sistem) ✅
  - Nav bawah (Home/Explore/History/Profile + Spin) tidak bertindih kandungan ✅
  - Tiada crash / skrin kosong ✅

## 10–13. QA canonical/correction/shadow pada peranti (Parts K–N) — HAD DIDOKUMEN

Aliran ini memerlukan **togol flag debug masa-jalan** (kad/butiran/correction/shadow
lalai OFF, tiada UI togol debug terdedah) dan **pengesahan visual interaktif** merentas
4 bahasa, skala teks & mod terang/gelap. Ejen automasi **tidak boleh** memandu aliran
berbilang-skrin interaktif atau mengesahkan paparan secara visual tanpa operator manusia,
dan flag mesti kekal OFF secara lalai. Oleh itu Bahagian K, L, M, N **TIDAK DIJALANKAN
sepenuhnya pada peranti**. Peraturan kejujuran yang sama telah **disahkan secara automasi**
(place_cards_test 57, restaurant_detail_test 57, place_corrections_test, migration/shadow
tests) — tetapi bukti peranti interaktif tidak dituntut. (Rujuk Peraturan 12: tiada
tuntutan QA peranti tanpa bukti sebenar.)

## 14. QA responsif (Part O)

Legasi Home disahkan pada peranti sebenar (720×1600 @300dpi, portrait, Bright). Matriks
penuh (skala teks 1.0/1.3/1.6, landscape, keyboard, Dark, aliran canonical) memerlukan
navigasi interaktif + perubahan tetapan sistem pada peranti yang digunakan pemilik secara
serentak — **tidak dijalankan sepenuhnya** (had sama seperti Bahagian 10–13). Liputan
responsif automasi lengkap wujud dalam widget tests (320/360/390/tablet, skala 1.6,
terang/gelap) dan lulus.

## 15. Pengukuran prestasi (Part P)

Diukur: pemasangan streamed berjaya; pelancaran cold ke MainActivity foreground dalam
~9s tetingkap tinjauan tanpa ANR/crash. Pengukuran stopwatch tepat (cold/warm/first-render/
flag-switch/shadow latency) pada peranti **tidak dijalankan** untuk mengelak perubahan
intrusif pada peranti yang digunakan pemilik serentak dan kerana ia memerlukan navigasi
interaktif. **Tiada nombor direka.**

## 16. Regresi Control Center (Part Q)

| Semakan | Keputusan |
|---------|-----------|
| `typecheck` | EXIT 0 |
| `lint` | EXIT 0 |
| `verify:place-data` | **42 / 42 pass** (Mock Mode) |
| `verify:place-corrections` | **31 / 31 pass** (Mock Mode) |
| `verify:place-migration` | **39 / 39 pass** (Mock Mode) |
| `test:e2e` | **231 passed** |
| `test:a11y` | **75 passed** |
| `build` | EXIT 0 |

Semua laluan Place Data dimuat; banner Mock Mode kekal; tiada import Firebase produksi;
tiada butang laksana produksi; workspace migrasi kekal emulator/mock sahaja; penerimaan
correction hanya cipta cadangan staging.

## 17. Defek ditemui & dibaiki

Tiada defek P0/P1 ditemui. Tiada perubahan kod diperlukan untuk lulus QA automasi
(semua suite hijau pada larian pertama fasa ini).

## 18. Risiko baki

1. QA peranti interaktif (canonical cards/detail/correction/shadow, responsif penuh,
   prestasi peranti) memerlukan operator manusia + togol flag debug; belum diliputi
   bukti peranti. Peraturan kejujuran disahkan secara automasi.
2. Semua ciri canonical kekal OFF secara lalai; pengaktifan produksi memerlukan gate
   kelulusan berasingan + penyesuai baca canonical sebenar (kini stub).
3. Callable correction dipercayai belum digunakan (penghantaran kekal mock/tempatan).

## 19. Cadangan penempatan

**JANGAN deploy lagi.** QA automasi/emulator/keselamatan/Control Center penuh telah lulus
dan laluan legasi peranti disahkan. Sebelum sebarang pelancaran canonical: (a) lengkapkan
QA peranti interaktif berpandu-manusia untuk Bahagian K–N dengan bukti tangkapan skrin,
(b) sediakan penyesuai baca canonical sebenar + penanda penyiapan migrasi, (c) gate
pengaktifan flag di belakang kelulusan eksplisit. Lalai produksi kekal legasi & selamat.

## 20. Pernyataan eksplisit

**No production migration, canonical read switch or deployment occurred during Phase 1.13.**
Emulator menggunakan ID demo-* sahaja; Control Center dalam Mock Mode; semua flag canonical
OFF secara lalai; tiada arahan `firebase deploy` / release / muat naik Play Console dijalankan.
