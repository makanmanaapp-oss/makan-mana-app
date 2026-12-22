# MAKANMANA — URGENT Pre-Launch Suggestion-Repeat Device Regression

**Tarikh:** 2026-08-06 (MYT ~14:16–14:21) · **Peranti:** SM-A055F (R93W904ASMH), Android 14
**Pakej:** com.makanmana.apps · **Build:** debug 0.1.6+7 · **Projek:** makanmana-c59f3 · **Region:** asia-southeast1
**App Check:** enforcement OFF (tidak disentuh) · **Rollout awam:** 0% (tidak disentuh)

> Bukti peranti sebenar, read-only diikuti pengesahan kod. Tiada fix spekulatif di-deploy.
> Tiada perubahan scoring/rollout/entitlement/App Check/AI Brain/Fit/localization.

---

## Ringkasan eksekutif (punca terbukti)

Gejala yang dilaporkan (kad kelihatan legasi, tempat berulang, Reject tak terasa Algorithm 2)
adalah **tingkah laku BETUL & DIJANGKA** untuk akaun yang sedang log masuk pada peranti:
akaun itu ialah **FREE (bukan owner, bukan beta_allowlist)**. Di bawah konfig terkunci
(rollout awam **0%**), resolver server-authoritative memulangkan **mode=legacy / enabled=False**
untuk akaun sebegini — jadi klien terima respons **legasi** (tiada `contextHash`, kolam kecil 5,
tiada `algo2_scoring_v1`), dan Reject jatuh ke laluan alternatif tempatan.

**Ini BUKAN kecacatan kod.** Sejak Phase 2.20C, peranti telah **ditukar daripada akaun
mYGira (Pro/beta, "Spin ∞", Algorithm 2 aktif)** kepada **akaun Free ini ("Spin 2/3")**.
Untuk melihat Algorithm 2, log masuk semula dengan akaun owner/beta (mYGira).

---

## PHASE A — Diagnosis peranti (read-only)

### A1 — Identiti akaun (privasi-selamat)

| Medan | Nilai | Sumber bukti |
|---|---|---|
| Identiti (anon) | cohortId **`de1806becd`** (UID tidak didedah) | log rollout server |
| Plan tier | **free** | skrin paywall on-device: "Free RM0 … **Current plan**" |
| Owner/internal/beta | **TIDAK** (bukan mana-mana) | resolver: mode=legacy, enabled=False |
| algorithm2LiveEligible | **false** | `getSuggestions.rollout enabled=False` |
| Resolved rollout mode | **legacy** | `getSuggestions.rollout mode=legacy` |
| emergencyLegacy | false | log (bukan override; genuinely ineligible) |

> Bandingan: akaun beta mYGira = cohortId `4e5a9f33bd` (2.20C, "Spin ∞", enabled=True).
> Akaun semasa `de1806becd` berbeza sama sekali.

### A2 — Bukti spin Home/Spin (bertopeng)

Log klien (debug build, tag `MM-*`) untuk spin sebenar pertama:
```
MM-LOC spin: lat=3.22…, 101.47…  radiusM=3000  cell=3.220,101.465  src=device_gps
MM-A2 spin.remote: contextHash=NULL  candidates=4  source=google_places
```
| Medan | Nilai | Makna |
|---|---|---|
| Lokasi | src=**device_gps** (3.22/101.47, Puncak Alam) | unified real-location OK (locked #1 PASS) |
| contextHash | **NULL** | server TIDAK pulangkan canonicalDiagnostics → **tidak eligible** |
| candidate count | **4** (primary + 4 = 5) | storeCount **legasi 5** (bukan algo2 8) |
| source | google_places | tempat sebenar (bukan dummy) |
| algorithmVersion | **places_v1** (legasi) | bukan laluan algo2 |
| scoringVersion | **legacy_scoreAndRank_v1** | `algo2_scoring_v1` **TIADA** (dijangka) |
| source of candidates | fresh search (spin pertama sesi) | — |

### A3 — Urutan Reject fizikal (Sesi 1)

| Aksi | Kad | placeId (bertopeng) | Dup? | Laluan reject |
|---|---|---|---|---|
| Spin | Card 1 | Saddam Nasi Kandar `ChIJv5F6…EbU` | — | — |
| Reject too_far | Card 2 | Meokja Cafe `ChIJn3Rp…HeM` | tidak | FALLBACK TEMPATAN |
| Reject too_expensive | Card 3 | Andra by Gula Cakery `ChIJLw1w…bVU` | tidak | FALLBACK TEMPATAN |
| Reject not_mood | Card 4 | Sambal Bakar Malaya (Puncak Alam) | tidak | FALLBACK TEMPATAN |

Log reject (setiap satu):
```
MM-A2 reject: isSpin=true contextHash=NULL reason=… place=…
MM-A2 reject: FALLBACK TEMPATAN (spinController.reject) — contextHash null atau server gagal
```
- **SESSION_1_UNIQUE_CARDS = 4** (semua berlainan; tiada ulang serta-merta — locked #7 PASS).
- Reject guna **calon tempatan tersimpan klien** (`_remoteCandidates`, 4 dari spin) — **TIADA
  panggilan getSuggestions baru** semasa reject (locked #5 PASS; disahkan log server: hanya 3
  invokasi spin, tiada carian nearby tambahan).
- Laluan **authoritative server** (`nextSuggestion`, session-alternatives + suppression) **TIDAK
  diambil** kerana contextHash NULL — betul untuk akaun tidak eligible.

**Sesi 2:** close+reopen → spin ke-4 → **PAYWALL** (Free had 3 spin/hari; 2/3 pada mula + 1 sesi 1 = 3/3).
Skrin "Upgrade MakanMana / Free = Current plan" dipaparkan. **SESSION_2 tidak dapat disiapkan**
(kuota Free habis; **kuota TIDAK di-reset** — mematuhi kunci). Ini sendiri mengesahkan plan = Free.

### A4 — Keadaan klien (kod)

- **Storan alternatif:** legasi = `_remoteCandidates` (klien) untuk reject-chain; eligible =
  session-alternatives server (tidak digunakan — tidak eligible).
- **contextHash:** NULL → memandu `rejectWithReason` ke fallback tempatan (by design).
- **Riverpod/UI:** `currentSuggestionProvider` + `suggestionActionControllerProvider` dikemas kini
  setiap reject; skrin rebuild dengan tempat baharu. **Tiada kad basi diperhatikan** (locked #9 OK).
- **place IDs:** Google canonical (`ChIJ…`), stabil.
- **Model UI:** `PlaceSummary` semasa (bukan model legasi berasingan). Kad "AI pick for you"
  memaparkan respons semasa.
- **Home vs Spin:** Home "AI pick" = `beginFromPreview` (origin=preview → alternatif tempatan);
  butang Spin tengah = `beginFromSpin(contextHash:…)` (laluan authoritative bila eligible).

### A5 — Log backend (masa tepat)

`gcloud logging read … service_name="getsuggestions" --freshness=15m`:
```
06:16:47Z  getSuggestions.rollout  mode=legacy  enabled=False  emergencyLegacy=False  cohortId=de1806becd   (Home preview)
06:18:16Z  getSuggestions.rollout  mode=legacy  enabled=False  emergencyLegacy=False  cohortId=de1806becd   (Sesi 1 spin)
06:21:22Z  (spin ke-4 → paywall sebelum resolusi rollout; Free quota habis)
```
- **TIADA** log `getSuggestions.unifiedScoring` (hanya emit bila `eligible && useUnified`) → sahkan
  Algorithm 2 scoring **tidak pernah jalan** untuk akaun ini.
- Kolam diperluas / suppression / session-alternatives: **tidak digunakan** (laluan legasi).
- noClientCoords: TIDAK (device_gps dihantar; server guna lokasi sebenar).
- Cache hit/miss & legacy fallback: laluan legasi `scoreAndRank`, source=google_places (bukan dummy).

---

## PHASE B — Klasifikasi punca (terbukti)

- **ACCOUNT_NOT_ALGO2_ELIGIBLE** — akaun log-masuk = Free; resolver enabled=False, mode=legacy.
- **PUBLIC_LEGACY_EXPECTED** — rollout awam 0% (ALGO2_ROLLOUT_LIVE_PERCENT/SHADOW unset→0);
  akaun bukan owner/beta memang terima legasi. Regresi = jangkaan, bukan pepijat.

Klasifikasi lain **DITOLAK** (bukan punca): ROLLOUT_RESOLVER_MISMATCH (resolver betul: P3/P6 lulus),
CLIENT_USING_LEGACY_ENDPOINT (endpoint sama getSuggestions), CLIENT_MAPPING_TO_LEGACY_CARD (mapping
betul), STALE_UI_PROVIDER_STATE (tiada kad basi), SESSION_ALTERNATIVES_NOT_PERSISTED /
REJECT_TRIGGERS_NEW_NEARBY_SEARCH / SUPPRESSION_NOT_* (tidak berkenaan — laluan authoritative tidak
dijangka aktif untuk akaun tak eligible), CANONICAL_ID_MISMATCH (ID canonical stabil),
CACHE_REPEATING_RESULTS / FALLBACK_TO_DUMMY (source=google_places, bukan dummy),
VARIETY_SCORING_INEFFECTIVE (variety Algorithm 2 hanya untuk eligible).

---

## PHASE C — Fix minimal

**TIADA perubahan kod.** Punca ialah kelayakan akaun + konfig rollout terkunci, **bukan** kecacatan
kod. Memaksa Algorithm 2 untuk akaun Free memerlukan mengubah entitlement / menghidupkan rollout
awam — **dilarang secara eksplisit**. Laluan Algorithm 2 (kohort eligible) telah terbukti berfungsi
pada 2.20C (mYGira: contextHash SET, unifiedScoring, Spin ∞, kolam diperluas).

**Cadangan (keputusan owner):** untuk mengesahkan pengalaman pra-launch Algorithm 2, log masuk
dengan akaun **owner/beta (mYGira)**; ATAU rancang rollout terkawal (bukan tindakan saya).

---

## PHASE D — Pengesahan

| Semakan | Keputusan |
|---|---|
| `flutter analyze` | Bersih (1 info lint tidak berkaitan dalam test lama) |
| Regresi Algorithm 2 + rollout (`node --test` algorithm2 + rollout) | **154/154 PASS** |
| — P3 normal user → legacy (not enabled) | PASS (padan tingkah laku peranti) |
| — P6 live 0 → no public gets live | PASS |
| — P2 beta_allowlist → enabled / P1 owner → enabled | PASS (eligible dapat algo2) |
| — P10 client cannot override / cohortId anon | PASS |
| Device QA (Free) | Legasi betul; 4 kad unik/sesi; tiada ulang serta-merta; tiada carian baru semasa reject |
| Device QA (Algorithm 2) | Tidak boleh dicerap pada akaun Free (eligible terbukti 2.20C) |
| Public live% / shadow% | **0 / 0** (getsuggestions-00031-cip; ALGO2_ROLLOUT_*_PERCENT unset) |

---

## Laporan akhir

```
ACCOUNT_UID_MASKED=cohort:de1806becd (anon; UID not exposed)
PLAN_TIER=free
ALGORITHM2_LIVE_ELIGIBLE=false
RESOLVED_ROLLOUT_MODE=legacy
ALGORITHM_VERSION_OBSERVED=places_v1 (legacy)
SCORING_VERSION_OBSERVED=legacy_scoreAndRank_v1 (algo2_scoring_v1 NOT present — expected)
SESSION_1_UNIQUE_CARDS=4
SESSION_2_UNIQUE_CARDS=BLOCKED_FREE_SPIN_QUOTA (quota not reset per lock)
REJECT_USED_STORED_ALTERNATIVES=local_client_candidates (authoritative server session-alternatives=N/A, contextHash NULL)
NEARBY_SEARCH_DURING_UNUSED_ALTERNATIVES=false
SUPPRESSION_SENT=false (legacy path; N/A)
SUPPRESSION_APPLIED=false (legacy path; N/A)
ROOT_CAUSE=ACCOUNT_NOT_ALGO2_ELIGIBLE + PUBLIC_LEGACY_EXPECTED
FIX_IMPLEMENTED=none (no code defect; behavior correct under locked 0% rollout)
DEVICE_QA=legacy verified on SM-A055F Free account; algo2 not observable on this account (eligible proven 2.20C)
PUBLIC_LIVE_PERCENT=0
PUBLIC_SHADOW_PERCENT=0
FINAL_STATUS=BLOCKED_ACCOUNT_NOT_ELIGIBLE
```

## Arahan tepat yang digunakan (rujukan)
```
adb -s R93W904ASMH devices -l
adb -s R93W904ASMH logcat -c
adb -s R93W904ASMH logcat -v time flutter:V *:S > mm_diag.txt   (capture MM-LOC / MM-A2)
adb -s R93W904ASMH shell am force-stop com.makanmana.apps
adb -s R93W904ASMH shell monkey -p com.makanmana.apps -c android.intent.category.LAUNCHER 1
adb -s R93W904ASMH shell input tap …   (Spin, Reject sheet, reason chips)
gcloud logging read 'resource.type="cloud_run_revision" resource.labels.service_name="getsuggestions"' --freshness=15m
gcloud run services describe getsuggestions --region asia-southeast1   (ALGO2_ROLLOUT_*_PERCENT unset → 0)
cd functions && npm run test:build && node --test lib-test/domain/algorithm2/__tests__/*.test.js lib-test/domain/rollout/__tests__/*.test.js   (154 PASS)
flutter analyze
```
