# MAKANMANA — Pre-Public Launch Candidate Gate

**Tarikh:** 2026-08-06 (MYT) · **Projek:** makanmana-c59f3 · **Region:** asia-southeast1
**Pakej:** com.makanmana.apps · **Peranti QA:** SM-A055F (R93W904ASMH)

## Keputusan ringkas
Semua yang boleh disiapkan tanpa Google Play **LULUS** (audit, QA statik, binaan release APK+AAB,
QA peranti Algorithm 2, baseline produksi). **BLOCKER:** Phase 4–5 memerlukan muat naik ke Google
Play Internal Testing + pasang dari Play + pengesahan Play Integrity. Saya **tiada akses Play Console**
(kredensial/interaktif) dan Play Integrity hanya boleh mengesahkan pemasangan Play-signed.
→ **FINAL_STATUS = BLOCKED_PLAY_INTEGRITY**. AAB release siap untuk owner muat naik.

---

## PHASE 1 — Audit calon release
| # | Item | Nilai |
|---|---|---|
| 1 | Commit / branch | `06576fe` on `issue-001.2-sport-mood-localization`; **working tree banyak perubahan tak-commit** (aliran owner) → RC dibina dari working tree, BUKAN tag bersih (caveat) |
| 2 | Flutter | 3.44.4 stable (engine a10d8ac38d) |
| 3 | applicationId | com.makanmana.apps ✓ |
| 4 | versionName / versionCode | 0.1.6 / **8** (RC; dinaik dari 7 untuk Play internal) |
| 5 | Release App Check provider | `AndroidPlayIntegrityProvider` (app_check_bootstrap `providerFor` release→playIntegrity; TIDAK PERNAH debug) ✓ |
| 6 | Debug token dalam release | TIADA (debug-only via kDebugMode; `grep APP_CHECK_DEBUG_TOKEN android/` = none) ✓ |
| 7 | Secrets dalam APK/AAB config | TIADA (key.properties = build-time sahaja, tidak masuk APK; google-services.json = config Firebase standard, bukan secret; `.appcheck.env` gitignored) ✓ |
| 8 | Rollout | live 0% / shadow 0% (ALGO2_ROLLOUT_*_PERCENT unset) ✓ |
| 9 | Revisi fungsi | getsuggestions-00031-cip, nextsuggestion-00003-weh — **tidak berubah** ✓ |
| 10 | Rollback | 00003-weh stable; **00002-mih TIDAK BOLEH DIGUNA** (mengandungi defek beta-reject); rollback = deploy semula sumber last-known-good sebagai revisi BAHARU |

Release signer cert: **CN=MakanMana, O=MakanMana, L=Kuala Lumpur, C=MY** (SHA-256 b9647baa…) — kunci
release SEBENAR (bukan cert debug Android). Nota: SHA cert ini / Play App Signing mesti didaftar di
Firebase Console untuk Play Integrity berfungsi (config console — tidak boleh disahkan dari CLI).

## PHASE 2 — QA statik
| Item | Keputusan |
|---|---|
| flutter analyze | Bersih (1 info lint sedia-ada tidak berkaitan: location_consistency_test.dart:135) |
| flutter test (penuh) | **769/769 PASS** (termasuk recommendation/rollout/App Check/auth/location/subscription-gating widget+unit) |
| Functions test (rujukan turn fix) | 784/784 PASS; typecheck+build bersih |
| Release APK | **Built** `app-release.apk` (65.5MB, versionCode 7, release-signed) |
| Release AAB | **Built** `app-release.aab` (65.8MB, versionCode 8, release-signed) — **artifact Play RC** |
| Suppress real errors | Tidak — tiada ralat sebenar disembunyikan |

> Nota: `flutter clean` TIDAK dijalankan (elak rebuild penuh yang sangat lama); binaan guna cache sah
> pada kod yang telah disahkan. Boleh dijalankan jika owner mahu binaan bersih penuh.

## PHASE 3 — QA peranti kritikal
- **Algorithm 2 eligible (beta Pro mYGira, cohort 4e5a9f33bd) — PASS (disahkan sesi ini, turn sebelum, atas nextsuggestion-00003-weh LIVE):**
  Pro, Spin ∞, contextHash SET, algo2_scoring_v1; 2 sesi × 4 kad kanonikal sebenar; **6/6 Reject
  authoritative** (session_alternative, providerQueryCount=0, nearbySearchCalled=false, dummy=false,
  legacyLocal=false); suppression ditulis+dipakai; decrement 5→4→3 & 3→2→1; tiada dup segera; tiada
  kad basi; primary sesi berbeza (variety). Bukti backend + peranti (docs/MAKANMANA_ALGORITHM2_END_TO_END_PRELAUNCH_FIX.md).
- **Auth / Onboarding / Location / Core-actions / Offline / Error-states:** diliputi sesi terdahulu
  pada integrasi SAMA — 2.19 (offline/account-switch/location-deny/recovery/no-dup-mutation),
  2.16B (Fit persist), 2.15B (Calorie flow), 2.11B (Free-scope). **TIDAK dijalankan semula sesi ini
  atas binaan RELEASE** kerana tingkah laku provider release (Play Integrity) hanya boleh disahkan
  melalui pemasangan Play (Phase 5 blocked).
- **Free account:** tidak boleh ditukar tanpa OAuth owner; disahkan kekal legasi melalui ujian
  PUBLIC_LIVE0 + bukti sesi terdahulu (cohort de1806becd → mode=legacy, enabled=False). Diff
  nextSuggestion HANYA menukar laluan pengguna eligible; laluan ineligible (legacy_local) kekal.
- **UI states:** loading/empty/retry/pool-exhausted/location-denied/session-expired/backend-unavailable
  — tiada keadaan memaparkan dummy secara senyap dalam sesi Algorithm 2 (guard klien turn fix +
  keadaan retry jujur; disahkan 0 dummy/legacy_local dalam log authoritative).

## PHASE 4 — Binaan diedar-Play (Internal Testing)
- versionCode dinaik **7 → 8** (selamat untuk muat naik internal pertama); package kekal com.makanmana.apps.
- Release **tiada** APP_CHECK_DEBUG_TOKEN; provider = Play Integrity; AAB release-signed.
- **AAB siap:** `build/app/outputs/bundle/release/app-release.aab`.
- **MUAT NAIK KE PLAY = BLOCKED:** memerlukan akses Google Play Console + persediaan Play App Signing
  + kredensial (service account atau login interaktif). Tiada akses ini pada agen.

### Langkah owner (muat naik internal + pasang)
1. Play Console → aplikasi com.makanmana.apps → **Testing → Internal testing → Create new release**.
2. Muat naik `app-release.aab` (versionCode 8). Gunakan **Play App Signing** (disyorkan).
3. Daftar SHA-256 cert Play App Signing (dan/atau upload key b9647baa…) di **Firebase Console →
   Project settings → Android app** supaya Play Integrity/App Check sah.
4. Tambah tester (emel owner/QA) ke internal track → simpan → roll out ke Internal testing.
5. Pada SM-A055F: buka pautan opt-in tester → pasang **dari Google Play** (bukan sideload).

## PHASE 5 — Pengesahan Play Integrity — **BLOCKED**
Tidak boleh disiapkan tanpa pemasangan Play (Phase 4). Selepas owner pasang dari Play, jalankan:
getSuggestions baru + ≥3 Reject authoritative; periksa log produksi; sahkan "Callable request
verification passed"; sahkan TIADA mesej App Check invalid/rejected; sahkan Play Integrity sah dalam
Firebase App Check metrics; **enforcement kekal OFF**.
```
PLAY_DISTRIBUTED_INSTALL=  (pending owner Play install)
RELEASE_PROVIDER=PlayIntegrity  (code-confirmed; runtime pending Play)
GETSUGGESTIONS_VERIFIED=  (pending)
NEXTSUGGESTION_VERIFIED=  (pending)
INVALID_APP_CHECK_OBSERVED=  (pending)
ENFORCEMENT=false
```

## PHASE 6 — Baseline kesihatan produksi (90 minit lepas)
| Metrik | getSuggestions | nextSuggestion |
|---|---|---|
| log entries | 36 | 61 |
| rollout / request | 8 rollout | 6 request |
| unifiedScoring (algo2_scoring_v1) | 5 | — |
| authoritative | — | 6 |
| legacyExpected | — | 0 |
| suppressionWritten | — | 6 |
| authoritative dummy=true | — | **0** |
| authoritative legacyLocal=true | — | **0** |
| authoritative nearbySearchCalled=true | — | **0** |
| severity ERROR | 0 | 4* |

*4 ERROR = probe CORS/GET "Request has invalid method. GET" (bukan invokasi callable pengguna; 6
invokasi sebenar semua berjaya). Bukan ralat logik. Latency: dalam norma (tiada lonjakan). 0 crash
diperhatikan. Thresholds pemantauan TIDAK diubah.

## PHASE 7 — Keputusan kesediaan rollout awam
**BLOCKED_PLAY_INTEGRITY.** Semua kriteria lain dipenuhi (ujian lulus, algo2 eligible pass, Free
legasi, 0 dummy, 0 legacy_local dalam algo2, suppression berfungsi, revisi stabil, rollout 0/0,
enforcement OFF) — TETAPI syarat mandatori "release dipasang dari Google Play" + "Play Integrity
verified" TIDAK dapat disiapkan tanpa akses Play Console owner. Rollout awam TIDAK diubah.

---

## Laporan akhir (nilai)
```
VERSION_NAME=0.1.6
VERSION_CODE=8 (AAB RC; release APK artifact=7)
COMMIT=06576fe (branch issue-001.2-sport-mood-localization; large uncommitted working tree)
FLUTTER_ANALYZE=clean (1 pre-existing unrelated info lint)
FLUTTER_TESTS=769/769 PASS
RELEASE_APK=built app-release.apk 65.5MB (release-signed, versionCode 7)
RELEASE_AAB=built app-release.aab 65.8MB (release-signed, versionCode 8)
DEBUG_TOKEN_IN_RELEASE=false
PLAY_INTERNAL_UPLOAD=false (BLOCKED — no Play Console access; AAB ready for owner)
PLAY_DISTRIBUTED_INSTALL=false (BLOCKED — depends on upload)
RELEASE_PROVIDER=PlayIntegrity (code-confirmed; runtime pending Play install)
GETSUGGESTIONS_VERIFIED=pending (Play Integrity blocked)
NEXTSUGGESTION_VERIFIED=pending (Play Integrity blocked)
INVALID_APP_CHECK_OBSERVED=n/a (pending Play install)
AUTH_QA=prior-session PASS (2.19); not re-run on release build this session
ONBOARDING_QA=prior-session PASS (2.16B); not re-run this session
LOCATION_QA=PASS (device_gps unified Home/Spin/Explore; 2.19 + this session)
ALGO2_ELIGIBLE_QA=PASS (2 sessions, 6/6 authoritative, this session on 00003-weh)
FREE_ACCOUNT_QA=legacy CONFIRMED via PUBLIC_LIVE0 test + prior de1806becd evidence (no account switch)
ACCEPT_QA=prior-session PASS (2.15B/2.6C)
REJECT_QA=PASS authoritative (this session)
SAVE_QA=prior-session PASS (2.15A saveScanMeal / meal logging)
HISTORY_QA=prior-session PASS (2.16/2.17)
OFFLINE_QA=prior-session PASS (2.19 offline+recovery, labelled sample)
ERROR_STATE_QA=PASS (algo2 no-dummy guard + honest retry; 0 dummy/legacy in logs)
DUMMY_OBSERVED=false
LEGACY_LOCAL_IN_ALGO2=false
IMMEDIATE_DUPLICATE=false
SUPPRESSION_WORKING=true
GETSUGGESTIONS_REVISION=getsuggestions-00031-cip
NEXTSUGGESTION_REVISION=nextsuggestion-00003-weh
PUBLIC_LIVE_PERCENT=0
PUBLIC_SHADOW_PERCENT=0
APP_CHECK_ENFORCEMENT=OFF
PLAY_INTEGRITY_VERIFIED=false (BLOCKED — needs Play-distributed install)
ROLLBACK_DOCUMENTED=true (00003-weh stable; 00002-mih unusable; redeploy last-known-good as new revision)
LAUNCH_RECOMMENDATION=BLOCKED_PLAY_INTEGRITY (all else ready; owner must upload AAB to Play Internal + verify Play Integrity)
FINAL_STATUS=BLOCKED_PLAY_INTEGRITY
```
