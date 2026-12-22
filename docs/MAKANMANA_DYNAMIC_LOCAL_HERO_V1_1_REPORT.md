# MAKANMANA DYNAMIC LOCAL HERO V1.1 REPORT

1. **Previous blocker** — V1 had no authoritative coarse state in `MakanManaUserContext`; `locationName` could only be the presentation string “Around your location”.
2. **Existing location architecture found** — the shared `locationContextProvider` obtains one `LocationService` position, publishes it to `MakanManaUserContext`, and is the existing context used by Home, Explore, and Spin.
3. **State source selected** — native Android reverse geocoding through the small Flutter-side `geocoding` package, after existing coordinates exist.
4. **Why that source is authoritative enough** — it is the device OS administrative-area result tied to the existing GPS fix; only a normalized Malaysian state/territory is retained at runtime.
5. **Files changed** — `pubspec.yaml`, `pubspec.lock`, `lib/core/location/malaysia_state_resolver.dart`, `lib/core/location/malaysia_state_hero_voice.dart`, `lib/core/models/makanmana_user_context.dart`, `lib/core/providers/location_context_provider.dart`, `lib/core/providers/makanmana_user_context_provider.dart`, `lib/features/home/home_local_hero.dart`, `lib/features/home/home_screen.dart`, `test/malaysia_state_resolver_test.dart`, `test/home_local_hero_voice_test.dart`, `test/location_consistency_test.dart`, and this report.
6. **New dependency YES/NO** — **YES**: `geocoding` (client-side OS reverse-geocoding only).
7. **Location model/context change** — added one nullable runtime-only `locationState` field to `MakanManaUserContext`; it is not included in suggestion payloads or Firestore writes.
8. **State resolver implementation** — `MalaysiaStateResolver` wraps the native geocoder behind a mockable boundary, accepts only Malaysia (`MY`/`Malaysia`), and reuses `MalaysiaStateHeroVoice.normalize`.
9. **Reverse-geocoding frequency** — once per effective 3-decimal coordinate grid during the existing location resolution; never during a Hero transition, build, scroll, recommendation request, or frame.
10. **Cache/reuse behaviour** — one in-memory resolver cache stores canonical states and null/error fallback per grid; stale results cannot overwrite a newer grid.
11. **Privacy handling** — Hero receives only the canonical coarse state. No address, street, coordinate display, location history, new Firestore state field, or Hero location call was added.
12. **Malaysia normalization** — uses the existing approved 16-state/territory map, including approved aliases such as Penang, State of Kelantan, and Federal Territory names; no fuzzy matching.
13. **Unsupported location fallback** — non-Malaysia, unknown administration, missing result, offline native geocoder, or error resolves `null`; Home continues with app-language Hero only.
14. **Hero integration** — Home watches the existing shared `locationContextProvider` and passes `ctx.locationState` to the existing `DynamicLocalHero`. The Hero performs zero GPS and geocoding calls. Local phrases use a compact two-line style so the complete approved wording fits on SM-A055F.
15. **Existing phrase mapping preserved YES/NO** — **YES**. All approved strings and duplicate suppression remain unchanged.
16. **State resolver tests** — passed: valid Malaysian area, aliases, null, unsupported country, geocoder error, same-grid reuse, changed-grid refresh, and context publication without GPS-flow changes.
17. **Hero integration tests** — passed: BM/Kelantan, English/Perak, BM/Pulau Pinang, BM/Selangor duplicate suppression, null/English fallback, animation, lifecycle, and language/state plan reset.
18. **Performance/geocoding call-count test** — passed: same effective location makes one reverse-geocode call; changed grid makes one new call. Hero rotation itself makes zero calls.
19. **Flutter analyze** — **PASS**: no issues.
20. **Focused tests** — **PASS**: resolver + Hero + location consistency (50 checks), then final full suite also exercised the changed code.
21. **Full Flutter tests** — **1,113 executed; 1,099 passed; 14 existing failures** in `test/social_profile_test.dart` (“ISSUE 004”). They are unrelated to this feature and are not hidden.
22. **Debug APK** — **PASS**: debug APK built and installed on Samsung SM-A055F (Android 14). The device is left on the ordinary debug APK without QA define.
23. **Samsung actual-state result** — **PASS**: canonical **Selangor**, app language **English**, sequence observed: `What to eat today?` ↔ `Nak makan mana?`. No exact coordinates were recorded.
24. **Debug multi-state result** — **PASS** on SM-A055F using debug-only `MM_DEBUG_MALAYSIA_STATE` (unavailable in release, no user setting/data write): Kelantan → `Demo nak make mano?`; Perak → `Mike nak makan mana?`; Sabah → `Bah, mau makan di mana?`; Sarawak → `Kitak mok makan sine?`.
25. **Language switching result** — automated Hero integration passed for BM ↔ English with state preserved and timer reset; the physical profile-language toggle was not invoked because it persists the user preference and would violate this task’s explicit “Firestore production writes: NO” boundary.
26. **Lifecycle result** — **PASS**: widget lifecycle test passed; Samsung background/resume produced no new resolver log entry, confirming no duplicate state lookup loop.
27. **Recommendation regression result** — **PASS**: location-consistency coverage confirms coordinates, radius, Explore and Spin context behaviour; state remains presentation-only and is excluded from suggestion payloads.
28. **Backend changed YES/NO** — **NO**.
29. **Firestore Rules changed YES/NO** — **NO**.
30. **Firebase deploy required YES/NO** — **NO**.
31. **Remaining issues** — (a) 14 pre-existing unrelated `social_profile_test.dart` failures remain in the full suite; (b) physical BM→English→BM preference-toggle evidence is intentionally not produced under the no-production-write constraint.
32. **FINAL STATUS: BLOCKED** — implementation, focused tests, actual-state Samsung QA, and four debug-state QA pass; final acceptance cannot be declared because the required physical language-toggle QA conflicts with the explicit prohibition on Firestore production writes, and the full suite still has 14 unrelated existing failures.
