# MakanMana Part 1 — Staging & Provenance Foundation (Phase 1.3)

> **Fasa:** 1.3 — Place Staging, Source Provenance & Review Data Foundation.
> **Sifat:** ADDITIVE backend sahaja. **Data staging TIDAK diterbitkan dan
> TIDAK nampak di app mobile.** Tiada tulisan `place_registry`. Tiada
> publication. Tiada migrasi data. Tiada deploy.
> **Kod:** `functions/src/domain/places/staging/` (+ ujian di `__tests__/`).
> **Rujukan:** Audit Phase 1.1, Schema Phase 1.2, PDF Bahagian 1.

---

## 1. Collection Structure

| Path | Tujuan | Akses |
|---|---|---|
| `place_import_batches/{batchId}` | metadata satu batch import | **server-only (deny eksplisit)** |
| `place_source_snapshots/{snapshotId}` | snapshot sumber immutable + provenance | **server-only (deny eksplisit)** |
| `place_staging/{stagingRecordId}` | rekod staging (calon + status + validasi) | **server-only (deny eksplisit)** |
| `place_staging/{id}/audit/{auditId}` | jejak audit append-only | **server-only (deny eksplisit)** |

**TIADA `place_registry` / `place_publications` ditulis dalam fasa ini.**

## 2. Import Batch Lifecycle

`PlaceImportBatch` (`importBatch.ts`). `processingStatus`:
`created → parsing → parsed → validating → ready_for_review →
{partially_failed | failed | completed | cancelled}`. Payload mentah besar
guna `SecureStorageRef` (rujukan Storage) — **tidak** disimpan inline. Ringkasan:
`BatchValidationSummary` (total/valid/invalid/warning/duplicateCandidate).

## 3. Source Snapshot Immutability

`PlaceSourceSnapshot` (`sourceSnapshot.ts`). **Immutable** selepas cipta —
repository menggunakan `.create()` (Firestore) / lempar-jika-wujud (in-memory).
Hanya `SNAPSHOT_MUTABLE_METADATA_FIELDS` (attribution, licenseId, termsMetadata,
expiresAt, normalizedPayloadHash) boleh dibetulkan melalui `correctMetadata`;
identiti/payload/sourceType **tidak boleh** ditulis semula. Satu snapshot = satu
`sourceType`. `rawPayloadHash` deterministik. Tidak pernah awam.

## 4. Normalization Flow

`normalization.ts` — `NormalizationService` + `GenericProviderNormalizer`
(adapter terkawal untuk fixture; parser Google/CSV/PDF penuh = fasa kemudian).
Input: `PlaceSourceSnapshot` + raw terkawal. Output: `NormalizedPlaceCandidate`
+ warnings/errors + `candidateHash` deterministik.

**Jaminan:** mengekalkan rujukan sumber; menormalkan nama tanpa memusnahkan
displayName; tidak pernah mereka harga/rating/waktu/halal/alahan; nilai tidak
diketahui kekal eksplisit (rating `undefined`, priceState/hoursState `unknown`).
`candidateHash` mengecualikan `createdAt/updatedAt` supaya payload setara
(susunan kunci berbeza / masa berbeza) menghasilkan hash sama (idempotency).

## 5. Staging Lifecycle

`PlaceStagingRecord` (`stagingRecord.ts`). `reviewStatus`:
`imported → normalizing → {validation_failed | needs_review} →
{approved | rejected | duplicate_candidate | split_required | cancelled}`.
`duplicate_candidate → {merged | needs_review | split_required}`.
**Approved di staging ≠ published** — rekod approved masih **tidak** nampak di
app (tiada medan `publicationStatus`, tiada laluan terbit).

## 6. Validation Rules

`validateNormalizedCandidate` (`validationResult.ts`) — `PlaceValidationResult`
{valid, errors[], warnings[], checkedRules[], validatorVersion, validatedAt}.
Setiap isu: {code, fieldPath, severity, messageKey, metadata?}. Peraturan:
candidateId/sourceSnapshot/name hadir; koordinat sah jika diberi; confidence
0..1; **medan penerbitan dilarang**; rating 0..5; reviewCount ≥0; priceState/
hoursState sah; tagId kanonikal; **dakwaan halal ≤ tahap bukti**; timestamp sah;
data tidak diketahui kekal eksplisit. `assertsAllergenSafety()` sentiasa `false`
— keselamatan alahan **tidak boleh** disimpul daripada ketiadaan data. Turut ada
`validateImportBatch`, `validateSourceSnapshot`, `validateReviewDecision`.

## 7. Review State Machine

`stagingStateMachine.ts` — `canTransitionStagingStatus(from,to)` +
`assertValidStagingTransition(from,to)` (tulen). **Dilarang:**
`imported→published`, `rejected→published`, `validation_failed→approved`
(mesti revalidate), `merged→approved` tanpa reopen. approved/rejected/merged
hanya boleh dibuka semula ke `needs_review`.

## 8. Audit Rules

`PlaceStagingAuditEntry` (`stagingAudit.ts`) — **append-only** (repository tiada
update/delete audit). Pelaku (`actorUid/actorRole`) **dibekalkan pelayan**
melalui `TrustedActor`; identiti yang didakwa klien **diabaikan** (dibuktikan
oleh ujian: `reviewedBy` & `audit.actorUid` = actor pelayan, bukan `decidedBy`
klien). Tindakan: imported, normalized, validation_passed/failed, assigned,
edited, approved, rejected, marked_duplicate, merged, reopened, cancelled.

## 9. Provenance Preservation

`SourceReference` (rekod) + `FieldProvenanceMap`/`FieldEvidence<T>` (medan, dari
Phase 1.2) dikekalkan pada calon. Menukar format **tidak** menghapuskan asal
sumber. Hash deterministik (`hashing.ts`, Node crypto, serialisasi kanonikal
kunci-diisih) menyokong idempotency & pengesanan duplikat sumber tanpa data
sensitif dalam log.

## 10. Security Boundaries

`firestore.rules` menambah **deny eksplisit** untuk `place_import_batches`,
`place_source_snapshots`, `place_staging` (+ subkoleksi `audit`) — pengguna
biasa **tidak** boleh baca/tulis. Ini **setara** dengan catch-all deny sedia
ada (tiada pelonggaran). Semua akses staging = **Admin SDK sahaja** (memintas
rules server-side). `places_cache`/`place_details` **tidak berubah** (disahkan
ujian struktur rules). Control Center kekal mock — **tidak** disambung ke
produksi; sempadan integrasi server-side ditangguh ke Phase 1.8.

**Nota ujian rules:** penafian staging kini disahkan **dua lapis** — (a)
struktur (`rules.test.ts`), dan (b) **rules-as-user sebenar** menggunakan
`@firebase/rules-unit-testing` terhadap Firestore emulator (Phase 1.3A, lihat
§10a). Integriti repository turut disahkan terhadap emulator sebenar
(`test:emulator`, Admin SDK).

## 10a. Firestore Rules Verification (Phase 1.3A)

Menutup had Phase 1.3 — penafian rules kini diuji **dari perspektif klien
sebenar**.

- **Pustaka ujian:** `@firebase/rules-unit-testing` ^5 (+ `firebase` ^12 client)
  sebagai **devDependency sahaja** (functions). Bukan dalam projek Flutter.
- **Konfigurasi emulator:** Firestore Emulator **offline** (jar dicache). Skrip
  `npm run test:rules` (`firebase emulators:exec --only firestore --project
  demo-mm-rules`). `initializeTestEnvironment` memuatkan `firestore.rules`
  sebenar. **Gagal serta-merta** jika `FIRESTORE_EMULATOR_HOST` tiada — tiada
  fallback ke Firebase langsung. `clearFirestore` setiap ujian; `cleanup`
  selepas suite.
- **Identiti diuji:** (1) tidak-log-masuk, (2) pengguna A log masuk, (3)
  pengguna B log masuk. Seeding fixture guna `withSecurityRulesDisabled`
  (setup sahaja); **semua** assertion guna `assertFails`/`assertSucceeds`.
- **Koleksi diuji:** `place_import_batches`, `place_source_snapshots`,
  `place_staging`, `place_staging/{id}/audit`, + regresi `places_cache`,
  `place_details`, `user_profiles`, `users/{uid}/favorites`.

**Matriks penafian (semua `assertFails` — LULUS):**

| Koleksi | unauth | user A | user B |
|---|---|---|---|
| place_import_batches read/write | deny/deny | deny/deny | — |
| place_source_snapshots read/write | — | deny/deny | — |
| place_staging read/create/update/delete | — | deny×4 | deny (read) |
| place_staging/audit read/create/update/delete | — | deny×4 | — |
| query place_staging / place_source_snapshots | — | deny | — |
| tulis medan dipercayai (reviewStatus/reviewedBy/approvedBy/approvalDecision/publicationStatus/verificationStatus/actorUid) | — | deny | — |

**Semakan regresi (dibenarkan — `assertSucceeds`, kekal utuh):**
- Klien **tidak** boleh tulis `places_cache`/`place_details` (deny) — kekal.
- Pengguna log masuk **boleh** baca `places_cache`/`place_details` (signedIn) —
  kekal; unauth **tidak** boleh.
- Pengguna boleh baca profil sendiri (`user_profiles/alice`), **tidak** boleh
  baca profil orang lain (`user_profiles/bob`).
- Favorites kekal owner-only (baca milik sendiri lulus; milik orang lain deny).

**Keputusan:** **24/24 ujian rules LULUS** (project emulator `demo-mm-rules`;
~3.55s). Rules Phase 1.3 lulus **tanpa perubahan** — `firestore.rules` TIDAK
diubah. Staging kekal **server/Admin SDK sahaja**. **Produksi tidak dihubungi.**

## 11. Emulator-Only Status

Repository Firestore (`firestoreRepository.ts`) diuji terhadap **emulator
sahaja** (`npm run test:emulator`, offline — jar emulator dicache). Ujian
melangkau bila `FIRESTORE_EMULATOR_HOST` tidak ditetapkan supaya **tidak
pernah** menyentuh produksi. `firestoreRepository.ts` **tidak** diimport oleh
`functions/src/index.ts` (tiada fungsi produksi baharu).

## 12. Future Phase 1.4 — Duplicate Dependency

`DuplicateCandidateRef` + status `duplicate_candidate`/`merged`/`split_required`
disediakan; **enjin skor padanan duplikat belum dibina** (Phase 1.4). Merge
mesti mengekalkan alias (`PlaceAlias`, Phase 1.2) supaya favorites/meals/
deep-link tidak pecah.

## 13. Future Phase 1.8 — Admin Integration

Callable import/approve/publish + skrin admin (Place Data Dashboard/Staging
Review/Editor/Merge) = Phase 1.8. Mesti guna custom claims + tulisan server;
Control Center **tidak** boleh tulis terus. Antara muka repository di sini
(`repository.ts`) ialah sempadan yang akan disambungkan.

## 14. Pernyataan Eksplisit

> **Staging records are not published and are not visible to the mobile app.**
>
> Semua koleksi staging = server-only (deny eksplisit + Admin SDK). Tiada
> tulisan `place_registry`, tiada publication, tiada perubahan pada laluan baca
> mobile, `places_cache`/`place_details` kekal. Aplikasi terus berjalan seperti
> sebelum ini tanpa perubahan tingkah laku.
