# Phase 2.20A — App Check Metrics-Only Build

**Enforcement stays OFF.** A metrics-only QA build that keeps App Check client activation on while
all functions remain non-enforcing.

## Build
- versionName **0.1.6**, versionCode **7** (does NOT overwrite 6), package `com.makanmana.apps`,
  build type **debug** (debug-signed, sideloaded) → **build channel = debug-sideloaded**.
- Debug builds use `AndroidProvider.debug`; release/profile use `AndroidProvider.playIntegrity`
  (`providerFor` is compile/build-mode authoritative — not runtime/Remote-Config selectable).

## Non-enforcing guarantee
- No callable sets `enforceAppCheck:true` for this build; `submitPlaceCorrection`'s
  `CORRECTION_ENFORCE_APP_CHECK` stays unset (false). getSuggestions/getNearbyPlaces/scanCalories/
  saveScanMeal continue to **succeed even with missing/invalid tokens** (monitoring warning logged).
- Firestore + Storage App Check enforcement remain OFF.

## Client activation (validated, 16 tests PASS)
`FirebaseAppCheckBootstrap.activate()` after `Firebase.initializeApp` (main.dart:29); monitoring
(failure → no crash); no hardcoded debug token; release never falls back to debug; safe reasonCodes;
`test/app_check_bootstrap_test.dart` proves provider separation + "no token/uid in diagnostics".

## Channel visibility
Build channel is exposed only in **internal diagnostics** (debug overlay), never to ordinary users.
