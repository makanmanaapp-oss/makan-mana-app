# MakanMana Part 1 — Deduplication & Safe Merge Engine (Phase 1.4)

> **Fasa:** 1.4 — Place Identity, Deduplication & Safe Merge Engine.
> **Sifat:** ADDITIVE backend + emulator. **Tiada rekod canonical produksi
> digabung atau dipadam.** Tiada tulisan `place_registry`, tiada publication,
> tiada perubahan laluan baca mobile, tiada migrasi, tiada deploy.
> **Kod:** `functions/src/domain/places/dedup/` (+ ujian di `__tests__/`).
> **Rujukan:** Audit 1.1, Schema 1.2, Staging 1.3, Rules 1.3A, PDF Bahagian 1.

---

## 1. Identity Normalization

`identityNormalizer.ts` — tulen, deterministik. `buildIdentity(input)` →
`NormalizedIdentity` {displayName, normalizedName, nameTokens, branchName?,
phoneDigits[], websiteDomain?, addressTokens[], postalCode?, lat/lng,
providerPlaceId?, merchantRegistrationId?}.

- `normalizeName`: huruf kecil + tanda baca→ruang + mampat ruang + suffix
  guaman kecil (`sdn bhd`, `berhad`). **Kekalkan** teks cawangan + nombor
  bermakna. Contoh kekal berbeza: *Restoran Ali Shah Alam / Bangi / Cawangan 2 /
  Express / Ali Cafe / Ali Restaurant* (diuji).
- `normalizePhone`: digit kebangsaan (buang +60/60/0 di hadapan).
- `extractDomain`: hostname tanpa `www.`.
- `normalizeAddressTokens`: token tanpa stopword (jalan/jln/no/lot/lorong).
- **Tidak** menterjemah / mereka / meruntuh perniagaan berbeza / membuang
  nombor bermakna.

## 2. Duplicate Signals

`duplicateSignals.ts` — `computeSignals(a,b,config)` → `DuplicateSignalSet` (14
isyarat, setiap satu {value, confidence, evidence, source, explanationCode}):
exactProviderIdMatch, exactMerchantRegistrationIdMatch, verifiedPhoneMatch,
websiteDomainMatch, normalizedNameSimilarity, addressSimilarity, postalCodeMatch,
geoProximity, sameBranchIndicator, differentBranchIndicator, sourceAgreement,
coordinateConflict, phoneConflict, addressConflict. **Alamat kosong pada
mana-mana pihak = 0** (bukan "sama-sama kosong = padan").

**Geo** (`geo.ts`): Haversine (meter) + `geoProximity` → {distanceMeters,
geoSimilarity, valid}. Ambang (config): ≤15m=1.0, ≤50m=0.85, ≤150m=0.5,
>150m=0.15, tidak sah=0. **Nama** (`nameSimilarity.ts`): pekali Dice bigram
aksara (deterministik, tiada AI) + `tokenSetSimilarity` untuk alamat.

## 3. Scoring Formula

`duplicateScoring.ts` (rujuk PDF §8.2):
```
baseScore = 0.40*providerIdMatch + 0.20*verifiedPhoneMatch + 0.15*geoProximity
          + 0.10*nameSimilarity + 0.10*addressSimilarity + 0.05*websiteMatch
```
Semua pemberat bernama dalam `config.ts` (tiada nombor ajaib).

## 4. Penalties

```
adjustedScore = clamp01( baseScore
  - branchConflict(0.5) - coordinateConflict(0.25)
  - phoneConflict(0.4)  - addressConflict(0.15) )
```
Dikepit **0..1** (diuji). Penalti dipakai bila isyarat konflik berkenaan benar.

## 5. Decision Bands

`duplicateDecision.ts` — `scoreBand(score)`: ≥0.95 exact · ≥0.80 review ·
≥0.55 possible · <0.55 separate. `evaluateDuplicateDecision(signals)` →
{decision, score, reasons[], warnings[], matchedBy[]} dengan **precedence
safety-first**:

1. **Identiti tepat** (provider/merchant) + tiada konflik telefon →
   `auto_link_source` (auto-link HANYA di sini).
2. Identiti tepat + **konflik telefon** → `review_required` (telefon menyekat).
3. **Bukti cawangan berbeza** → `likely_separate_branch` (blok auto-merge).
4. **Telefon sepadan + lokasi sama** (walau nama berbeza) → `review_required`
   (+amaran `possible_rename_or_moved`); atau telefon+nama jenama sama → review.
5. **Nama sahaja** → `possible_duplicate` maksimum (tidak pernah auto-merge).
6. Band skor (dengan penurunan konflik koordinat).

**Peraturan khas dipatuhi:** provider/merchant id tepat boleh auto-link; cawangan
berbeza menghalang auto-merge; telefon berkonflik menghalang auto-merge;
koordinat jauh menghalang kecuali identiti provider tepat; **nama sahaja tidak
pernah melebihi possible-duplicate**.

## 6. Branch Detection

`branchDetection.ts` — `assessBranch(a,b)` → {isLikelySeparateBranch, confidence,
reasons[]}. Isyarat: branch name / postal / koordinat terpisah (>150m) / telefon
berbeza / provider id berbeza / alamat berbeza / token nama unik. **Jenama sama +
bukti cawangan → tempat canonical berasingan** (jangan gabung rangkaian ikut
jenama). **Telefon sepadan menindih** "cawangan berbeza" (venue berpindah/
dinamakan semula kekalkan telefon → halakan ke review, bukan pisah automatik).

## 7. Merge-Plan Design

`mergePlan.ts` — `PlaceMergePlan` (status: draft → review_required → approved →
executed_in_emulator → {cancelled|rolled_back}). `buildMergePlan(input)`:
- **Kekalkan setiap sourcePlaceId** sebagai alias `merged_from` → target (tiada
  rujukan pengguna pecah) + alias sedia ada.
- **Kekalkan semua `preservedSourceRefs`** + `reversibleMetadata`
  (originalSourceIds/Aliases/SourceRefs + snapshotHash) → **boleh balik**.
- Tiada pelaksanaan terhadap produksi.

## 8. Field-Resolution Rules

`fieldResolution.ts` — `resolveFieldEvidence(candidates)` memilih ikut **BUKTI**:
pangkat evidence (verified>reported>inferred>unknown) → confidence → kelulusan
admin → kesegaran (tiebreak halus). **BUKAN last-write-wins** (diuji: nilai
bukti lebih kuat menang walaupun bukan entri terakhir/terbaru). Pulang
{selectedValue, selectedEvidence, rejected[], conflictState, reason}.

## 9. Alias Preservation

`aliasResolver.ts` — `resolveCanonicalPlaceId(aliasId, aliasMap, maxHops=16)` →
{status: resolved|not_found|circular, canonicalPlaceId?, hops}. Melindungi
favorites/meals/suggestions/deep-link: `placeId` Google lama menjadi alias ke
canonical. Sokong: satu-hop, berbilang-hop (terbatas), bulat (gagal selamat),
tidak diketahui (`not_found`), canonical-diri, `merged_from` legasi (diuji).

## 10. Idempotency

`dedupIds.ts` — `duplicateCandidateId(idA, idB, algo, config)` guna
`pairKey` **tak-berarah** (diisih) + hash kanonikal. Susunan rekod **terbalik →
ID sama**; versi config berbeza → ID berbeza; kemas kini metadata sumber
**tidak** mengubah ID. Repository `createDuplicateCandidate` **idempoten**
(pulang entri sedia ada; tiada gandaan baris gilir) — diuji dalam-ingatan +
emulator.

## 11. Audit Trail

`dedupAudit.ts` — `PlaceMergeAuditEntry` **append-only** (tindakan:
duplicate_detected, auto_linked, review_requested, confirmed_*, merge_plan_*,
alias_created, rollback_recorded). Pelaku (`actorUid/actorRole`) **dibekalkan
pelayan** — identiti klien TIDAK dipercayai (diuji: `resolvedBy`/`approvedBy` =
actor pelayan).

## 12. Security Boundaries

`firestore.rules` menambah **deny eksplisit** untuk `place_merge_queue`,
`place_aliases`, `place_merge_plans` (+`audit`) — pengguna biasa **tidak** boleh
baca/tulis/query. **Setara** catch-all deny (tiada pelonggaran). Semua akses =
Admin SDK sahaja. Disahkan **rules-as-user sebenar** (@firebase/rules-unit-testing)
+ integriti repository terhadap emulator.

## 13. Golden Scenarios (diuji)

| # | Senario | Keputusan |
|---|---|---|
| A | Google place sama, dua carian | `auto_link_source` |
| B | Owner upload padan Google (telefon+lokasi) | `review_required` |
| C | Jenama sama, cawangan mall berbeza | `likely_separate_branch` |
| D | Nama sama, negeri berbeza | tidak digabung (branch/separate) |
| E | Dinamakan semula, lokasi+telefon sama | `review_required` (+possible_rename) |
| F | Restoran berpindah (nama+telefon sama, koordinat jauh) | `review_required` |
| G | Baris duplikat dalam upload sama | idempoten (satu entri baris gilir) |
| H | Ejaan serupa + telefon sah sama | `review_required` |

## 14. Current Emulator-Only Status

Repository Firestore (`firestoreDedupRepository.ts`) diuji terhadap **emulator
sahaja** (`npm run test:emulator`); tidak diimport oleh `functions/src/index.ts`
(tiada fungsi produksi). Ujian: 43 deterministik dedup (jumlah 111 domain),
5 emulator repository dedup, 7 rules dedup.

## 15. Future Phase 1.8 — Admin Review Dependency

Baris gilir semakan duplikat + kelulusan merge + pelaksanaan = Phase 1.8 (skrin
Duplicate Merge Center + callable server dengan custom claims). Antara muka
repository (`dedupRepository.ts`) ialah sempadan yang akan disambung.

## 16. Future Phase 1.12 — Legacy Migration Dependency

Alias (`resolveCanonicalPlaceId` + `merged_from`) ialah asas migrasi selamat:
`placeId` Google lama → canonical tanpa memecah favorites/meals/deep-link.
Pelan merge boleh balik (`reversibleMetadata`) menyokong rollback berpanduan
feature-flag (Phase 1.12).

## 17. Pernyataan Eksplisit

> **No production canonical records were merged or deleted.**
>
> Enjin dedup/merge bersifat additive + emulator sahaja. Tiada rekod sumber
> dipadam, tiada `place_registry` ditulis, tiada publication, tiada perubahan
> laluan produksi. Auto-link HANYA untuk identiti tepat berkeyakinan sangat
> tinggi; kes tidak pasti masuk baris gilir semakan.
