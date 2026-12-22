# MakanMana Core Food Intelligence A-to-Z

> **Jenis dokumen:** Audit sumber READ-ONLY + dokumentasi teknikal.
> **Status:** DOCUMENTATION COMPLETE WITH LIVE VERIFICATION REQUIRED.
> **Tiada kod produksi diubah. Tiada apa-apa di-deploy. Tiada rules ditukar.**
>
> Audit ini memisahkan **FAKTA keadaan semasa** (Seksyen 1–59) daripada
> **CADANGAN** (Seksyen 60–67). Semua ketidakpastian ditanda. Semua dakwaan
> "berfungsi" disandarkan pada laluan panggilan sebenar dengan fail + kaedah.
>
> **Nota liputan:** Dokumen ini merangkumi *Core Food Intelligence* sahaja
> (spin, cadangan, skor, mood, taste profile, food memory, meal plan, weekly
> report, gating). Ciri sosial (Threads/Feed/DM/Group/Follow) dan Admin
> **DIKECUALIKAN** kecuali di mana ia menyentuh aliran makanan.

---

## Jadual Ringkasan Sistem (Summary Table)

| Area | Status Semasa | Sumber Kebenaran | Backend Connected | Tested | Risiko Utama |
|---|---|---|---|---|---|
| MakanManaUserContext | IMPLEMENTED & ACTIVE | `StateNotifier` + Firestore hydrate | Separa (payload diabaikan) | Tidak | Payload penuh dibina tapi backend abai; guna hydrate server |
| App-start hydration | IMPLEMENTED & ACTIVE | `MakanManaUserContextRepository` | Ya (baca 7 dok) | Tidak | Bahasa boleh terlepas kekal ikut locale |
| Onboarding save | IMPLEMENTED & ACTIVE | `user_profiles/{uid}` | Ya | Render sahaja | — |
| Taste Profile | IMPLEMENTED, PARTIALLY CONNECTED | Taxonomy statik + `user_profiles` | Separa | Ya (taxonomy) | ID kanonikal alahan ≠ kunci backend (Seksyen 57) |
| Location / Radius | IMPLEMENTED & ACTIVE | `geolocator` + context (KM) | Ya | Tidak | Radius default disimpan, `selectedRadius` sesi sahaja |
| Time slot | IMPLEMENTED & ACTIVE | `TimeSlotUtils` / `timeSlot.ts` | Ya (dikira server) | Tidak | — |
| Weather | NOT FOUND (mood proxy sahaja) | — | Tidak | Tidak | `moodHujan` = mood manual, bukan cuaca sebenar |
| Mood System | IMPLEMENTED & ACTIVE (2 enjin) | `mood_formula.dart` + `scoringService.ts` | Ya | Tidak | Dua formula mood berlainan (client vs server) |
| Home AI Pick | IMPLEMENTED & ACTIVE | `homeSuggestionProvider` (preview) | Ya | Tidak | Fallback sample bila Functions offline |
| Spin | IMPLEMENTED & ACTIVE | `SpinController` + getSuggestions | Ya | Sebahagian (widget) | Fallback tempatan guna dummy statik |
| getSuggestions | IMPLEMENTED & ACTIVE | `functions/.../getSuggestions.ts` | Ya (callable) | **Tidak** | 0 ujian backend |
| Scoring engine | IMPLEMENTED & ACTIVE | `scoringService.ts` | Ya | **Tidak** | 0 ujian; berat `diet/weather/placePerformance` tak dipakai |
| Google Places | IMPLEMENTED & ACTIVE | `placesService.ts` (Nearby New) | Ya | Tidak | Bergantung `GOOGLE_MAPS_API_KEY` secret |
| Cache / place_details | IMPLEMENTED & ACTIVE | `places_cache`, `place_details` | Ya | Tidak | TTL 7 hari; tiada bukti deploy |
| Hard filters | IMPLEMENTED (nipis) | `scoringService.ts` filter | Ya | Tidak | Hanya `isOpen`+exclude; alahan = penalti, bukan buang |
| Match score / reasons | IMPLEMENTED & ACTIVE | `scoringService.ts` | Ya | Tidak | Skor dikepit 40–99 |
| Negative signals | IMPLEMENTED & ACTIVE | `scoringService.ts` | Ya | Tidak | Best-effort; alahan silap-peta |
| Suggestion session | IMPLEMENTED & ACTIVE | `suggestion_sessions/{id}` | Ya | Tidak | Tiada expiry/resume |
| Accept / Reject | IMPLEMENTED & ACTIVE | `submitFeedback` + controllers | Ya | Sebahagian | Reject preview = "skip" sahaja |
| Skip / Next | IMPLEMENTED & ACTIVE | `SuggestionActionController` | Ya | Tidak | Preview guna alternatif tempatan |
| Meal logging / History | IMPLEMENTED & ACTIVE | `users/{uid}/meals` | Ya | Tidak | Dua laluan tulis (server + client) |
| Food Memory / AI Brain | IMPLEMENTED & ACTIVE | `recalculateUserBrain` → `user_brain_profiles` | Ya | Tidak | Dikira; sebahagian dipakai skor |
| Events / Analytics | IMPLEMENTED & ACTIVE | `events/{id}` append-only | Ya | Tidak | Volum tulisan tinggi |
| algo_configs / versioning | CONFIGURED BUT NOT CONSUMED | `constants.ts` (hardcoded) | Tidak | Tidak | Berat sebenar hardcoded, bukan dari Firestore |
| A/B bucketing | NOT FOUND | — | Tidak | Tidak | Tiada bucketing langsung |
| Meal Plan | IMPLEMENTED & ACTIVE (client) | `meal_plan_service.dart` | Tidak (guna nearby) | Tidak | Enjin skor ke-3 yang berasingan |
| AI Food Coach / Weekly Report | IMPLEMENTED & ACTIVE (Pro) | `getWeeklyReport.ts` | Ya | Tidak | Tips berperaturan, bukan LLM |
| Fit Goal → food | IMPLEMENTED (nipis) | `fitness_profiles.mainGoal` | Ya | Tidak | Hanya `fitGoal` string dipakai |
| Sport Mood → food | STORED, NOT USED | `sport_preferences` | Tidak | Tap flow diuji | Dihantar/disimpan, backend abai |
| Budget signals | IMPLEMENTED (profil) | `user_profiles.budgetMax` | Ya | Tidak | `budget_profiles` dihidrat tapi tak masuk skor |
| Meal Wallet → food | STORED, NOT USED | `meal_expenses` | Tidak | Tidak | Tiada kesan pada cadangan |
| Free/Plus/Pro gating | IMPLEMENTED & ACTIVE | `Entitlement` + server plan | Ya (spin/report) | Sebahagian | Kebanyakan gate client sahaja |
| Spin quota | IMPLEMENTED & ACTIVE | `usageService.reserveSpin` (txn) | Ya | Sebahagian | Kalis race (transaction) |
| Loading/Empty/Error | IMPLEMENTED & ACTIVE | Home + Suggestion screens | Tidak | Render | — |
| Localization / canonical IDs | IMPLEMENTED & ACTIVE | l10n + taxonomy | Ya | Ya | zh/ta "pending native review" |

---

## 1. Executive Summary

MakanMana ialah aplikasi cadangan makanan (Flutter + Riverpod + GoRouter +
Firebase, region `asia-southeast1`, pakej `com.makanmana.apps`). Enjin
cadangan **wujud dan aktif hujung-ke-hujung**: klien membina konteks pengguna,
memanggil Cloud Function `getSuggestions`, yang mendapatkan calon dari Google
Places API (New) dengan cache 7-hari, menskor mereka dengan enjin pemberat,
menyimpan sesi + rekod cadangan, dan memulangkan cadangan utama + alternatif.
Maklum balas (accept/reject) mengalir melalui `submitFeedback`, meal direkod,
dan `recalculateUserBrain` mengemas kini profil "AI Brain" pengguna.

**Yang benar-benar berfungsi (IMPLEMENTED & ACTIVE):** spin sebenar, Home AI
Pick preview, retrieval Google Places + cache, enjin skor pemberat (budget,
distance, rating×confidence, variety, mood, userPreference, goal, isyarat
keselamatan), kuota spin kalis-race, sesi cadangan, accept/reject/skip,
meal logging, Food Memory harian + atas-permintaan, events append-only,
Weekly Report/Food Coach (Pro), Meal Plan (Pro, client-side).

**Isu struktur paling penting (perlu baiki):**

1. **Tiga enjin skor berasingan** dengan logik/berat berlainan:
   `scoringService.ts` (server, sebenar), `mood_formula.dart` (client, susun
   semula senarai nearby), `meal_plan_service.dart` (client, Meal Plan). Tiada
   satu sumber kebenaran skor.
2. **Payload klien besar sebahagian besarnya diabaikan** oleh backend —
   `getSuggestions` hanya membaca `lat/lng/radius/mood/languageCode/mode`;
   segala diet/alahan/bajet/cuisine dihidrat semula **server-side** dari
   Firestore. Medan lain dalam `buildSuggestionRequestBase()` adalah *dead
   weight* pada wayar.
3. **ID kanonikal alahan taxonomy ≠ kunci `ALLERGY_CONFLICT` backend**
   (Seksyen 57) — isyarat keselamatan alahan *best-effort* gagal mencetus
   untuk hampir semua alahan kecuali `gluten`.
4. **`algo_configs` dikonfigur tetapi tidak digunakan** — berat sebenar
   hardcoded dalam `constants.ts`. Tiada A/B bucketing. Tiga berat
   (`diet`, `weather`, `placePerformance`) ditakrif tetapi tidak dirujuk.
5. **Sifar ujian pada enjin cadangan** — tiada ujian untuk `scoreAndRank`,
   `getSuggestions`, `moodScore`, `applyMoodRanking`, atau `buildMealPlan`.
6. **Sport Mood + Meal Wallet disimpan tetapi tidak menjejaskan cadangan.**

**Status deploy backend TIDAK dapat disahkan dari sumber** — memerlukan
pengesahan hidup (Seksyen 66).

## 2. Audit Scope

**INCLUDE:** 82 item spec dari MakanManaUserContext → known gaps/risks (rujuk
prompt). **EXCLUDE:** Threads, Feed sosial, Public Food Profile, Follow, DM,
Group moderation, Control Center, Admin, marketing, pembayaran (kecuali gating
makanan), Tong-Tong Bill (kecuali data menjejaskan cadangan — ia **tidak**).

Fail teras diinspeksi (tidak menyeluruh — lihat Appendix A):
`functions/src/callable/{getSuggestions,getNearbyPlaces,submitFeedback,recalculateUserBrain,getWeeklyReport,seedDefaultAlgoConfig}.ts`,
`functions/src/services/{scoringService,placesService,eventService,usageService}.ts`,
`functions/src/scheduled/updateBrainMetrics.ts`, `functions/src/config/constants.ts`,
`functions/src/utils/timeSlot.ts`, `functions/src/types/place.ts`,
`functions/src/index.ts`, `firestore.rules`, `firestore.indexes.json`,
`lib/core/models/makanmana_user_context.dart`,
`lib/core/providers/makanmana_user_context_provider.dart`,
`lib/core/data/makanmana_user_context_repository.dart`,
`lib/core/services/{cloud_suggestion_service,user_brain_service}.dart`,
`lib/core/mood/mood_formula.dart`, `lib/core/events/event_types.dart`,
`lib/core/entitlement/entitlement.dart`,
`lib/features/suggestions/{spin_controller,suggestion_action_controller,suggestion_repository}.dart`,
`lib/features/home/home_screen.dart`, `lib/features/pro/meal_plan_service.dart`,
`lib/features/taste/{taste_taxonomy,taste_compat,taste_profile_sync}.dart`,
`lib/core/utils/place_actions.dart`, `lib/models/place_summary.dart`.

## 3. Repository and Architecture Map

```mermaid
graph TD
  subgraph Client["Flutter Client (lib/)"]
    UI["Screens: Home / Suggestion / Restaurant / Pro / Taste"]
    CTX["MakanManaUserContext (StateNotifier)"]
    PROV["Riverpod providers (core/providers.dart)"]
    SPIN["SpinController + SuggestionActionController"]
    CSS["CloudSuggestionService (callable client)"]
    MOOD["mood_formula.dart (client re-rank)"]
    MP["meal_plan_service.dart (client planner)"]
  end
  subgraph Functions["Cloud Functions (functions/src/) region asia-southeast1"]
    GS["getSuggestions"]
    GNP["getNearbyPlaces"]
    SF["submitFeedback"]
    RUB["recalculateUserBrain"]
    UBM["updateBrainMetrics (scheduled 03:00)"]
    GWR["getWeeklyReport"]
    SCORE["scoringService.scoreAndRank"]
    PLACES["placesService.searchNearby"]
  end
  subgraph FS["Firestore"]
    UP["user_profiles"]
    UB["user_brain_profiles"]
    MEALS["users/{uid}/meals"]
    SUG["users/{uid}/suggestions"]
    SESS["suggestion_sessions"]
    EV["events"]
    PC["places_cache / place_details"]
    DU["daily_usage"]
    BM["brain_metrics"]
    AC["algo_configs (unused)"]
  end
  GMAPS["Google Places API (New)"]
  UI --> CTX --> PROV --> CSS --> GS
  PROV --> CSS --> GNP
  SPIN --> CSS
  MOOD --> UI
  MP --> UI
  GS --> SCORE
  GNP --> SCORE
  GS --> PLACES --> GMAPS
  PLACES --> PC
  GS --> SESS & SUG & EV & DU
  SF --> MEALS & SUG & SESS & EV
  RUB --> UB
  UBM --> BM
  CTX -. hydrate .-> UP & UB & MEALS
  GS -. read .-> UP & UB & MEALS
```

**Rangka:** Client (Riverpod state + callable clients) → Cloud Functions
(callable + scheduled, Admin SDK memintas rules) → Firestore + Google Places.
Klien mempunyai **laluan fallback tempatan** (dummy) yang aktif bila Functions
tidak tersedia — sentiasa ditanda `isSample`/`offline_fallback`.

## 4. Current System Status

| Klasifikasi | Bilangan kasar | Contoh |
|---|---|---|
| IMPLEMENTED & ACTIVE | ~34 | getSuggestions, scoring, places, spin, accept/reject, brain, weekly report |
| IMPLEMENTED, PARTIALLY CONNECTED | ~9 | Taste profile→backend alahan; payload klien; budget_profiles; fitGoal |
| IMPLEMENTED BUT STATIC/MOCKED | ~4 | `DUMMY_PLACES`, `DummySuggestionService`, mood config statik, meal-plan idea |
| IMPLEMENTED BUT UNUSED | ~5 | `algo_configs`, berat `diet/weather/placePerformance`, sport mood, `submitFeedback` view_details/open_map cabang |
| DUPLICATED | 3 enjin skor | server / mood_formula / meal_plan |
| CONFIGURED BUT NOT DEPLOYED (unverified) | Semua Functions | Status deploy tak dapat disah dari sumber |
| NOT FOUND | Weather sebenar, A/B bucketing, algorithmVersion dinamik | — |

## 5. End-to-End User Journey

```mermaid
flowchart LR
  A[Buka app] --> B[Splash: hidrat context]
  B --> C[Home: greeting + radius + mood chips]
  C --> D[AI Pick preview via getSuggestions mode=preview]
  C --> E[Nearby grid via getNearbyPlaces + mood re-rank]
  C --> F[Tekan Spin]
  F --> G{Free & habis kuota?}
  G -- ya --> H[Paywall]
  G -- tidak --> I[getSuggestions mode=spin]
  I --> J[Suggestion Screen: primary + alternatives]
  J --> K[Accept -> meal + event + brain]
  J --> L[Reject reason -> next candidate]
  J --> M[Open Map / View Detail]
  K --> N[History + rating prompt]
```

## 6. End-to-End Data Flow

```mermaid
sequenceDiagram
  participant U as User
  participant H as Home/Spin (client)
  participant CS as CloudSuggestionService
  participant GS as getSuggestions (CF)
  participant PL as placesService
  participant GP as Google Places
  participant FS as Firestore
  U->>H: tekan Spin (mood)
  H->>CS: getSuggestions(payload, mode=spin)
  CS->>GS: callable.call (JSON-safe)
  GS->>FS: read users.plan
  GS->>FS: reserveSpin (transaction daily_usage)
  GS->>FS: read user_profiles + meals(5) + brain + fitness
  GS->>PL: searchNearby(lat,lng,radius)
  PL->>FS: places_cache get (TTL 7d)
  alt cache miss
    PL->>GP: POST searchNearby (FieldMask)
    PL->>FS: write places_cache + place_details
  end
  GS->>GS: scoreAndRank(candidates, ctx)
  GS->>FS: write suggestion_sessions + suggestions + events
  GS-->>CS: {primary, alternatives, sessionId, spinUsed}
  CS-->>H: CloudSpinResult
  H->>U: papar Suggestion Screen
```

## 7. MakanManaUserContext

**Fail:** `lib/core/models/makanmana_user_context.dart` (objek immutable +
`copyWith`), `lib/core/providers/makanmana_user_context_provider.dart`
(`StateNotifier`, kekal hidup sepanjang sesi — bukan autoDispose).
**Sumber kebenaran:** `StateNotifierProvider<MakanManaUserContextNotifier>`,
dihidrat dari Firestore, dijambatani ke provider lama (`selectedMoodProvider`,
`languageProvider`, `spinThemeProvider`) melalui `_bridgeLegacyProviders()`.

**Kandungan (blok A–K):** identiti, lokasi/radius (KM), profil makanan, mood,
tema, ringkasan Food Memory, ringkasan sejarah makan, Pro/Diet Goal,
Fit/Sport bridge, bajet, sesi cadangan. Semua medan ada default selamat.

**Derivasi penting:** `effectiveRadiusKm` (clamp 0.5..maxTravel),
`effectiveRadiusMeters`, `isPro`, `isPlusOrPro`.

**Pembina payload:** `buildSuggestionRequestBase()` (baris 288–317) menghasilkan
±26 medan. **PENTING (fakta):** komen dalam kod sendiri berkata *"TIDAK dipanggil
oleh Home dalam Prompt 2"*; ia **kini dipanggil** oleh `SpinController.spin()`
dan `homeSuggestionProvider`, tetapi **backend hanya membaca `lat/lng/radius*/
mood/selectedMood/languageCode/mode`** (Seksyen 16–17). Medan lain
(diet, allergies, budget, favoriteCuisines, fitGoal, foodMemorySummary…)
dihantar tetapi **diabaikan** oleh `getSuggestions.ts` — server menghidratnya
semula dari Firestore. Ini bukan pepijat crash (JSON dibersihkan), tetapi
**payload gemuk tanpa kesan**.

### 10-titik sumber kebenaran (setiap ciri)
| Ciri | Ubah di | Held lokal | Persist | Hidrat | Baca oleh | Cetus recalc | Kekal restart | User-scoped | Dalam getSuggestions | Kesan cadangan |
|---|---|---|---|---|---|---|---|---|---|---|
| Mood | Home chip | context.selectedMood | `selectedMoodProvider` (RAM) | dari provider | Home/Spin | tidak | **tidak** (RAM) | ya | ya (dibaca) | ya |
| Radius (selected) | Radius sheet | context.selectedRadiusKm | tidak (sesi) | default sahaja | Home/Spin | tidak | tidak | ya | ya | ya |
| Radius (default) | "Set default" | context.defaultRadiusKm | `user_profiles.defaultRadiusKm` | ya | Home/Spin | tidak | ya | ya | ya | ya |
| Diet/Alahan | Taste/Food profil | context | `user_profiles` | ya | server (hydrate) | ya | ya | ya | **abai payload; guna server** | ya (server) |
| Bajet | Food profil | context | `user_profiles.budgetMin/Max` | ya | server | ya | ya | ya | abai payload; guna server | ya |
| Cuisine kegemaran | Cuisine picker | context | `user_profiles.favoriteCuisines` | ya | server | ya | ya | ya | abai payload; guna server | ya |
| Diet Goal | Profil | context | `user_profiles.dietGoal` | ya | server (Pro sahaja) | tidak | ya | ya | abai payload; guna server | ya (Pro) |
| Fit Goal | Fit onboarding | context | `fitness_profiles.mainGoal` | ya | server | tidak | ya | ya | abai payload; guna server | ya (nipis) |
| Sport Mood | Sport screen | context | `sport_preferences` | ya | — | tidak | ya | ya | **tidak dibaca** | **tidak** |

## 8. App Startup and User Hydration

```mermaid
sequenceDiagram
  participant S as Splash/Home initState
  participant N as ContextNotifier.loadForUser
  participant R as ContextRepository.hydrate
  participant FS as Firestore
  S->>N: loadForUser(uid)
  N->>N: skip jika loadedUid==uid & ready/loading
  N->>R: hydrate(uid, base=mood/lang/theme sesi)
  R->>FS: Future.wait(users, user_profiles, user_brain_profiles, fitness_profiles, sport_preferences, budget_profiles, meals(8)) timeout 10s
  R->>R: _summariseMeals -> topCuisines/recentPlaceIds
  R-->>N: MakanManaUserContext(ready)
  N->>N: paksa languageCode = locale app semasa
```

**Fakta:** `hydrate()` (`makanmana_user_context_repository.dart:24`) membaca **7
dokumen selari** dengan timeout 10s; kegagalan → default selamat (tidak crash).
`loadForUser` dipanggil dari `HomeScreen.initState` (`home_screen.dart:138`) dan
splash. **Nota:** selepas hidrat, `languageCode` ditimpa semula kepada locale
app semasa (`makanmana_user_context_provider.dart:93`) — jadi bahasa durable
Firestore **tidak** menukar bahasa yang dilihat pada muatan ini.

## 9. Onboarding

**Fail:** `lib/features/onboarding/onboarding_screen.dart` (8-langkah, ditulis
semula untuk ISSUE 003). **Simpan:** melalui `updateFoodProfile` /
`writeProfileFields` ke `user_profiles/{uid}`. **Cetus:** menulis profil
memanggil `userBrainServiceProvider.recalculate()` (throttled).
**Status:** IMPLEMENTED & ACTIVE. Ujian: `onboarding_render_test.dart` (6
ujian, render/viewport sahaja — bukan logik simpan).

## 10. Taste Profile

**Fail:** `lib/features/taste/taste_taxonomy.dart` (SUMBER KEBENARAN kanonikal,
ID stabil + label 4-bahasa), `taste_compat.dart` (pemeta legasi ↔ kanonikal,
matriks konflik, normalisasi custom), `taste_profile_sync.dart`
(`canonicalizeForSave` / `hydrateCanonicalFromLegacy`), `taste_pickers.dart`
(sheet keterukan alahan + pemetik cuisine).

**Taksonomi (senarai kanonikal, Appendix D):** `kFoodGoals`, `kHalalOptions`,
`kDietPatterns`, `kAllergensCommon/Local/Other`, `kAllergySeverity`,
`kAllCuisines`, `kSpiceLevels`, `kTastePreferences`, `kMealTimes`,
`kMealContexts`, `kBudgetPresets`, `kDistancePresets`, `kMealBalanceDimensions`,
`kFrequencyLevels`, `kRepeatTolerance`, `kDiscoveryLevels`.

```mermaid
flowchart LR
  PICK[Taste UI pilihan kanonikal] --> CFS[canonicalizeForSave]
  CFS --> LEG[UserProfile medan legasi rata: dietType/halalPreference/spicyPreference/allergies/favoriteCuisines]
  LEG --> WPF[writeProfileFields -> user_profiles/uid]
  WPF --> RC[userBrainService.recalculate throttled]
  WPF -. hydrate .-> CTX[MakanManaUserContext]
  WPF -. server read .-> GS[getSuggestions scoring]
  GS -. C1 alahan ID tak padan .-> BROKEN[ALLERGY_CONFLICT tak cetus]
```

**Aliran simpan (`canonicalizeForSave`, `taste_profile_sync.dart:16`):**
menurunkan pilihan kanonikal ke medan legasi rata pada `UserProfile`:
`dietType` (corak pertama), `halalPreference` (bool), `spicyPreference` (int),
`allergies` (senarai rata gabungan), `favoriteCuisines`. **Inilah yang dibaca
backend.**

**Status:** IMPLEMENTED, PARTIALLY CONNECTED.
- UI + persistence + taxonomy + ujian: **ada**.
- **Sambungan skor: separa** — `dietType`, `halalPreference`, `spicyPreference`,
  `favoriteCuisines` sampai ke `scoringService.ts`. **TETAPI ID alahan
  kanonikal tidak sepadan kunci backend** (Seksyen 21/57 — CRITICAL).
- zh/ta = **"Pending native review"** (kosmetik, bukan crash).

Ujian: `taste_taxonomy_test.dart` (17), `taste_pickers_test.dart` (9),
`taste_profile_persistence_test.dart` (8), `taste_compat_legacy_test.dart` (3),
`taste_profile_screen_test.dart` (2).

## 11. Location and Radius

```mermaid
flowchart LR
  GEO[geolocator getPosition] --> LP[locationServiceProvider]
  LP --> NP[nearbyPlacesProvider]
  LP --> SPIN[SpinController.spin]
  NP --> UPD[context.updateLocation lat/lng]
  RADSHEET[Radius sheet 1/3/5/10/15 km] --> SEL[updateSelectedRadiusKm sesi]
  RADSHEET --> DEF[updateDefaultRadiusKm -> user_profiles]
  SEL --> ERM[effectiveRadiusMeters]
  ERM --> GS[getSuggestions radiusMeters]
```

**Fakta:** Radius disimpan dalam **KM** dalam context, ditukar ke **meter**
(`effectiveRadiusMeters`) hanya semasa panggilan CF. Pilihan UI:
`[1,3,5,10,15]` km (`home_screen.dart:181`). Backend default `3000 m` bila
tiada. `homeSuggestionProvider` membundarkan lokasi ke ~1 km (×100 round)
supaya jitter GPS tidak mencetus refetch. **Risiko:** `selectedRadiusKm` sesi
sahaja (tidak persist); hanya "Set default" menulis Firestore.

## 12. Time, Meal Slot and Weather

**Time slot (kanonikal, dikira dua tempat — mesti kekal segerak):**
`lib/core/utils/time_slot_utils.dart` (client) ↔ `functions/src/utils/timeSlot.ts`
(server). Slot: `breakfast` 5–11, `lunch` 11–15, `tea` 15–18, `dinner` 18–22,
`supper` selainnya. Server guna `malaysiaNow()` (UTC+8, bebas zon pelayan).

**Weather:** **NOT FOUND** sebagai input sebenar. `moodHujan` ("hari hujan")
ialah **mood manual** yang dipilih pengguna, bukan data cuaca. Berat `weather:
0.4` wujud dalam `DEFAULT_WEIGHTS` tetapi **tidak pernah dirujuk** oleh
`scoreAndRank`. Klasifikasi: berat weather = IMPLEMENTED BUT UNUSED.

## 13. Mood System

**DUA enjin mood wujud (DUPLICATED):**

1. **Server** — `scoringService.moodScore()` (`scoringService.ts:89`): fungsi
   switch atas `ctx.mood`, memulangkan 0..1, didarab `w.mood = 1.0`. Dipakai
   dalam spin/preview sebenar.
2. **Client** — `mood_formula.dart` `kMoodFormulas` + `applyMoodRanking()`:
   config **statik tempatan**, menyusun semula senarai `PlaceSummary` nearby
   di klien (Home grid). Guna medan `PlaceSummary` sahaja.

ID mood **selaras** antara klien & server (`moodLapar`, `moodJimat`, `moodPedas`,
`moodSurprise`, `moodCafe`, `moodHujan`, `moodSupper`, `moodHighRating`,
`moodNearby`, `moodHealthy`) — TETAPI **logik skor berbeza** (contoh: server
`moodPedas` guna senarai `SPICY_CUISINES`; client guna `boostTags` berlainan).
Lihat matriks penuh di **Appendix C**.

```mermaid
flowchart LR
  CHIP[Home mood chip tap] --> SEL[context.updateSelectedMood]
  SEL --> MP[selectedMoodProvider sync]
  SEL --> LOG[event mood_selected]
  MP --> NP[nearbyPlacesProvider re-fetch + applyMoodRanking client]
  MP --> HS[homeSuggestionProvider re-fetch getSuggestions preview]
  HS --> GS[server moodScore]
```

## 14. Home AI Pick

**Fail/provider:** `lib/features/suggestions/suggestion_repository.dart`
(`homeSuggestionProvider`, `FutureProvider.autoDispose<HomeSuggestion>`).
**Laluan:** panggil `getSuggestions(payload, mode='preview')`.
`mode=preview` → **tiada kuota, tiada tulisan sesi/suggestion** (fakta:
`getSuggestions.ts:209`).

```mermaid
flowchart TD
  W[watch context: mood/radius/budget/diet/lokasi bundar] --> Q{firebaseReady?}
  Q -- tidak --> S1[dummy.heroPick source=demo_preview isSample]
  Q -- ya --> CF[getSuggestions mode=preview]
  CF -- null --> S2[dummy sample berlabel]
  CF -- place null --> E[HomeSuggestion isEmpty -> _aiPickEmpty]
  CF -- ok --> R[HeroPickCard + alternatives]
  R --> OPEN[tap -> beginFromPreview -> Suggestion Screen]
```

Kebergantungan sempit (mood, radius, budget, diet,
halal, spicy, dietGoal, favoriteCuisines, allergies, lokasi bundar) supaya tidak
over-fetch. **Fallback:** bila `firebaseReady==false` atau CF null →
`dummy.heroPick()` ditanda `source='demo_preview'`, `isSample=true`. Empty →
`HomeSuggestion(isEmpty:true)` → `_aiPickEmpty` (tawar besarkan radius).
**Status:** IMPLEMENTED & ACTIVE.

## 15. Spin

```mermaid
flowchart TD
  T[Spin tekan] --> LOC[locationService.getPosition -> updateLocation]
  LOC --> PL[buildSuggestionRequestBase + mood/lang/lat/lng]
  PL --> CF[cloudSuggestionService.getSuggestions mode=spin]
  CF -- remote ok --> PW{paywallRequired?}
  PW -- ya --> BLK[SpinOutcome.blocked -> Paywall]
  PW -- tidak --> SET[simpan sessionId/suggestionId/remoteCandidates]
  SET --> CUR[currentSuggestionProvider = place]
  CF -- null --> FB[fallback tempatan: quota lokal + dummy offline_fallback]
  FB --> CUR
```

**Fail:** `lib/features/suggestions/spin_controller.dart`. **Laluan sebenar:**
1. `locationService.getPosition()` → `context.updateLocation`.
2. `buildSuggestionRequestBase()` → set `languageCode`, `selectedMood`, `lat/lng`.
3. `cloudSuggestionService.getSuggestions(payload, mode='spin')`.
4. Jika `remote != null`: `paywallRequired` → `SpinOutcome.blocked`; jika tidak,
   simpan `sessionId/suggestionId/remoteCandidates`, set `currentSuggestionProvider`.
5. **Fallback tempatan** (CF null): log `spin_started`, semak kuota tempatan
   (`usageRepository`), pilih dummy (`_pickCandidate`), tanda `offline_fallback`.

**Nota jujur (fakta):** komen kelas kata "Milestone 2 client-side dummy" —
tetapi kod sebenar **mengutamakan CF**; dummy hanya fallback. `_pickCandidate`
guna `_remoteCandidates` bila remote (calon Google), atau `DummySuggestionService`
bila offline (dicop `offline_fallback` supaya AI Brain tak belajar sebagai live).

## 16. getSuggestions Client Contract

**Fail:** `lib/core/services/cloud_suggestion_service.dart`. Region
`AppConstants.functionsRegion` (`asia-southeast1`). Timeout 15s. Payload
dibersihkan JSON (`sanitizeCallablePayload` — menukar `Timestamp`/`DateTime` →
ISO string; ini **fix blocker 16.1** yang dulu menyebabkan semua spin jatuh
senyap ke fallback).

**Dart-style interface (dihantar):**
```dart
call('getSuggestions', {
  ...buildSuggestionRequestBase(), // ~26 medan (kebanyakan diabaikan server)
  'mode': 'spin' | 'preview',
});
// Respons -> CloudSpinResult{ paywallRequired, place, sessionId,
//   suggestionId, spinUsed, spinLimit, candidates[], source }
// isSample := source in {mock_fallback, demo_preview}
```

## 17. getSuggestions Backend Contract

**Fail:** `functions/src/callable/getSuggestions.ts`. `onCall`, secret
`GOOGLE_MAPS_API_KEY`. **Auth wajib** (`unauthenticated` jika tiada uid).
App Check: tidak dikuatkuasa dalam kod.

**TypeScript-style interface (SEBENAR dibaca):**
```ts
interface GetSuggestionsInput {
  lat?: number; lng?: number;
  radius?: number; radiusMeters?: number;   // meter
  mood?: string; selectedMood?: string;
  languageCode?: string;                     // default "ms"
  mode?: "spin" | "preview";                 // lain -> "spin"
}
// Medan profil TIDAK diterima di sini — dihidrat server dari Firestore.

type GetSuggestionsResult =
  | { status:"PAYWALL_REQUIRED"; requiredPlan:"plus"; featureId:"unlimited_spin";
      currentUsage:number; limit:number; spinUsed:number; spinLimit:number }
  | { status:"OK"; mode:"preview"; source; selectedMood; radiusMeters;
      primary:PlaceCandidate; alternatives:PlaceCandidate[]; candidates; algorithmVersion }
  | { status:"OK"; mode:"spin"; source; selectedMood; radiusMeters;
      sessionId; suggestionId; primary; alternatives; candidates;
      spinUsed; spinLimit; algorithmVersion };
```

**Aliran:** plan dari `users/{uid}.plan` (JANGAN percaya klien) → jika `spin`:
`reserveSpin` (transaction, Seksyen 45) → hidrat `user_profiles`+`meals(5)`+
`user_brain_profiles`+`fitness_profiles` → `searchNearby` (atau `DUMMY_PLACES`)
→ `scoreAndRank` → potong 5 → jika `preview` pulang; jika `spin` tulis
`suggestion_sessions` + `users/{uid}/suggestions` + event `suggestion_shown`.
`algorithmVersion` ∈ {`places_v1`, `dummy_server_v1`}. **Ralat:** `not-found`
"Tiada calon tersedia" bila tiada primary.

**Deploy:** `index.ts:7` mengeksport `getSuggestions`. Status deploy sebenar
**tidak dapat disahkan dari sumber** (UNCERTAIN, REQUIRES LIVE VERIFICATION).

## 18. Candidate Retrieval

**Sumber calon (keutamaan):** Google Places (`searchNearby`) → jika kosong/gagal
→ `DUMMY_PLACES` (10 tempat statik, `functions/src/data/dummyPlaces.ts`).
`maxResultCount: 20`, `rankPreference: POPULARITY`, `includedTypes:["restaurant"]`,
`locationRestriction.circle` (lat/lng + radius meter). Tiada pagination
(satu panggilan sahaja). Dedup: tapis `id === ""`.

## 19. Google Places Integration

**Fail:** `functions/src/services/placesService.ts`. **Endpoint:**
`https://places.googleapis.com/v1/places:searchNearby` (Places API **New**).
**FieldMask** (kos-terkawal): id, displayName, rating, userRatingCount,
priceLevel, location, regularOpeningHours, shortFormattedAddress,
primaryTypeDisplayName, types, googleMapsUri, photos.
**Peta harga:** `PRICE_LEVEL_*` → 1..4. **Foto:** `resolvePhotoUrl` (skipHttpRedirect)
diselesaikan **sekali** semasa isi cache (~20 panggilan/minggu/kawasan).
**Open-now:** dikira semula setiap permintaan dari `regularOpeningHours` guna
`isOpenNow()` — **tiada panggilan API tambahan**. Haversine untuk jarak.

**Risiko kos (Seksyen 54):** setiap **cache miss** = 1 searchNearby + N photo
resolves. Cache hit = 0 panggilan. `place_details` ditulis batch per calon.

## 20. Cache and Place Details

| Koleksi | Kunci | TTL | Isi |
|---|---|---|---|
| `places_cache/{id}` | `v2_{lat.3}_{lng.3}_{radiusM}` | 7 hari | center, radiusMeters, expiresAt, places[] (dengan openingPeriods) |
| `place_details/{placeId}` | placeId | merge (lastFetchedAt) | displayName, rating, userRatingCount, priceLevel, keywords[cuisine], photoUrl |

**Stale handling:** jika `expiresAt <= now` → refetch. **Cache key v2** sengaja
menggantikan v1 (tanpa foto) supaya cache lama luput. `place_details` juga
menyimpan skor komuniti (Seksyen — dibaca oleh `placeCommunityProvider`).

## 21. Hard Filters and Safety Rules

**Hard filter SEBENAR (buang calon) hanya dua** (`scoringService.ts:151`):
`p.isOpen === true` DAN `!exclude.has(p.placeId)`. Radius **bukan** hard filter
buang — ia komponen skor `distance = max(0, 1 - distanceKm/radiusKm)` (boleh 0
tapi calon kekal). Alahan/halal/diet = **penalti `safetyAdj`**, bukan pembuangan.

**Isyarat keselamatan (best-effort, BUKAN jaminan):**
- **Alahan** (`ALLERGY_CONFLICT`): jika padanan → `safetyAdj -= 1.2` +
  `negativeSignal: possible_allergy_conflict`; jika ada alahan tapi tiada padanan
  → `negativeSignal: allergy_data_unknown` (TIDAK dakwa selamat).
  **⚠️ CRITICAL (Seksyen 57):** kunci map = `seafood, kacang, telur, susu, gluten`
  (Melayu/legasi). ID kanonikal taxonomy = `dairy, peanuts, eggs, fish, shrimp,
  crab…` (Inggeris). Hanya `gluten` bertindih → untuk alahan kanonikal moden,
  cabang konflik **tidak mencetus**; sistem sentiasa emit `allergy_data_unknown`.
- **Halal** (`ctx.halalPreference`): `HALAL_NEGATIVE` (pork, babi, bak kut…) →
  `-0.8` + `possible_non_halal`; `HALAL_POSITIVE` (malay, mamak, muslim…) →
  `+0.2` + reason `halalFriendly`.
- **Diet vegetarian/vegan:** `VEG_POSITIVE +0.3`; `MEAT_HEAVY -0.6`.

## 22. Restaurant Scoring Engine

**Fail:** `functions/src/services/scoringService.ts`, fungsi `scoreAndRank`
(baris 123–249). Model: `finalScore = Σ(komponen × berat) + safetyAdj −
historyPenalty`, kemudian **dinormalkan** `score/maxTotal`.

```mermaid
flowchart TD
  IN[candidates] --> F{isOpen && not excluded?}
  F -- tidak --> DROP[buang]
  F -- ya --> C[kira komponen]
  C --> BUD[budget]
  C --> DIST[distance x wantsCloser?1.4]
  C --> RAT[rating x confidence]
  C --> VAR[variety]
  C --> MOOD[moodScore]
  C --> UP[userPref]
  C --> GOAL[goalScore Pro]
  C --> SAFE[safetyAdj alahan/halal/diet/spicy/top/avoided/fit]
  BUD & DIST & RAT & VAR & MOOD & UP & GOAL --> SUM[total]
  SAFE --> SUM
  SUM --> HP[- historyPenalty]
  HP --> NORM[score = total / maxTotal]
  NORM --> SORT[sort desc]
  SORT --> MS[matchScore = clamp 40..99 round score*100]
```

**Pelarasan food-memory (fakta, `scoringService.ts:137-148`):**
`commonRejectReasons` mengandungi "far/jauh" → `distanceWeight ×= 1.4`;
"pricey/mahal/expensive" → `budgetWeight ×= 1.4`.

## 23. Formula Catalogue

Semua dari `scoringService.ts` melainkan dinyatakan. Berat dari
`constants.ts DEFAULT_WEIGHTS` (Appendix B).

| Komponen | Formula (seperti kod) | Julat | Berat | Nota |
|---|---|---|---|---|
| budget | `priceLevel<=allowedPrice ? 1 : max(0,1-0.45*(priceLevel-allowedPrice))` | 0..1 | `1.0` (×1.4 jika wantsCheaper) | `allowedPriceLevel`: ≤15→1, ≤30→2, ≤60→3, else 4; null→2 |
| distance | `max(0, 1 - distanceKm/radiusKm)` | 0..1 | `1.0` (×1.4 jika wantsCloser) | radiusKm default 5 |
| rating | `(rating/5) * min(1, log10(count+1)/3)` | 0..1 | `0.8` | keyakinan review; ~1000 review→penuh |
| variety | `lastCuisines termasuk cuisine ? 0.3 : 1` | {0.3,1} | `0.6` | lastCuisines dari 5 meal terakhir |
| mood | `moodScore(place, mood)` | 0..1 | `1.0` | switch 10 mood (Appendix C) |
| userPreference | `favorites termasuk cuisine ? 1 : 0.5` | {0.5,1} | `1.2` | favoriteCuisines profil |
| goal | `goalScore(place, dietGoal)` | 0.15..1 | **`0.9` hardcoded** (0 jika tiada dietGoal) | sihat/jimat/seimbang; Pro sahaja |
| safetyAdj | jumlah pelarasan (lihat S21) | −1.2..+~+0.85 | tambah terus (tak dinormal) | alahan/halal/diet/spicy/top/avoided/fit |
| historyPenalty | `recentPlaceIds termasuk placeId ? 0.5 : 0` | {0,0.5} | tolak terus | 5 meal terakhir |
| goalScore(sihat) | `HEALTHY_CUISINES padan ? 1 : 0.35` | — | — | vegetarian/vegan/salad/healthy/juice/poke/grill |
| goalScore(jimat) | `priceLevel<=1?1: ==2?0.5:0.15` | — | — | — |
| topCuisines (brain) | `padan ? +0.15` | — | — | dari user_brain_profiles |
| avoidedCuisines | `padan ? −0.3` | — | — | dari brain |
| fitGoal | `fat/healthy/cut/lose & HEALTHY_CUISINES ? +0.15` | — | — | fitness_profiles.mainGoal |
| **normalisasi** | `score = total / maxTotal` | — | — | maxTotal = jumlah berat aktif |
| **matchScore** | `min(99, max(40, round(score*100)))` | 40..99 | — | **lantai 40** — tiada padanan rendah dipapar |

**⚠️ Ketakkonsistenan didokumentasi (bukan dibetulkan):**
- Berat `diet:1.0`, `weather:0.4`, `placePerformance:0.8` **ditakrif tetapi
  tidak dirujuk** dalam `scoreAndRank`.
- `goalWeight` (0.9) hardcoded dalam fungsi, bukan dari `DEFAULT_WEIGHTS`.
- `safetyAdj` ditambah **sebelum** normalisasi tetapi **tidak** dimasukkan ke
  `maxTotal`, jadi ia boleh menolak skor di bawah 0 (dikepit oleh lantai 40).
- **Client `mood_formula.dart`** ada set berat berasingan (`MoodWeights`) dan
  **meal_plan_service.dart** menggunakan skala mata mentah berbeza (±40) — tiga
  skala tidak seragam.

## 24. Ranking and Tie-Breaking

`scored.sort((a,b) => b.score - a.score)` (menurun). **Tiada tie-breaker
eksplisit** — susunan kekal (stable sort JS untuk skor sama). `candidates =
ranked.slice(0,5)`; `primary = candidates[0]`; `alternatives = candidates.slice(1)`.

## 25. Diversity and Repeat Control

- **variety** (0.3 vs 1): penalti jika cuisine sama dengan 5 meal terakhir.
- **historyPenalty** (−0.5): jika placeId dalam 5 meal terakhir.
- **avoidedCuisines** (−0.3): dari brain.
- **Client reject-chain** (`SpinController._pickCandidate`): tapis
  `_rejectedPlaceIds` + `_shownPlaceIds` sebelum ambil calon seterusnya.
- **Exploration:** `explorationLevel` dikira dalam brain (Seksyen 37) tetapi
  **tidak digunakan** dalam `scoreAndRank` — STORED, NOT CONSUMED.

## 26. Match Score and Match Reasons

**Match reasons (kunci l10n, dijana semasa skor):** `withinBudget`,
`nearLocation`, `highRating`, `fitsMood`, `halalFriendly`. Dipotong 4
(`reasons.slice(0,4)` → `matchReasonKeys`). Client `mood_formula.moodReasonKeys`
menjana set sebab **berasingan** untuk laluan tempatan.

## 27. Negative Signals and Warnings

Ditulis ke `PlaceCandidate.negativeSignals`: `possible_allergy_conflict`,
`allergy_data_unknown`, `possible_non_halal`, `price_unknown`. Dipapar sebagai
amaran jujur; **Meal Plan** memetakannya ke kunci amaran
(`meal_plan_service.dart:283`: `maybeAllergyConflict`, `allergyDataUnknown`,
`halalStatusUnknown`, `priceUnknown`).

## 28. Suggestion Response Model

**Server → klien:** `PlaceCandidate` (`functions/src/types/place.ts`) ↔
`PlaceSummary` (`lib/models/place_summary.dart`). Medan: placeId, name, cuisine,
emoji, rating, userRatingCount, priceLevel, distanceKm, isOpen, address,
matchScore, matchReasonKeys, negativeSignals, priceEstimate, photoUrl,
openingPeriods (server sahaja), `source` (klien: label sample/live).
`PlaceSummary.isSample := source ∈ {mock_fallback, demo_preview, offline_fallback}`.

## 29. Suggestion Session Lifecycle

```mermaid
stateDiagram-v2
  [*] --> Created: getSuggestions(spin) tulis suggestion_sessions
  Created --> Shown: suggestions/{id} status=shown + event
  Shown --> Rejected: submitFeedback reject -> rejectedPlaceIds arrayUnion
  Rejected --> Shown: calon seterusnya (client _recordShown)
  Shown --> Accepted: submitFeedback accept -> acceptedPlaceId + finalAction + endedAt
  Accepted --> [*]
```

**Dokumen `suggestion_sessions/{id}`:** userId, startedAt, lat, lng, radius,
mood, timeSlot, candidatePlaceIds[], shownPlaceIds[], rejectedPlaceIds[],
acceptedPlaceId, finalAction, source, algorithmVersion, endedAt.
**Preview:** TIADA sesi dicipta. **Tiada expiry/resume/restart** logik —
`_sessionId` dibersihkan kepada null selepas accept; refresh app hilang sesi RAM.

## 30. Suggestion Card

**Fail:** `lib/features/suggestions/suggestion_screen.dart`. Memanggil
`beginFromPlace`/`beginFromSpin`/`beginFromPreview` (Seksyen 32–34) atas
`SuggestionActionController`. Butang: Accept (`.accept()` / `.logSampleManually()`
untuk sample), Reject-reason (`.rejectWithReason(id)`), View detail
(`context.push('/restaurant/{id}')`), Open Map (`openPlaceInMaps`).

## 31. Restaurant Detail

**Fail:** `lib/features/restaurant/restaurant_detail_screen.dart`.
**Open Map:** `openPlaceInMaps(ref, place)` (`lib/core/utils/place_actions.dart:59`)
→ log event `open_map` (klien terus ke `events`, **bukan** submitFeedback) →
`launchUrl` Google Maps (`query_place_id` untuk tempat sebenar; carian nama untuk
dummy). Juga Save/kegemaran (`isFavoriteProvider`), skor komuniti
(`placeCommunityProvider` dari `place_details`), ulasan (`placeReviewsProvider`).

## 32. Accept Flow

```mermaid
flowchart TD
  A[Accept tekan] --> B{origin?}
  B -- spin --> C[SpinController.accept]
  C --> D[submitFeedback accept -> server: meal + status + event]
  D -- gagal --> E[fallback: meal lokal + event lokal]
  B -- preview/nearby --> F[submitFeedback accept + metadata origin]
  F -- gagal --> G[_addLocalMeal preview_accept]
  B -- sample --> H[BLOK: guna logSampleManually]
  C & F --> I[userBrainService.recalculate throttled]
```

**Fakta:** `submitFeedback` (`accept`) server-side mencipta
`users/{uid}/meals`, mengemas kini `suggestions/{id}.status=accepted`, mengemas
`suggestion_sessions.finalAction=accept`, log `suggestion_accept` + `meal_logged`.
**Auto-post feed DIBUANG** (privasi — `submitFeedback.ts:153`). Sample **tidak
boleh** accept sebenar (`SuggestionActionController.accept:211`).

## 33. Reject Flow

**Reject reasons kanonikal (dari brain/skip handling):** `too_far`,
`too_expensive`, `recently_ate`, `other` (lihat `recalculateUserBrain.ts:145`).
**Kesan:**
- **Spin sebenar:** `submitFeedback reject` → `suggestions.status=rejected` +
  `sessions.rejectedPlaceIds.arrayUnion` + event `suggestion_reject{reason}` →
  calon seterusnya dari `_remoteCandidates`.
- **Preview/nearby:** **BUKAN reject sebenar** — dilog sebagai
  `suggestion_skipped` (kerana tiada `suggestionId` server), alternatif tempatan
  sahaja (`SuggestionActionController.rejectWithReason:338`).
- **Food Memory:** reject sebenar → `recalculate()`; brain mengira
  `commonRejectReasons`, `tooFarRejects`, `tooExpensiveRejects`, `recentlyAteRejects`
  → melaraskan `preferredDistanceKm`/`preferredPriceLevel` + berat skor
  seterusnya (`wantsCloser`/`wantsCheaper`).

## 34. Skip and Next Flow

`_nextLocalAlternative` (`suggestion_action_controller.dart:381`): cari alternatif
belum-reject & belum-shown; jika habis benarkan ulang belum-reject; jika null →
`noMore=true` + event `no_more_suggestions`. **Preview/nearby sahaja** — spin
menggunakan reject-chain server.

## 35. Meal Logging and History

**Koleksi:** `users/{uid}/meals/{mealId}`. **Dua penulis:**
1. **Server** (`submitFeedback` accept): source `suggestion`.
2. **Klien** (`spin_controller`/`suggestion_action_controller` fallback):
   `mealRepository.addMeal`; source `preview_accept`/`sample_manual_log`.

Medan: placeId, placeNameSnapshot, cuisineTags[]/cuisine, emoji, timeSlot,
mealTime (ISO), source, matchScore, priceLevel, priceEstimate, satisfactionRating
(dari rating prompt), wouldRepeat. **History:** `mealsProvider` (stream).
**Home rating prompt:** meal <24 jam tanpa rating → kad "Macam mana makan tadi?".

## 36. Food Memory

**Ditulis oleh:** `recalculateUserBrain` (callable) → `user_brain_profiles/{uid}`.
**Dibaca oleh:** context hydrate (paparan) + `getSuggestions` (skor: topCuisines,
avoidedCuisines, commonRejectReasons). **Cetus:** `UserBrainService.recalculate`
(throttle 3 minit, fire-and-forget) dari Home initState, profil berubah, accept,
reject.

**Medan brain (Appendix E):** topCuisines{map}, avoidedCuisines{map},
preferredPriceLevel, preferredDistanceKm, preferredTimeSlots{map},
healthyPreference, heavyFoodFrequency, repeatTolerance, explorationLevel,
acceptRate, rejectRate, skipRate, commonRejectReasons{map}, skipReasons{map},
recentAccepted/Rejected/SkippedPlaceIds[], recentCuisineTags[], recentMoodTags[],
confidence{overall,cuisine,distance,budget,timeSlot}, summary{}, privacy.

| Medan brain | Dikira dari | Dipakai getSuggestions? |
|---|---|---|
| topCuisines | meal cuisines + accepts + favorit (baseline) | **Ya** (+0.15) |
| avoidedCuisines | wouldRepeat=false | **Ya** (−0.3) |
| commonRejectReasons | reject reasons | **Ya** (laras berat) |
| preferredDistanceKm | purata accept/open + too_far | Tidak (disimpan) |
| preferredPriceLevel | median priceLevel + too_expensive | Tidak (disimpan) |
| repeatTolerance/explorationLevel | tabiat ulang/kepelbagaian | Tidak (Meal Plan guna) |
| healthyPreference/heavyFoodFrequency | tag meal | Tidak (Meal Plan guna) |
| acceptRate/rejectRate/skipRate | events | Tidak (paparan) |

## 37. AI Brain

**Dua komponen:**
1. **Per-pengguna** — `recalculateUserBrain` (Seksyen 36). Tapis sample/mock
   (`isRealEvent`), tetingkap events 30 hari / meals 60 hari, `smooth()`
   (EMA), `confidenceFrom(signals)=1-e^(-signals/22)`. Jika 0 isyarat sebenar →
   tulis ringan (`insufficientData`), **tidak** cipta data palsu (cold-start selamat).
2. **Global harian** — `updateBrainMetrics` (scheduled 03:00 Asia/Kuala_Lumpur)
   → `brain_metrics/{yyyyMMdd}`: acceptRateGlobal, totalShown/Accepts/Rejects,
   acceptRateByTimeSlot, topRejectionReasons. **Agregat sahaja — tidak
   digunakan** oleh `getSuggestions`.

```mermaid
flowchart LR
  EV[events 30d + meals 60d] --> FILT[isRealEvent tapis sample/mock]
  FILT --> CALC[kira cuisine/price/distance/reject/exploration]
  CALC --> SMOOTH[smooth EMA vs brain lama]
  SMOOTH --> CONF[confidenceFrom signals]
  CONF --> WRITE[user_brain_profiles merge]
  SCHED[scheduled 03:00] --> AGG[events 24h -> brain_metrics]
```

## 38. Events and Analytics

**Koleksi:** `events/{id}` (append-only, Seksyen 53). **Penulis:** klien
(`EventRepository`/`EventLogger`) + server (`eventService.logEvent`).
**Skema (v1):** schemaVersion, userId, eventType, placeId, placeNameSnapshot,
suggestionId, sessionId, mood, languageCode, plan, source (backend/client),
sourceScreen, sourceMode, resultSource, isSample, isPreview, radiusMeters,
matchScore, deviceType, timeSlot, metadata, timestamp. Nama event kanonik:
`lib/core/events/event_types.dart` (snake_case, Appendix F). **Kegagalan log
tidak menjatuhkan aliran utama** (try/catch di kedua-dua pihak).

## 39. Algorithm Config and Versioning

**⚠️ CONFIGURED BUT NOT CONSUMED.** `algo_configs/default_v1` boleh diseed
(`seedDefaultAlgoConfig` — dev sahaja, menulis `weights`, `isActive`,
`algorithmVersion`). **TETAPI `scoreAndRank` menggunakan `DEFAULT_WEIGHTS`
hardcoded** dari `constants.ts` — ia **tidak pernah membaca** `algo_configs`.
`algorithmVersion` yang direkod ialah string tetap (`places_v1`/`dummy_server_v1`),
bukan dari config. **A/B testing / bucketing: NOT FOUND.** Rules: `algo_configs`
read=signedIn, write=false (server sahaja).

## 40. Meal Plan

**Fail:** `lib/features/pro/meal_plan_service.dart` + `meal_plan_screen.dart`.
**Sumber data:** senarai calon **nearby** (bukan getSuggestions terus) +
`MakanManaUserContext`. **Enjin:** `buildMealPlan` — penjana **deterministik
client-side** (seed), skor `_scorePlace` (skala mata ±40, guna `p.matchScore`
sebagai asas kemudian melaras). Slot: breakfast/lunch/dinner × 3 hari. Bila tiada
calon sesuai → `_mealIdea` (idea, bukan restoran palsu). Amaran jujur dari
`negativeSignals`. **Gating:** Pro penuh; Free/Plus preview terkunci.
**Klasifikasi:** IMPLEMENTED & ACTIVE, tetapi **enjin skor ke-3 berasingan**
(bukan enjin cadangan sebenar). Tidak LLM, tidak template Firestore.

```mermaid
flowchart LR
  NB[nearby candidates + context] --> BMP[buildMealPlan client deterministik]
  BMP --> SC[_scorePlace skala mata sendiri]
  SC --> SLOT[3 hari x breakfast/lunch/dinner]
  SLOT --> IDEA{calon sesuai?}
  IDEA -- tidak --> MI[_mealIdea idea bukan restoran]
  IDEA -- ya --> ITEM[_placeItem + reasons + cautions]
  MEALS[users/uid/meals 7d] --> GWR[getWeeklyReport Pro]
  GWR --> COACH[AI Food Coach tips berperaturan]
  BMP -. TIDAK panggil .-> GS[getSuggestions]
  GWR -. TIDAK panggil .-> GS
```

## 41. AI Food Coach

**Sebahagian `getWeeklyReport`** (`functions/src/callable/getWeeklyReport.ts`).
Tips **berperaturan** (rule-based) dijana dari corak meal 7-hari sebenar (variety,
healthyPct, estSpend, supper count, avgSatisfaction, ratedCount, dietGoal null).
**Bukan LLM.** Pro sahaja (server enforce `PRO_REQUIRED`). Dipapar melalui
provider Pro. Events: `ai_food_coach_viewed`, `ai_food_coach_tip_viewed`.

## 42. Weekly Report

**Callable `getWeeklyReport`** (Pro). Analisis meal 7-hari:
totalMeals, estSpend (`SPEND_BY_LEVEL`), topCuisines, favoritePlace,
avgSatisfaction, healthyPct (guna `HEALTHY_CUISINES` dikongsi scoringService),
variety, slotCount, dietGoal, tips[]. Restoran datang dari `meals` sebenar
pengguna. **Tiada** panggilan getSuggestions. Server enforce Pro.

## 43. Fit Goal and Sport Mood Integration

| Isyarat | Simpan | Hidrat | getSuggestions | Meal Plan | Weekly | Kesan sebenar |
|---|---|---|---|---|---|---|
| `fitGoal` (fitness_profiles.mainGoal) | ya | ya | **Ya** (+0.15 jika fat/healthy/cut/lose & HEALTHY_CUISINES) | ya (wantsHealthy) | tidak | Nipis tapi wujud |
| `sportMood` (sport_preferences) | ya | ya | **Tidak dibaca** | tidak | tidak | **STORED, NOT USED** |
| calorie/protein/macro targets | ya (fitness) | ya (context) | tidak | tidak | tidak | Paparan sahaja |
| trainingDay | context default false | tidak dihidrat | tidak | tidak | tidak | Tidak berfungsi |

**Fakta:** `getSuggestions.ts:194` membaca `fitness.mainGoal` → `ctx.fitGoal`.
Sport Mood dihantar/disimpan (`writeSportMood` → `sport_preferences`) tetapi
**tiada kod backend membacanya**. Ujian: `sport_mood_*_test.dart` (40 ujian —
localization/tap/viewport, **bukan** kesan cadangan).

## 44. Budget and Meal Wallet Signals

- **Budget profil** (`user_profiles.budgetMax`): **DIPAKAI** — `allowedPriceLevel`
  + komponen budget dalam skor.
- **budget_profiles** (dailyBudget/weeklyBudget/averageMealSpend): **dihidrat ke
  context** tetapi **tidak masuk `getSuggestions`** — STORED, NOT USED dalam skor.
- **Meal Wallet** (`meal_expenses`, `meal_items`): **tiada kesan** pada cadangan
  (di luar skop makanan; hanya Tong-Tong/bajet). CLIENT-ONLY relatif enjin.

## 45. Free, Plus and Pro Gating

```mermaid
flowchart TD
  A[Feature request] --> B{Entitlement.canUseFeature}
  B -- full --> C[Guna]
  B -- previewable --> D[Teaser sheet -> Paywall]
  B -- locked --> E[Paywall]
  F[Spin] --> G{server reserveSpin}
  G -- allowed --> H[Cadangan]
  G -- blok --> I[PAYWALL_REQUIRED plus]
```

**Server-enforced (dipercayai):** spin quota (`reserveSpin`), Weekly Report Pro
(`PRO_REQUIRED`), Diet Goal Pro (getSuggestions hanya guna `dietGoal` jika
`plan==='pro'`). Plan dari `users/{uid}.plan` — **klien tidak dipercayai**.
**Client-enforced sahaja (UI):** mood Plus/Pro chips, Meal Plan/Food Coach
preview, spin theme, favorites. `Entitlement` (`lib/core/entitlement/entitlement.dart`)
= gating berpusat: `_featureRequired`, `_previewable`, `_moodPlus/_moodPro`.
Matriks penuh: **Appendix G**.

**Risiko:** kebanyakan ciri Pro digate **client sahaja** — nilai sebenar Pro
(Meal Plan, Food Coach paparan) boleh dilihat jika klien dipintas, tetapi tiada
kebocoran data sensitif kerana enjin sebenar (Weekly Report, unlimited spin,
Diet Goal skor) dikuatkuasa server.

## 46. Loading, Empty and Error States

| Skrin | Loading | Empty | Error | Retry |
|---|---|---|---|---|
| Home AI Pick | `_aiPickLoading` | `_aiPickEmpty` (besarkan radius/ubah mood) | `_aiPickError` | `invalidate(homeSuggestionProvider)` |
| Nearby grid | dummy semasa await | `_nearbyEmptyState` | — (fallback dummy) | `invalidate(nearbyPlacesProvider)` |
| Suggestion (next) | processing flag | `noMore=true` | debugPrint + processing=false | — |
| Meal Plan | `_LoadingState` | `_EmptyState` (spin) | `_ErrorState` | seed++ |

**Nota jujur:** fallback sample **jujur berlabel** (`_sampleBanner`,
`isSample`). Bila CF gagal, Home tunjuk sampel + banner, bukan hasil palsu
"live". Nearby grid tiada keadaan ralat eksplisit (fallback senyap ke dummy).

## 47. Localization and Canonical IDs

l10n 4 bahasa (ms/en/zh/ta), ujian pariti kunci menguatkuasakan set sama +
nilai≠nama-kunci + tiada CJK bocor ke en. Match reasons & mood labels = kunci
l10n. **ID kanonikal:** mood (`moodX`), taxonomy (English stabil), reject reasons
(`too_far` dll), time slots. zh/ta taxonomy = "Pending native review".

## 48. Firestore Data Dictionary

**Dalam-skop makanan** (rujuk `firestore.rules` untuk penguatkuasa):

| Path | Tujuan | Penulis | Pembaca | Rules |
|---|---|---|---|---|
| `users/{uid}` | plan, role, language, identiti | klien (medan tak-terlindung) + server (plan) | owner | update: owner & protectedFieldsUnchanged |
| `user_profiles/{uid}` | diet/halal/allergies/budget/cuisine/radius/dietGoal | owner klien | owner + server | read/write owner |
| `user_brain_profiles/{uid}` | Food Memory | **server sahaja** | owner | write:false |
| `users/{uid}/meals/{id}` | sejarah makan | owner + server | owner | read/write owner |
| `users/{uid}/suggestions/{id}` | rekod cadangan | owner + server | owner | read/write owner |
| `suggestion_sessions/{id}` | sesi spin | pencipta + server | pencipta | create/read/update by userId |
| `events/{id}` | telemetri AI Brain | signedIn (userId==auth) | **tiada** (read:false) | append-only |
| `daily_usage/{uid}_{yyyyMMdd}` | kuota spin | owner (ID-terikat) | owner | ID mesti padan uid |
| `places_cache/{id}` | cache tempat 7d | **server** | signedIn | write:false |
| `place_details/{placeId}` | butiran + skor komuniti | **server** | signedIn | write:false |
| `brain_metrics/{date}` | agregat global | **server** | **tiada** | read/write:false |
| `algo_configs/{id}` | berat (tak dipakai) | **server** | signedIn | write:false |
| `fitness_profiles/{uid}` | fit goal/target | owner | owner + server | read/write owner |
| `sport_preferences/{uid}` | sport mood (tak dipakai skor) | owner | owner | read/write owner |
| `budget_profiles/{uid}` | bajet (tak dipakai skor) | owner | owner | read/write owner |
| `weekly_reports/{uid}_{yyyyMMdd}` | (rules ada; getWeeklyReport pulang terus) | owner (ID-terikat) | owner | ID-terikat |

**Peta perhubungan:**
```mermaid
erDiagram
  users ||--o| user_profiles : "uid"
  users ||--o| user_brain_profiles : "uid"
  users ||--o{ meals : "subcollection"
  users ||--o{ suggestions : "subcollection"
  users ||--o{ suggestion_sessions : "userId"
  users ||--o{ events : "userId"
  users ||--o| fitness_profiles : "uid"
  places_cache ||--o{ place_details : "placeId"
  suggestions }o--|| suggestion_sessions : "sessionId"
  meals }o--|| place_details : "placeId"
```

## 49. Cloud Function Inventory (dalam-skop makanan)

| Fungsi | Jenis | Fail | Tujuan | Deploy (index.ts) |
|---|---|---|---|---|
| `getSuggestions` | callable | callable/getSuggestions.ts | Spin/preview cadangan | eksport ✓ |
| `getNearbyPlaces` | callable | callable/getNearbyPlaces.ts | Home nearby grid | eksport ✓ |
| `submitFeedback` | callable | callable/submitFeedback.ts | accept/reject/view/open | eksport ✓ |
| `recalculateUserBrain` | callable | callable/recalculateUserBrain.ts | Food Memory per-user | eksport ✓ |
| `updateBrainMetrics` | scheduled 03:00 | scheduled/updateBrainMetrics.ts | agregat global | eksport ✓ |
| `getWeeklyReport` | callable | callable/getWeeklyReport.ts | Weekly Report/Coach (Pro) | eksport ✓ |
| `seedDefaultAlgoConfig` | callable (dev) | callable/seedDefaultAlgoConfig.ts | seed algo_configs | eksport ✓ |
| `scanCalories` | callable | callable/scanCalories.ts | (Pro, luar teras) | eksport ✓ |
| `updateProfile`/`updateFoodProfile` | callable | callable/*.ts | tulis profil server | eksport ✓ |
| `lunchReminder`/`dinnerReminder` | scheduled | scheduled/mealReminders.ts | push peringatan | eksport ✓ |

**Region global:** `setGlobalOptions({region:'asia-southeast1', maxInstances:10})`.
**Status deploy sebenar: UNCERTAIN** (perlu `firebase functions:list`).

## 50. Provider and Repository Inventory (teras)

| Provider | Jenis | Fail | Peranan |
|---|---|---|---|
| `makanManaUserContextProvider` | StateNotifier | providers/makanmana_user_context_provider.dart | Core Spine |
| `makanManaUserContextRepositoryProvider` | Provider | — | hydrate/write |
| `cloudSuggestionServiceProvider` | Provider | core/providers.dart | callable client |
| `homeSuggestionProvider` | FutureProvider.autoDispose | suggestions/suggestion_repository.dart | AI Pick preview |
| `nearbyPlacesProvider` | FutureProvider | core/providers.dart | nearby + mood re-rank |
| `spinControllerProvider` | Provider | — | orkestra spin |
| `suggestionActionControllerProvider` | StateNotifier | — | accept/reject/next |
| `currentSuggestionProvider` | StateProvider | — | cadangan semasa |
| `userBrainServiceProvider` | Provider | — | recalc throttle |
| `entitlementProvider` | Provider | — | gating |
| `userPlanProvider` | StreamProvider | — | plan dari users/{uid} |
| `dailyUsageProvider` | FutureProvider.autoDispose | — | penunjuk spin |
| `mealsProvider` | StreamProvider | — | History |
| `selectedMoodProvider` | StateProvider | — | mood (jambatan) |

**Nota duplikasi:** `selectedMoodProvider` (RAM) + `context.selectedMood`
disegerak melalui jambatan — dua tempat memegang mood (potensi drift, dikawal
oleh `_suppressMood`).

## 51. Route and Screen Inventory (teras)

| Route | Fail | Provider utama | Loading/Empty/Error |
|---|---|---|---|
| Home | features/home/home_screen.dart | homeSuggestion, nearbyPlaces, dailyUsage, meals | ✓/✓/✓ |
| Suggestion | features/suggestions/suggestion_screen.dart | suggestionActionController, currentSuggestion | processing/noMore/debug |
| Restaurant | features/restaurant/restaurant_detail_screen.dart | isFavorite, placeCommunity, placeReviews | maybeWhen |
| Meal Plan | features/pro/meal_plan_screen.dart | context, nearby | ✓/✓/✓ |
| Paywall | features/paywall/* | entitlement | — |
| Taste/Onboarding | features/onboarding, features/taste | context | render |

## 52. Test Inventory

**⚠️ Sifar ujian pada enjin cadangan.** Tiada `functions/test`. Tiada ujian untuk
`scoreAndRank`, `getSuggestions`, `moodScore`, `applyMoodRanking`, `buildMealPlan`,
`reserveSpin`.

| Fail ujian (client) | ~Bilangan | Membuktikan | TIDAK membuktikan |
|---|---|---|---|
| widget_test.dart | 35 | render spin/suggestion asas, budget, paywall/quota sentuhan | logik skor/getSuggestions |
| sport_mood_localization_test.dart | 26 | label sport mood 4 bahasa | kesan cadangan |
| social_profile_test.dart | 21 | (sosial — luar skop) | — |
| taste_taxonomy_test.dart | 17 | ID stabil + pariti label | penggunaan backend |
| typography_qa_test.dart | 15 | tipografi/skala | — |
| sport_mood_tap_flow_test.dart | 11 | tap flow sport mood | integrasi skor |
| fit_screens_viewport_test.dart | 11 | viewport fit | — |
| taste_pickers_test.dart | 9 | sheet alahan + cuisine picker + regresi crash | persistence backend |
| taste_profile_persistence_test.dart | 8 | round-trip profil | skor guna |
| onboarding_render_test.dart | 6 | render onboarding | logik simpan |
| taste_compat_legacy_test.dart | 3 | pemeta legasi↔kanonikal | end-to-end |
| sport_mood_viewport_test.dart | 3 | viewport | — |
| taste_profile_screen_test.dart | 2 | skrin profil | — |

**Matriks liputan (H=high risk missing):**
| Area | Unit | Widget | Integration | Backend | Rules |
|---|---|---|---|---|---|
| Scoring components | ❌ H | ❌ | ❌ | ❌ H | — |
| getSuggestions contract | ❌ H | — | ❌ | ❌ H | — |
| Mood formula | ❌ H | — | ❌ | ❌ | — |
| Candidate filter/rank | ❌ H | — | ❌ | ❌ | — |
| Spin quota | ❌ | partial | ❌ | ❌ H | — |
| Accept/Reject | ❌ | partial | ❌ | ❌ | — |
| Food Memory | ❌ H | — | ❌ | ❌ | — |
| Meal Plan | ❌ H | — | ❌ | — | — |
| Plan gating | ❌ | partial | ❌ | ❌ H | ❌ |
| Taste Profile | ✓ | ✓ | ❌ | ❌ | — |
| Localization | ✓ | ✓ | — | — | — |

## 53. Security and Privacy Findings

**Kuat:**
- Auth wajib semua callable makanan.
- `users/{uid}` **protectedUserFields** (plan/role/isAdmin/coupon…) tidak boleh
  ditulis klien — menutup privilege escalation.
- `user_brain_profiles`, `places_cache`, `place_details`, `brain_metrics`,
  `algo_configs` = **server-write sahaja**.
- `events` append-only (create sahaja, read/update/delete:false).
- `daily_usage`/`weekly_reports`/`fitness_metrics` = ID mesti `{uid}_{yyyyMMdd}`.
- Plan **tidak dipercayai** dari klien (getSuggestions baca `users/{uid}.plan`).
- Nota alahan peribadi disimpan dalam profil owner-only; brain **tidak** menyimpan
  lat/lng tepat atau senarai alahan (recalculateUserBrain komen).

**Perlu perhatian (fakta, bukan diubah):**
- **Suggestion/event spoofing:** klien boleh `create` `events` &
  `suggestion_sessions` sewenang (userId==auth) — brain menapis sample tetapi
  event palsu 'live' dari klien boleh mempengaruhi brain. Risiko sederhana.
- **Client-writable meal:** `users/{uid}/meals` boleh ditulis klien terus →
  boleh mengembang Food Memory dengan meal palsu (skop diri sendiri sahaja).
- **Gating client-only** (Meal Plan/Food Coach paparan) — nilai boleh dilihat
  tanpa Pro jika klien dipintas (tiada data sensitif orang lain terdedah).

**Tiada rules dilemahkan. Tiada apa-apa di-deploy.**

## 54. Performance and API Cost Findings

| Operasi | Firestore reads | Places calls | Nota |
|---|---|---|---|
| Home buka | ~9 (hydrate 7 + meals + usage) + preview + nearby | 0 (cache hit) / 1–2 (miss) | preview & nearby dua panggilan CF berasingan |
| Spin | plan + reserveSpin(txn) + profil/meals/brain/fitness (4) + writes (session+suggestion+event) | 0 (hit) / 1 + N foto (miss) | tulis 3 dok/spin |
| getNearbyPlaces | profil (1) | 0/1 | skor minimum |
| recalculateUserBrain | events(≤1000) + meals(150) + profil + brain | 0 | throttle 3 min |
| updateBrainMetrics | events 24h (scan) | 0 | harian |

**Titik kos boleh membesar (tanda):**
- **Home memicu DUA panggilan CF** (`homeSuggestionProvider` preview +
  `nearbyPlacesProvider`) setiap perubahan mood/radius — cache Places
  meredakan tetapi tiap-tiap satu tetap membaca profil.
- **`recalculateUserBrain` membaca sehingga 1000 events + 150 meals** setiap
  panggilan (throttle 3 min mengehad; dicetus dari banyak tempat).
- **`updateBrainMetrics` mengimbas semua events 24 jam** — membesar dengan
  jumlah pengguna (tiada indeks komposit; satu `where(timestamp>=)`).
- **Photo resolve** N panggilan per cache miss (dihadkan sekali/minggu/kawasan).
- **events volume tinggi** — setiap tap mood/radius/shown/accept/reject menulis.

## 55. Static, Mock and Fallback Inventory

| Item | Fail | Bila aktif | Label |
|---|---|---|---|
| `DUMMY_PLACES` (10) | functions/src/data/dummyPlaces.ts | Places gagal/tiada key/kosong | `source=mock_fallback` |
| `DummySuggestionService` | lib/core/services/dummy_suggestion_service.dart | firebaseReady=false / CF null | `demo_preview`/`offline_fallback` |
| Mood config statik | lib/core/mood/mood_formula.dart | sentiasa (client re-rank) | — |
| Meal idea | meal_plan_service.dart | tiada calon sesuai | idea (bukan restoran) |
| Weather berat | constants.ts | tidak pernah | UNUSED |

**Semua fallback dilabel jujur** (banner sample, `isSample`).

## 56. Legacy and Duplicate Logic

- **3 enjin skor:** `scoringService.ts` (server) / `mood_formula.dart` (client) /
  `meal_plan_service.dart` (Meal Plan).
- **Mood:** logik server vs client berbeza berat.
- **Alahan:** peta legasi (`taste_compat`: susu→dairy…) vs kunci backend
  (`ALLERGY_CONFLICT`: susu/kacang…) — arah bertentangan.
- **Cuisine alias:** `favoriteCuisines`/`favouriteCuisines` (British/US) —
  dikendali union di hydrate + backend `?? favouriteCuisines`.
- **Meal cuisine:** `cuisine` (singular) vs `cuisineTags` (jamak) — dikendali
  kedua-dua.
- **Berat:** `DEFAULT_WEIGHTS` ada 9 kunci; `scoreAndRank` guna 6; `goalWeight`
  hardcoded.

## 57. Contradictions and Schema Drift

| # | Percanggahan | Bukti | Kesan |
|---|---|---|---|
| C1 | **ID alahan taxonomy ≠ kunci backend** | taxonomy: `dairy,peanuts,eggs,fish,shrimp,crab…`; `ALLERGY_CONFLICT`: `seafood,kacang,telur,susu,gluten` | **CRITICAL:** isyarat alahan best-effort gagal cetus (kecuali gluten) |
| C2 | **Payload klien vs backend** | `buildSuggestionRequestBase` ~26 medan; getSuggestions baca ~6 | Medan diet/bajet/cuisine payload diabaikan; server guna hydrate |
| C3 | **algo_configs vs hardcoded** | seedDefaultAlgoConfig tulis weights; scoreAndRank guna constants | Config tidak berkesan; versioning mati |
| C4 | **algorithmVersion statik** | `constants.ALGORITHM_VERSION="dummy_server_v1"` vs getSuggestions set `places_v1` | Tiada versioning sebenar |
| C5 | **3 skala match score** | server 40–99; mood_formula 0..~; meal_plan ±40 | Skor tak seragam merentas modul |
| C6 | **Sport mood dihantar, diabai** | writeSportMood→sport_preferences; tiada backend baca | Ciri "buat apa-apa" |
| C7 | **Berat weather/diet/placePerformance** | ditakrif, tak dirujuk | Kebingungan penyelenggara |
| C8 | **Mood duplicate** | server moodScore vs client applyMoodRanking | Hasil Home grid ≠ hasil spin |
| C9 | **Radius unit** | disimpan KM (context) vs meter (CF) — ditukar betul, tapi dua unit wujud | Risiko pepijat masa depan |

## 58. Broken or Disconnected Workflows

1. **Isyarat alahan kanonikal → skor** (C1) — putus.
2. **Sport Mood → cadangan** — tidak bersambung.
3. **algo_configs → skor** — tidak bersambung (hardcoded).
4. **A/B bucketing** — tiada.
5. **budget_profiles / Meal Wallet → skor** — tidak bersambung.
6. **preferredDistanceKm/preferredPriceLevel/exploration (brain) → getSuggestions**
   — dikira, tidak dipakai skor (Meal Plan guna sebahagian).
7. **submitFeedback `view_details`/`open_map` cabang** — backend sokong, klien
   log terus ke events (cabang backend tak dipanggil).
8. **Weather** — tiada input sebenar.

## 59. Risk Register

| ID | Risiko | Keterukan | Bukti |
|---|---|---|---|
| R1 | Isyarat alahan best-effort gagal cetus (C1) | **CRITICAL** | scoringService ALLERGY_CONFLICT vs taxonomy |
| R2 | 0 ujian enjin cadangan (regresi senyap) | **CRITICAL** | tiada functions/test; grep kosong |
| R3 | Status deploy backend tak disah | HIGH | index.ts sahaja; perlu live |
| R4 | Suggestion/event/meal spoofing dari klien | HIGH | rules create signedIn |
| R5 | algo_configs/versioning mati | HIGH | scoreAndRank guna constants |
| R6 | 3 enjin skor tak seragam | HIGH | scoring/mood/meal_plan |
| R7 | Home 2× panggilan CF/perubahan | MEDIUM | homeSuggestion + nearby |
| R8 | recalculateUserBrain baca 1000+150 | MEDIUM | limit(1000)/(150) |
| R9 | Payload gemuk diabaikan | MEDIUM | C2 |
| R10 | Sport mood/budget_profiles/exploration mati | MEDIUM | C6, S44, S25 |
| R11 | matchScore lantai 40 sembunyi padanan lemah | LOW | clamp 40..99 |
| R12 | zh/ta pending review | LOW | taxonomy |

---

# BAHAGIAN CADANGAN (RECOMMENDATIONS — bukan keadaan semasa)

## 60. Recommended Repair Order

1. **R1 (CRITICAL):** Petakan ID alahan kanonikal → pengesan konflik backend
   (atau simpan kedua-dua bentuk). Tambah ujian.
2. **R2 (CRITICAL):** Tambah ujian unit backend untuk `scoreAndRank`,
   `moodScore`, `reserveSpin`, `getSuggestions` (emulator).
3. **R3 (HIGH):** Sahkan deploy (`firebase functions:list`) + smoke test hidup.
4. **R5/R4 (HIGH):** Baca `algo_configs` dalam skor ATAU buang koleksi; ketatkan
   penulisan event/meal klien (had kadar / validasi).
5. **R6/R8/R9 (MEDIUM):** Satukan skor; kurangkan bacaan brain; nyahgemuk payload.
6. **R10/R12 (rendah):** Sambung sport mood/exploration atau tanda "planned";
   semakan natif zh/ta.

## 61. Proposed Canonical Architecture

Satu **`RecommendationEngine`** server tunggal yang: (a) menerima konteks
tertapis, (b) membaca `algo_configs` aktif untuk berat, (c) mengeluarkan skor +
sebab + isyarat, digunakan semula oleh getSuggestions, getNearbyPlaces, Meal
Plan (melalui callable), dan Home preview. Client mood re-rank **dibuang** demi
skor server yang konsisten.

## 62. Proposed Canonical Data Flow

Client menghantar **konteks minimum** (lat/lng/radius/mood/lang/mode). Server
menghidrat profil/brain/fitness, menskor melalui config, memulangkan hasil +
`algoConfigId` + `algorithmVersion` sebenar. Buang medan payload yang diabaikan.

## 63. Proposed Canonical Request and Response Contract

```ts
// Cadangan (BUKAN keadaan semasa)
interface SuggestRequest {
  lat?: number; lng?: number; radiusMeters?: number;
  mood?: string; languageCode?: string; mode: "spin"|"preview";
  sessionId?: string; // untuk resume
}
interface SuggestResponse {
  status: "OK"|"PAYWALL_REQUIRED"|"EMPTY";
  algoConfigId: string; algorithmVersion: string;
  primary?: Place; alternatives: Place[];
  sessionId?: string; suggestionId?: string;
  spinUsed?: number; spinLimit?: number;
  debug?: { weights: Weights; componentScores: Record<string,number> };
}
```

## 64. Proposed Canonical Scoring Pipeline

`filter(hard) → component scores → weights(config) → safety adj → penalties →
normalize → tie-break(rating, distance) → clamp`. Satu skala 0–100 di semua
modul. Isyarat alahan dari peta ID kanonikal tunggal yang dikongsi client+server.

## 65. Proposed Testing Strategy

- Unit backend: setiap komponen skor + mood + quota + brain (emulator Firestore).
- Kontrak: getSuggestions/getNearbyPlaces/submitFeedback (input→output).
- Rules: ujian `@firebase/rules-unit-testing` untuk events/meals/sessions/profil.
- Client: integrasi spin→accept→brain (fake CF).
- Regresi: match score, reject reasons, alahan mapping.

## 66. Open Questions Requiring Live Verification

1. Adakah semua Functions **di-deploy** ke `asia-southeast1`? (`functions:list`)
2. Adakah secret **`GOOGLE_MAPS_API_KEY`** ditetapkan (jika tidak → sentiasa dummy)?
3. Adakah `places_cache`/`place_details` benar-benar berisi (Places aktif)?
4. Adakah App Check dikuatkuasa di peringkat projek?
5. Adakah `algo_configs/default_v1` diseed (walau tak dipakai)?
6. Kadar cache-hit sebenar + kos Places bulanan?
7. Adakah profil sebenar menyimpan ID alahan kanonikal (sahkan satu akaun)?
8. Adakah indeks komposit diperlukan diminta oleh Firestore semasa runtime?

## 67. Final A-to-Z Checklist

| Item | Wujud | Bersambung skor | Diuji |
|---|---|---|---|
| Context/hydration | ✓ | ✓ (server hydrate) | ✗ |
| Onboarding/Taste | ✓ | separa (alahan putus) | ✓ (taxonomy) |
| Location/Radius/Time | ✓ | ✓ | ✗ |
| Weather | ✗ | ✗ | ✗ |
| Mood (server) | ✓ | ✓ | ✗ |
| Home/Spin/getSuggestions | ✓ | ✓ | separa |
| Places/Cache/Details | ✓ | ✓ | ✗ |
| Filters/Safety/Score/Reasons | ✓ | ✓ | ✗ |
| Session/Accept/Reject/Next | ✓ | ✓ | separa |
| Meal log/History/Food Memory | ✓ | ✓ (sebahagian) | ✗ |
| Events/Brain metrics | ✓ | agregat (tak dipakai) | ✗ |
| algo_configs/versioning/AB | konfig/✗/✗ | ✗ | ✗ |
| Meal Plan/Coach/Weekly | ✓ | client/Pro | ✗ |
| Fit goal / Sport mood | ✓ / disimpan | nipis / ✗ | tap sahaja |
| Budget / Meal Wallet | ✓ / disimpan | budgetMax / ✗ | ✗ |
| Gating/Quota | ✓ | server(spin/Pro)+client | separa |

---

## Appendix A: File Inventory (diinspeksi penuh)

**Backend:** getSuggestions.ts, getNearbyPlaces.ts, submitFeedback.ts,
recalculateUserBrain.ts, getWeeklyReport.ts, seedDefaultAlgoConfig.ts,
scoringService.ts, placesService.ts, eventService.ts, usageService.ts,
updateBrainMetrics.ts, constants.ts, timeSlot.ts, place.ts, index.ts.
**Client:** makanmana_user_context.dart, makanmana_user_context_provider.dart,
makanmana_user_context_repository.dart, cloud_suggestion_service.dart,
user_brain_service.dart, mood_formula.dart, event_types.dart, entitlement.dart,
spin_controller.dart, suggestion_action_controller.dart, suggestion_repository.dart,
home_screen.dart, meal_plan_service.dart (+screen head), place_actions.dart,
place_summary.dart, taste_taxonomy.dart (head), taste_compat.dart (grep),
taste_profile_sync.dart (grep), providers.dart (140–377).
**Config:** firestore.rules, firestore.indexes.json, pubspec.yaml.
**Diperiksa (grep/head):** dummy_suggestion_service.dart, restaurant_detail_screen.dart,
suggestion_screen.dart, semua fail ujian, dummyPlaces.ts.

## Appendix B: Formula/Weight Table

`DEFAULT_WEIGHTS` (constants.ts): diet 1.0*, budget 1.0, distance 1.0,
rating 0.8, variety 0.6, mood 1.0, weather 0.4*, userPreference 1.2,
placePerformance 0.8*. (`*` = ditakrif tetapi TIDAK dipakai oleh scoreAndRank.)
`goalWeight` = 0.9 hardcoded. Lihat Seksyen 23 untuk formula penuh.

## Appendix C: Mood Matrix

| Mood ID | Plan | Server moodScore (padanan→skor) | Client boostTags | Kategori | Cetus recalc | Sampai backend | Kesan hasil |
|---|---|---|---|---|---|---|---|
| moodLapar | free | 0.7 (default) | mamak,nasi,fast,burger,rice,street | hunger | tidak | ya | rendah (server) |
| moodJimat | free | ≤1→1, =2→0.5, else 0.1 | (budget berat 3) | budget | tidak | ya | ya |
| moodPedas | free | SPICY_CUISINES→1 else 0.35 | thai,melayu,mamak,india,korean,sichuan… | spicy | tidak | ya | ya |
| moodSurprise | free | 0.7 | (variety 3 + shuffle) | variety | tidak | ya | shuffle client |
| moodCafe | plus | cafe/kafe/coffee→1 else 0.3 | cafe,kafe,coffee,kopi,dessert,brunch | vibe | tidak | ya | ya |
| moodHujan | plus | thai/soup/mamak/noodle/ramen→1 else 0.45 | soup,noodle,ramen,mamak,thai,tomyam,sup | vibe | tidak | ya | ya |
| moodSupper | plus | mamak/fast/burger/street→1 else 0.5 | mamak,fast,burger,street,roti | timing | tidak | ya | ya |
| moodHighRating | plus | ≥4.5→1, ≥4.0→0.6, else 0.2 | (rating 3) | quality | tidak | ya | ya |
| moodNearby | plus | ≤1.5km→1, ≤3→0.5, else 0.2 | (distance 3) | proximity | tidak | ya | ya |
| moodHealthy | pro | veg/vegan/salad/healthy→1 else 0.3 | healthy,salad,vegan,vegetarian,juice,poke,grill | health | tidak | ya | ya |
| moodDietGoal | pro (isActive=false) | — | (tidak chip Home) | health | — | — | tidak aktif |

**Nota:** semua mood dihantar ke backend (server moodScore mengira), TETAPI Home
**nearby grid** juga disusun semula client (`applyMoodRanking`) dengan berat
berbeza → hasil grid boleh berlainan daripada hasil spin untuk mood sama.

## Appendix D: Taste Profile Taxonomy (kanonikal)

| Kumpulan | ID contoh (English stabil) |
|---|---|
| kFoodGoals | eat_anything, discover_new, eat_healthier, save_money, quick_convenient, family_friendly |
| kHalalOptions | halal_required, halal_preferred, no_halal_filter |
| kDietPatterns | omnivore, vegetarian, vegan, pescatarian, flexitarian, plant_based, keto, low_carb, high_protein, gluten_free, dairy_free, low_sodium, low_sugar, diabetic_friendly, mediterranean, balanced, custom |
| kAllergensCommon | peanuts, tree_nuts, dairy, eggs, fish, shrimp, crab, squid, shellfish, wheat, soy, sesame |
| kAllergensLocal | belacan, fish_sauce, coconut_milk, chilli, spicy_food, onion, oily_food |
| kAllergensOther | mustard, celery, sulphites, gluten, lactose, msg + no_known_allergy |
| kAllergySeverity | mild, moderate, severe |
| kSpiceLevels / kMealTimes / kBudgetPresets / kDistancePresets / kRepeatTolerance / kDiscoveryLevels | (rujuk taste_taxonomy.dart) |

**⚠️ Diterima backend?** Hanya `dietType`, `halalPreference`, `spicyPreference`,
`favoriteCuisines`, `allergies` (rata) sampai. **Alahan: ID kanonikal
TIDAK sepadan `ALLERGY_CONFLICT`** (C1). Cuisine picker mengeluarkan ID cuisine
kanonikal + custom (`custom:<label>`) — padanan skor guna `cuisine.includes()`
substring, jadi ID kanonikal cuisine mungkin **tidak** sepadan `primaryTypeDisplayName`
Google (potensi padanan lemah, perlu sahkan hidup).

## Appendix E: Firestore Schema (medan utama)

- **user_profiles/{uid}:** dietType, halalPreference(bool), allergies[],
  budgetMin/Max, favoriteCuisines[], spicyPreference(int), usualMealTimes[],
  dietGoal, defaultRadiusKm, preferredNearbyDistanceKm, maxTravelDistanceKm,
  dislikedFoods[], preferredMealTypes[], + medan taxonomy tambahan.
- **user_brain_profiles/{uid}:** (Seksyen 36) — MAP untuk topCuisines/
  avoidedCuisines/commonRejectReasons; confidence{}; summary{}; privacy{}.
- **users/{uid}/meals/{id}:** placeId, placeNameSnapshot, cuisine/cuisineTags[],
  emoji, timeSlot, mealTime(ISO), source, matchScore, priceLevel, priceEstimate,
  satisfactionRating, wouldRepeat.
- **users/{uid}/suggestions/{id}:** placeId, sessionId, status, matchScore,
  timeSlot, rankPosition, algorithmVersion, distanceKm, priceEstimate,
  matchReasons[], reason, createdAt/updatedAt.
- **suggestion_sessions/{id}:** (Seksyen 29).
- **places_cache/{id}** & **place_details/{placeId}:** (Seksyen 20).
- **daily_usage/{uid_date}:** spinUsed, spinLimit, plan, lastSpinAt, paywallShownCount.
- **brain_metrics/{date}:** (Seksyen 37).

## Appendix F: Event Catalogue (teras makanan)

app_open, home_view, screen_view, mood_selected, radius_changed,
profile_updated, diet_allergy_updated, budget_updated, diet_goal_updated,
fit_goal_updated, sport_mood_selected, spin_started, suggestion_request_started/
completed/failed, suggestion_preview_shown, suggestion_shown, suggestion_viewed,
restaurant_detail_viewed, open_map, suggestion_skipped, suggestion_accept,
suggestion_reject, no_more_suggestions, meal_logged, sample_manual_log,
paywall_viewed, upgrade_clicked, locked_feature_previewed, quota_limit_reached,
meal_plan_viewed/generated, ai_food_coach_viewed/tip_viewed, weekly_fitness_report_viewed.
(Sumber: `lib/core/events/event_types.dart`; backend guna subset kanonik.)

## Appendix G: Plan Gating Matrix

| Ciri (FeatureId) | Pelan min | Previewable | Penguatkuasa |
|---|---|---|---|
| core_spin, home_ai_pick_preview, mood_basic, suggestion_card, accept_reject, history_basic, profile_makanan, radius_basic, food_memory_basic | free | — | — |
| unlimited_spin | plus | tidak | **server (reserveSpin)** |
| mood_lifestyle, all_spin_themes, advanced_filter, favorites_full, history_full | plus | ya (kecuali favorites/history) | client |
| ai_food_coach, weekly_food_report | pro | ya | **server (PRO_REQUIRED)** |
| meal_plan, calorie_scan, mood_healthy, mood_diet_goal, fit_coach, sport_mood, group_decision_full, food_memory_advanced | pro | ya | client (paparan) |
| Diet Goal skor | pro | — | **server (getSuggestions plan==='pro')** |

## Appendix H: Test Coverage Matrix

(Lihat Seksyen 52 — ringkasan: taxonomy/pickers/onboarding/sport/typography
DILINDUNGI; **enjin cadangan, mood, quota, brain, gating server TIDAK
dilindungi**.)

## Appendix I: Glossary

- **Core Spine** — `MakanManaUserContext`, satu sumber kebenaran konteks klien.
- **Preview mode** — getSuggestions tanpa kuota/sesi (Home AI Pick).
- **Spin mode** — getSuggestions dengan kuota + sesi + rekod.
- **Best-effort safety** — isyarat alahan/halal berasaskan nama/cuisine, BUKAN
  jaminan.
- **negativeSignal** — amaran jujur (mis. `allergy_data_unknown`).
- **isSample / offline_fallback** — data bukan-live berlabel.
- **AI Brain** — profil pembelajaran ringan per-pengguna (`user_brain_profiles`).
- **algorithmVersion** — label statik (`places_v1`/`dummy_server_v1`), bukan
  versioning sebenar.
