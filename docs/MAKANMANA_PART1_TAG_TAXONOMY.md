# MakanMana Part 1 — Canonical Tag Taxonomy & Evidence Engine (Phase 1.5)

> **Fasa:** 1.5 — Canonical Place Tag Taxonomy, Evidence & Validation Engine.
> **Sifat:** ADDITIVE backend + emulator. **Tag canonical belum disambung ke
> kad produksi atau skor cadangan.** Tiada tulisan `place_registry`, tiada
> publication mobile, tiada migrasi, tiada deploy.
> **Kod:** `functions/src/domain/places/tags/` (+ ujian di `__tests__/`).
> **Rujukan:** Audit 1.1, Schema 1.2, Staging 1.3, Rules 1.3A, Dedup 1.4, PDF.

---

## 1. Tag-Family Definitions

`tagFamilies.ts` — `TAG_FAMILY_DEFINITIONS` (15 keluarga, guna semula
`TAG_FAMILIES`/`TagFamily` Phase 1.2). Setiap `TagFamilyDefinition`:
{familyId, labelKey, descriptionKey, safetySensitive, allowsMultiple,
hierarchical, requiredForPublication, allowedEvidenceLevels,
minimumConfidenceForStorage, minimumConfidenceForPublication, conflictPolicy,
version, status}.

| Keluarga | multi? | safety? | conflictPolicy | aras bukti dibenarkan |
|---|---|---|---|---|
| place_type | ya | — | multi_value | verified/reported/inferred |
| cuisine, dish | ya | — | multi_value (hierarki) | verified/reported/inferred |
| meal_slot | ya | — | multi_value | verified/reported/inferred |
| mood_support | ya | — | multi_value | reported/inferred |
| service | ya | — | multi_value | verified/reported |
| ambience | ya | — | multi_value | reported/inferred |
| health | ya | — | multi_value | verified/reported/inferred |
| dietary | ya | **ya** | multi_value | verified/reported (**tiada inferred**) |
| allergen | ya | **ya** | multi_value | verified/reported/**unknown** (tiada inferred) |
| halal_evidence | **tidak** | **ya** | single_value | verified/reported/unknown |
| spice, portion, speed, price | **tidak** | — | single_value | (ikut keluarga) |

## 2. Canonical ID Rules

`tagId` = **snake_case huruf kecil** (`^[a-z0-9_]+$`), bebas bahasa, stabil
selepas terbit, **unik merentas semua keluarga**. Beberapa ID benih dinamakan
untuk elak perlanggaran silang-keluarga: `takeaway_service` (bukan takeaway),
`speed_slow/normal/fast`, ambience `upscale` (bukan premium), `supper_mood`
(bukan supper), dish `tea_drink`/`ayam_geprek`. Aliases memetakan ID lama →
canonical; tag deprecated → `replacedByTagId`. Tiada tagId gandaan; kitaran
parent/child dilarang (disahkan `validateTagDefinitions`).

## 3. Seed Taxonomy

`tagRegistry.ts` — `SEED_TAG_DEFINITIONS` (~120 tag) merangkumi place_type,
meal_slot, service, ambience, health, dietary, allergen, halal_evidence, portion,
speed, price, spice, mood_support, cuisine (Malaysia + serantau), dish (wakil).
**Peraturan lanjutan:** tambah tag baharu melalui `def(family, id, opts)` dengan
ID snake_case unik; jangan cipta setiap hidangan dalam fasa ini — dish adalah
wakil & boleh diperluas. `CANONICAL_TAG_REGISTRY = buildTagRegistry(SEED)`
menyediakan `byId`, `aliasMap`, `byFamily`; `resolveTagId` menyelesaikan
alias + gantian deprecated (terbatas, kalis-gelung).

## 4. Evidence-Level Policy

`evidencePolicy.ts` — `evaluateEvidencePolicy(ev, tagDef, familyDef)`. Aras
bukti mesti dibenarkan oleh keluarga. `defaultEvidenceLevelForSource`:
licensed_dataset→verified; provider/merchant/owner/community→reported;
makanmana→inferred. Kelulusan admin (`approvedBy`) menaikkan ke verified.

## 5. Confidence Thresholds

Simpanan lalai ≥0.3; terbit lalai ≥0.5. Keluarga safety-sensitive lebih ketat:
simpanan ≥0.5, terbit ≥0.7 (dietary/allergen/halal).

## 6. Safety-Sensitive Rules

Tag safety-sensitive **tidak boleh** bergantung pada "inferred" kecuali keluarga
membenarkannya (dietary/allergen **tiada** inferred). Kata kunci ulasan kabur
tidak boleh mencipta tag keselamatan disahkan.

## 7. Halal Evidence Rules

- `certified` MESTI `evidenceLevel: verified` **DAN** pengesahan rasmi
  (`approvedBy` admin **atau** `sourceType: licensed_dataset`) — dakwaan
  merchant/komuniti sahaja TIDAK memadai. **Sijil tidak boleh disimpul.**
- `merchant_claimed` hanya dari `sourceType: merchant/owner_upload`.
- `community_reported` hanya dari `sourceType: community`.
- `unknown` eksplisit; `possible_non_halal` perlu bukti (bukan unknown/inferred).

## 8. Dietary Rules

Keluarga dietary safety-sensitive; **tiada aras "inferred"** — ketiadaan kata
kunci daging TIDAK membuktikan vegetarian/vegan. `vegan_options` tanpa bukti
sokongan (mis. inferred) **gagal**; terbit perlu confidence ≥0.7 + bukti
reported/verified.

## 9. Allergen Rules

Kehadiran allergen (peanuts, dsb.) boleh `reported`/`verified` (dengan
`sourceRecordId` menu). **Ketiadaan data allergen kekal `unknown` — TIDAK PERNAH
"selamat".** Secara struktur tiada medan "allergen-safe", jadi keselamatan tidak
boleh disimpul. Aras `inferred` tidak dibenarkan untuk allergen.

## 10. Health-Tag Rules

`verified` health perlu bukti menu/hidangan (`sourceRecordId`). Inferens
peringkat-restoran mesti keyakinan rendah (`inferred` + confidence >0.5 →
gagal). Ulasan "healthy" → hanya tag `inferred` keyakinan rendah, bukan verified.

## 11. Conflict Detection

`tagConflicts.ts` — `detectTagConflicts(tagSet, registry)` →
{conflicts[], warnings[], resolutionRequired, safeForPublication}. Keluarga
single_value/exclusive_states dengan >1 tag = konflik (price budget+luxury,
spice non_spicy+extreme). Pasangan `exclusionTagIds` = konflik (halal certified
↔ possible_non_halal). Deprecated + gantian serentak = amaran. **Berbilang
cuisine / meal_slot BUKAN konflik.**

## 12. Alias / Deprecation

Alias memetakan ID lama → canonical (`malaysian`→`malay`, `ayam_gepuk`→
`ayam_geprek`). Tag deprecated (`western_food`) diselesaikan ke `replacedByTagId`
(`western`). `resolveTagId` terbatas & kalis-gelung.

## 13. Tag Normalization

`tagNormalization.ts` — `normalizeCanonicalTagSet(inputTags, registry)`
deterministik: resolve alias→canonical, buang duplikat (kekal bukti TERKUAT),
susun ikut keluarga→tag, kekal provenance. **Tidak** menaik taraf aras bukti /
confidence secara automatik. Pulang {normalizedTagSet, aliasResolutions,
duplicateResolutions, conflicts, warnings}; tag tidak diketahui digugurkan
dengan amaran.

## 14. Tag Merge Resolution

`tagMerge.ts` — `mergeCanonicalTagSets(tagSets, registry)`: pilih bukti TERKUAT
per tag (pangkat evidence>confidence>kelulusan>kesegaran — **bukan
last-write-wins**), **kekalkan SEMUA provenance**. Konflik keluarga
safety-sensitive → `safety_conflict_requires_review` (tidak memadam bukti lemah
secara senyap).

## 15. Localization Contract

`tagLocalization.ts` — ID canonical disimpan backend; `labelKey` (`tag.<family>.<id>`)
dihantar ke klien; label BM/EN/ZH/TA kekal sumber l10n; fallback selamat =
label English canonical/ID. `isLikelyLocalizedTagId` mengesan ID label terjemah
(ruang, huruf besar, tanda baca, non-ascii) — transliterasi canonical sah
(`ayam_geprek`) TIDAK ditolak.

## 16. Repository Design

`tagRepository.ts` interfaces + `inMemoryTagRepository.ts` + (emulator)
`firestoreTagRepository.ts`. Koleksi: `place_tag_definitions/{tagId}`,
`place_tag_sets/{placeId}/evidence/{tagId}`, `place_tag_sets/{placeId}/audit/{auditId}`.
Operasi: seed definisi, get, listByFamily (terbatas), resolveAlias,
createProposedEvidence, storeNormalizedTagSet, transitionEvidenceStatus (mesin
keadaan: proposed→needs_review→approved/rejected→expired/superseded), audit
append-only. **Tiada** bacaan mobile/publication/tulisan klien/place_registry.

## 17. Security Boundary

`firestore.rules` — deny eksplisit `place_tag_definitions`, `place_tag_sets`
(+`evidence`, `audit`). Pengguna biasa **tidak** boleh baca/tulis/query/luluskan/
tolak. **Setara** catch-all (tiada pelonggaran). Disahkan rules-as-user sebenar
(@firebase/rules-unit-testing) + integriti repository terhadap emulator.
Pelaku audit server-provided (identiti klien tidak dipercayai).

## 18. Golden Scenarios (diuji)

| # | Senario | Keputusan |
|---|---|---|
| A | Google=restaurant, merchant=cafe | kedua-dua bukti dikekalkan; multi_value → tiada konflik |
| B | Merchant dakwa halal | `merchant_claimed` (bukan certified) |
| C | Komuniti lapor halal | `community_reported` |
| D | Sijil rasmi diberi | `certified` selepas pengesahan rasmi sah |
| E | Tiada info allergen | `unknown` (tidak pernah selamat) |
| F | Menu senarai peanuts | tag kehadiran peanuts + bukti |
| G | Ulasan sebut "healthy" | health inferred keyakinan rendah sahaja |
| H | Menu disah: grilled + protein | grilled/high_protein bukti lebih kuat |
| I | Tag sama dari dua sumber | bukti terkuat dipilih; kedua provenance dikekal |
| J | ID cuisine deprecated | alias ke gantian canonical |

## 19. Current Emulator-Only Status

Repository Firestore (`firestoreTagRepository.ts`) diuji terhadap emulator sahaja
(`npm run test:emulator`); tidak diimport oleh `functions/src/index.ts` (tiada
fungsi produksi). Ujian: 44 deterministik tag (jumlah 155 domain), 4 emulator
repository tag, 7 rules tag.

## 20. Future Phase 1.8 — Admin Dependency

Pengeditan tag admin + kelulusan/penolakan per-tag + Tag Editor = Phase 1.8
(custom claims + callable server). Antara muka repository (`tagRepository.ts`)
ialah sempadan yang akan disambung. Pengeditan admin mesti boleh diaudit.

## 21. Future Phase 1.9 — Card-Display Dependency

Pemetaan tag → `PlaceCardData.cuisineTagIds/placeTypeTagIds` + rezeki l10n +
lencana pengesahan = Phase 1.9. Wording halal/diet/alahan mesti mengikut bukti
(rujuk PDF §15).

## 22. Pernyataan Eksplisit

> **Canonical tags are not yet connected to production cards or recommendation
> scoring.**
>
> Taksonomi, polisi bukti, pengesahan, pengesanan konflik, normalisasi & merge
> bersifat additive + emulator sahaja. Tiada tag diterbitkan ke mobile, tiada
> `place_registry` ditulis, tiada perubahan laluan produksi. Sijil halal tidak
> boleh disimpul; keselamatan alahan tidak boleh disimpul dari ketiadaan data.
