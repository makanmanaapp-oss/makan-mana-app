# MAKANMANA — Algorithm 2 End-to-End Pre-Launch Fix

**Tarikh:** 2026-08-06 (MYT) · **Projek:** makanmana-c59f3 · **Region:** asia-southeast1
**Peranti QA:** SM-A055F (R93W904ASMH), Android 14 · **Pakej:** com.makanmana.apps · **Build:** debug 0.1.6+7

## 1. Ringkasan eksekutif
Akaun **beta Pro** (mYGira, cohortId 4e5a9f33bd) menerima Algorithm 2 daripada `getSuggestions`
(contextHash, algo2_scoring_v1) tetapi **Reject/Next gagal** — `nextSuggestion` memulangkan
`legacy_local`, klien jatuh ke fallback tempatan, dan kerana kolam reuse kosong (candidates=0)
satu **tempat DUMMY** muncul selepas primary sebenar. Punca: `nextSuggestion` menapis kelayakan
melalui pagar **owner-sahaja** (`canonicalCohortEligible`/`isTrustedOwner`), berbeza daripada
kontrak rollout `getSuggestions`. **Fix:** satukan kelayakan Algorithm 2 melalui kontrak BERSATU
(`resolveAlgorithm2Eligibility` → `algorithm2LiveEligible`); beta + owner + percentage_live kini
mendapat Reject authoritative. Klien dikeraskan supaya sesi Algorithm 2 **tidak pernah** jatuh ke
dummy (keadaan "cuba lagi" jujur). Di-deploy **nextSuggestion sahaja**; disahkan atas telefon
sebenar (6/6 Reject authoritative, 0 dummy/legacy).

## 2. Gejala asal
- Reject terasa legasi; tempat berulang; tempat dummy muncul selepas primary sebenar (beta).

## 3. Punca terbukti
`nextSuggestion.ts` (lama, baris 47): `algorithm2FlagActive("alternativeReuse", cohort.canonicalCohortEligible)`
di mana `canonicalCohortEligible = isTrustedOwner(...)` (owner claim / ADMIN_UIDS **sahaja**).
`getSuggestions` guna `algorithm2LiveEligible(resolveRolloutForRequest(...))` (owner + **beta** +
percentage_live). → beta LULUS di getSuggestions, GAGAL di nextSuggestion → `legacy_local`.

## 4. Audit aliran lengkap (COMPONENT / CURRENT_GATE / EXPECTED_GATE / RISK / FIX)
| Komponen | Gate lama | Gate dijangka | Risiko | Fix |
|---|---|---|---|---|
| getSuggestions rollout | `algorithm2LiveEligible` (rollout) | sama | — | tiada (betul) |
| getSuggestions early-reuse | `algorithm2FlagActive(alternativeReuse, liveEligible)` | sama | — | tiada (betul) |
| **nextSuggestion eligibility** | **`canonicalCohortEligible` (owner-only)** | `algorithm2LiveEligible` (rollout) | **beta reject legasi** | **FIXED** |
| nextSuggestion rejectMemory/rotation flags | owner-only | rollout eligible | beta suppress off | FIXED |
| session store (rankWithAlgorithm2) | uid+contextHash (no owner gate) | sama | — | tiada |
| consumeStoredAlternative | uid+contextHash transaction | sama | — | tiada |
| writeRejectMemory | uid-scoped | sama | — | tiada (kini dipanggil utk beta) |
| **client reject fallback** | algo2 gagal → spinController → **dummy** | algo2 → retry jujur, tiada dummy | **dummy dalam sesi algo2** | **FIXED** |
| canonical overlay (admin/trusted write) | `isTrustedOwner` | kekal owner-only | — | tiada (SEMPADAN dikekalkan) |

## 5. Defek bersebelahan (kelas sama) disemak
- session read/write owner-only? **TIDAK** (uid+contextHash). ✔
- rejectMemory/suppression owner-only? **YA melalui nextSuggestion gate** → FIXED. ✔
- emergencyLegacy checked differently? Kedua-dua guna `algorithm2LiveEligible` (kecuali emergency). ✔
- cohortId/percentage inconsistent? Kedua-dua guna `resolveRolloutForRequest`. ✔
- client dummy reachable in algo2? **YA** → FIXED (guard). ✔
- suppression written BEFORE next selection? **YA** (nextSuggestion tulis reject SEBELUM consume). ✔
- reuse path returns contextHash tanpa stored alternatives? Bila habis → `poolExhausted` jujur (bukan dummy). ✔ (limitasi diketahui: reuse tidak replenish; spin baharu jana semula 8.)

## 6. Seni bina sebelum/selepas
- **Sebelum:** getSuggestions=rollout eligibility; nextSuggestion=owner-only → tidak konsisten.
- **Selepas:** SATU formula kelayakan `algorithm2LiveEligible` melalui `resolveAlgorithm2Eligibility`
  (tulen) + `resolveAlgorithm2EligibilityForRequest` (I/O). nextSuggestion guna kontrak ini;
  getSuggestions terus guna formula `algorithm2LiveEligible` yang SAMA (tiada duplikasi formula).

## 7. Matriks kelayakan (diuji)
| Identiti | mode | eligible | nextSuggestion authoritative |
|---|---|---|---|
| owner_internal | owner_internal | true | YA |
| beta_allowlist | beta_allowlist | true | **YA (fix)** |
| beta expired | legacy | false | tidak (legacy_local) |
| public (live0) | legacy | false | tidak (legacy_local) |
| percentage_live (bucket<live) | percentage_live | true | YA |
| percentage_shadow | percentage_shadow | false | tidak |
| emergencyLegacy | emergency_legacy | false | tidak (owner+beta+pct semua legasi) |
| Pro tanpa rollout | legacy | false | tidak (tier sahaja ≠ algo2) |

## 8. Matriks fallback (dikuatkuasa)
Sesi Algorithm 2 sah: alternatif ada → calon authoritative seterusnya; habis → `alternatives_exhausted`
(poolExhausted, keadaan "tiada lagi" jujur); tidak eligible/emergency → `legacy_local` (laluan legasi);
pelayan gagal sementara → klien papar "cuba lagi" JUJUR (kad dikekalkan). **TIDAK PERNAH** dummy/
legacy_local/stale/senarai tempatan tak berkaitan dalam sesi Algorithm 2 sah. Sesi legasi tulen:
kekal tingkah laku legasi; awam live%=0 terpencil.

## 9. Fail berubah
Backend (deploy):
- `functions/src/domain/rollout/algorithm2Eligibility.ts` (BAHARU — kontrak tulen bersatu)
- `functions/src/services/algorithm2EligibilityService.ts` (BAHARU — pembungkus I/O)
- `functions/src/callable/nextSuggestion.ts` (FIX kelayakan + observability + reasonCode)
- `functions/src/domain/rollout/__tests__/algorithm2Eligibility.test.ts` (BAHARU — 13 ujian)

Client (debug APK, tiada deploy pelayan):
- `lib/features/suggestions/suggestion_action_controller.dart` (guard algo2 no-dummy + rejectError)
- `lib/features/suggestions/suggestion_screen.dart` (papar keadaan retry jujur; guna semula kunci `retry`)

getSuggestions: **TIDAK diubah** (sudah guna formula betul) → **tidak di-deploy**.

## 10-11. Ujian & keputusan
- Functions: typecheck bersih; **npm test 784/784 PASS** (rollout 36 termasuk 13 baharu; algorithm2 130); build bersih.
- Flutter: analyze bersih; **769/769 PASS**; `flutter build apk --debug` OK.
- Ujian kunci: OWNER/BETA authoritative ON; EXPIRED/PUBLIC/EMERGENCY/PERCENTAGE_SHADOW OFF; CONSISTENCY getSuggestions==nextSuggestion; COHORT determinism; PLAN_TIER_ONLY legacy.

## 12-13. Skop deploy & revisi
- Deploy: **functions:nextSuggestion sahaja**. Revisi baharu **nextsuggestion-00003-weh**.
- getSuggestions kekal **getsuggestions-00031-cip** (tidak disentuh).
- Rollout live/shadow: **0 / 0** (ALGO2_ROLLOUT_*_PERCENT unset) — tidak berubah. App Check: OFF (tidak disentuh).

## 14. Pelan rollback
- `gcloud run services update-traffic nextsuggestion --region asia-southeast1 --to-revisions nextsuggestion-00002-mih=100`
  (atau `firebase functions` redeploy revisi lama). Hanya nextSuggestion. Selepas rollback: sahkan
  live/shadow 0/0, App Check OFF. getSuggestions tidak terlibat.

## 15. Bukti QA peranti (beta Pro mYGira, cohort 4e5a9f33bd)
Kelayakan: Pro, Spin ∞, algorithm2LiveEligible=true, mode=beta_allowlist, contextHash SET(24),
algo2_scoring_v1 (getSuggestions.unifiedScoring). Backend nextSuggestion: 6× eligibility
(eligible=true, mode=beta_allowlist, reasonCode=allowlist_live), 6× suppressionWritten,
6× authoritative (responseSource=session_alternative, providerQueryCount=0, nearbySearchCalled=false,
dummy=false, legacyLocal=false).

| Sesi | Kad (masked placeId) | responseSource | providerQ | altRemain | dup |
|---|---|---|---|---|---|
| S1 C1→ | Saddam `ChIJv5F6…EbU` (reject too_far) | — | — | — | — |
| S1 C2 | Safa Food Hub `ChIJux26…KGU` | session_alternative | 0 | 5 | no |
| S1 C3 | Dulang Tokwan `ChIJyw8v…QhU` | session_alternative | 0 | 4 | no |
| S1 C4 | McDonald's `ChIJBSCd…ZfE` | session_alternative | 0 | 3 | no |
| S2 C1→ | `ChIJkzfU…gTY` (primary BERBEZA drpd S1 → variety) | — | — | — | — |
| S2 C2 | `ChIJBSCd…ZfE` | session_alternative | 0 | 3 | no |
| S2 C3 | `ChIJl5LM…lgs` | session_alternative | 0 | 2 | no |
| S2 C4 | `ChIJ-ZWQ…B-3w` | session_alternative | 0 | 1 | no |

**6/6 Reject authoritative; 0 dummy; 0 legacy_local; 0 FALLBACK TEMPATAN; providerQueryCount=0
seluruhnya; decrement deterministik 5→4→3 dan 3→2→1; primary sesi berbeza (variety).**

## 16. Negative QA (Free ineligible)
Tidak menukar akaun sesi ini (perlu OAuth owner; elak ganggu sesi beta). Disahkan melalui:
(a) ujian regresi **PUBLIC_LIVE0** → eligible=false → alternativeReuse OFF → `legacy_local`;
(b) bukti sesi terdahulu hari sama: akaun Free cohort de1806becd → mode=legacy, enabled=False.
Diff nextSuggestion HANYA menukar laluan pengguna **eligible**; laluan tidak-eligible (`legacy_local`)
kekal SAMA. → Free kekal legasi; awam live%=0 terpencil.

## 17. Limitasi diketahui
- Laluan reuse-awal tidak menambah semula alternatif; bila habis → `poolExhausted` jujur (spin baharu jana semula 8). Tiada dummy.
- Kod ralat sesi (invalid_context vs session_expired) dipetakan kepada `alternatives_exhausted`/`legacy_local`
  jujur; tidak dibezakan halus (elak baca tambahan). Boleh diperincikan kemudian.
- getSuggestions belum dirutekan melalui pembungkus bernama (guna formula sama); pembersihan tidak-mendesak masa depan.

## 18. Cadangan pelancaran
**LULUS untuk konfigurasi semasa** (beta terkawal, awam 0/0). Reject authoritative Algorithm 2 kini
konsisten untuk kohort eligible; tiada dummy/legasi dalam sesi Algorithm 2; awam kekal legasi;
enforcement OFF; rollback disedia. Pengaktifan rollout awam adalah keputusan berasingan (tidak dalam skop).
