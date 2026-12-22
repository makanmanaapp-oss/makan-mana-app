# MakanMana — PART 1 / Phase 1.13A
## Real-Device Canonical QA Completion, Evidence Pack & Final Pass Gate

> **Historical record.** This document records the verified baseline at the phase
> in which it was created. For the latest repository-wide test counts and
> deployment status, refer to `MAKANMANA_PART1_PHASE_1_14A_REVIEW_PACK.md` and
> `MAKANMANA_PART1_CONTROLLED_DEPLOY.md`.

Menyempurnakan bukti peranti fizikal yang tertunggak daripada Phase 1.13
(PARTIAL PASS). Semua QA dijalankan pada peranti fizikal **Samsung Galaxy A05s**
menggunakan binaan **debug sahaja**. **Tiada** deploy, migrasi produksi, suis baca
canonical produksi, atau muat naik Play Console.

---

## 1. Peranti & binaan
| Atribut | Nilai |
|---------|-------|
| Model | SM A055F (Galaxy A05s), ID R93W904ASMH (fizikal) |
| Android | 14 (API 34), 720×1600 @300dpi, arm64 |
| Binaan | Debug (`flutter build apk --debug`) |
| Pakej | com.makanmana.apps v0.1.3 (code 4) |

## 2. Kaedah flag debug (Part A)
Harnes QA **debug sahaja** ditambah di
`lib/features/dev_qa/canonical_qa_harness.dart`, diaktifkan **hanya** apabila
`kDebugMode && bool.fromEnvironment('MM_CANONICAL_QA')`. Ia:
- Merender widget canonical **SEBENAR** (kad, Butiran Kedai, borang pembetulan,
  diagnostik shadow) dengan **fixtures** terkawal — termasuk keadaan yang data
  legasi langsung tidak boleh hasilkan (halal luput, moved/blocked, rating null).
- Menyimpan bahasa/tema/skala dalam **keadaan tempatan** — TIDAK menulis
  SharedPreferences pengguna, Firestore, atau Remote Config.
- Menggunakan `LocalPlaceCorrectionRepository` (mock; ID `MM-RPT-*`).
- Memaparkan banner merah **"DEBUG CANONICAL QA — NOT PRODUCTION"** sepanjang masa.
- Butang **RESET** memulihkan semua lalai selamat (`resetToSafeDefaults`).
- Binaan keluaran & binaan debug biasa (tanpa dart-define) **tidak** memasukkan
  laluan ini — lalai produksi kekal legasi.

## 3. Keputusan QA kad canonical (Part B) — 10 peraturan jujur DISAHKAN VISUAL
| # | Fixture | Bukti pada peranti |
|---|---------|--------------------|
| 1 | Rating null | Tiada "0.0" dipapar |
| 2 | Review count null | "Not enough reviews" (tiada rekaan) |
| 3 | Unknown hours | "Hours not verified" (BUKAN "Open") |
| 4 | Expired hours | "Open status needs recheck" |
| 5 | Estimated price | "RM8-RM12 · Estimated" (berlabel) |
| 6 | Unknown price | "Price unavailable" |
| 7 | Halal possible-non | "Halal status not verified" + amaran |
| 8 | Allergen unknown | "Allergen data incomplete" (caution) |
| 9 | Missing image | Monogram deterministik "NK" (bukan foto palsu) |
| 10 | Sample | Badge "Sample preview only" + tindakan live dimatikan |
Tambahan: skor padanan hanya bila dibekalkan; grid & map preview render; tiada
overflow mendatar pada 720px. Fail: `device_card_*.png`.

## 4. Keputusan Butiran Kedai (Part C)
Portrait + landscape. Banner "Temporarily closed" (ikon+teks), waktu
"Open status needs recheck / Hours not verified", harga "Estimated", halal merchant
claim, provenans approved-cache. Tiada overflow. Fail:
`device_restaurant_detail.png`, `device_restaurant_detail_landscape.png`.

## 5. Keputusan aliran pembetulan (Part D)
Borang menunjukkan banner **"No production data written."**, nilai semasa, nilai
dicadang, bukti pilihan, notis privasi ("identity is not shown publicly"). Pengesahan
jelas ("Description is too short"). Hantar mock → **"Report submitted — Tracking ID:
MM-RPT-000001"** (awalan mock, bukan produksi). Papan kekunci **tidak** menutup medan
input. Fail: `device_correction_form.png`, `device_correction_keyboard.png`,
`device_correction_validation.png`, `device_correction_success.png`.

## 6. Keputusan shadow-read (Part E)
Banner "Legacy result stays user-visible. Canonical read is DIAGNOSTIC ONLY."
Perbandingan medan direkod: rating 0.0→null, open_now→hours_unknown,
price_estimated→price_unknown (amaran kuning); halal_certified→recheck, active→moved,
active→blocked, tajuk berbeza (kritikal merah). Legasi kekal dilihat pengguna. Fail:
`device_shadow_diagnostics.png`.

## 7. Matriks bahasa (Part F)
BM ("Buka sekarang"/"Anggaran"), EN, Mandarin ("营业中"/"预估"/"评价不足"), Tamil
("இப்போது திறந்துள்ளது"/"மதிப்பீடு"/"போதிய மதிப்புரைகள் இல்லை"). Tiada kunci tidak
diterjemah; tiada label campur; pembalut/pemotongan anggun; tiada clip. Fail:
`device_canonical_home_{bm_bright,en_dark,zh,ta}.png`.

## 8. Matriks tema & skala teks (Part F)
Bright + Dark (charcoal, kontras boleh dibaca). Skala teks 1.0 & **1.6** — kawalan
reflow, kad tidak overflow, kekal boleh skrol. Fail: `device_dark_mode.png`,
`device_text_scale_1_6.png`.

## 9. Orientasi (Part F)
Landscape disahkan untuk Butiran Kedai (& kad) — susun atur menyesuaikan, tiada
overflow. Putaran peranti dipulihkan ke auto selepas QA.

## 10. Prestasi (Part G) — diukur, tidak direka
Kaedah: `adb shell am start -W` × 3 setiap satu (binaan **debug**).
- Cold launch TotalTime: **6103 / 4948 / 5029 ms** (median 5029; run 1 tinggi = dexopt).
- Warm launch TotalTime: **91 / 108 / 91 ms** (median 91).
- Tukar halaman harnes: pantas visual; tiada ANR/jank/crash diperhati.
Nota: debug JIT ~200MB + init Firebase — keluaran AOT lebih pantas. Fail:
`timings.txt`.

## 11. Defek ditemui / dibaiki / baki
Tiada defek P0/P1/P2 ditemui semasa QA peranti. Peraturan paparan-jujur bertahan
secara visual dalam semua fixtures, bahasa, tema dan skala. **Tiada** perubahan
kod untuk "melepasi" ujian; **tiada** data unknown diganti nilai dummy.

## 12. Regresi (Part I)
| Suite | Keputusan |
|-------|-----------|
| Backend tsc | EXIT 0 |
| Backend unit | 451/451 |
| Backend emulator | 44/44 |
| Backend rules | 147/147 |
| Flutter analyze | No issues |
| Flutter full test | 630/630 |
| Debug APK (normal + QA) | Built (EXIT 0) |
| CC verify place-data/corrections/migration | 42/31/39 |
| CC build | EXIT 0 |
| CC e2e / a11y | 231 / 75 (tidak berubah — sifar fail CC diubah di 1.13A) |

## 13. Indeks fail bukti (`docs/evidence/phase_1_13a/`)
20 tangkapan skrin wajib + 2 tambahan (keyboard, validation) + `flag_state.txt`,
`timings.txt`, `regression.txt`, `logcat_excerpt.txt`. Tiada maklumat peribadi
pengguna dalam tangkapan skrin (fixtures sintetik).

## 14. Reset selamat (Part J)
Memasang semula APK debug **normal** (tanpa dart-define) → Home legasi render
("Restoran Dulang" kad legasi), **tiada** banner DEBUG, **tiada** diagnostik
canonical. Semua flag pada lalai selamat. Fail: `device_final_safe_legacy.png`.

## 15. Pernyataan keselamatan produksi
Emulator = demo-mm / demo-mm-rules sahaja; Control Center = Mock Mode; semua flag
canonical OFF dalam binaan produksi/normal; harnes debug+define sahaja. **Tiada**
`firebase deploy`, migrasi produksi, suis baca canonical produksi, atau muat naik
Play Console berlaku.

## 16. Status akhir
**PHASE 1.13 — FINAL PASS.** Semua QA automasi, emulator, keselamatan, Control Center
dan **peranti fizikal (Parts B–F)** lulus dengan bukti sebenar (tangkapan skrin +
log + masa). Tiada P0/P1 tinggal. Reset selamat disahkan. Tiada perubahan produksi
tidak selamat.
