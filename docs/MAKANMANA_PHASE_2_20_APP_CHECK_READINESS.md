# Phase 2.20 — Firebase App Check Readiness (read-only audit)

**No enforcement enabled. No deploy. No code change.** Project `makanmana-c59f3`, region
`asia-southeast1`, Android `com.makanmana.apps`, QA build 0.1.5+6.

## Current state
- **Enforcement: OFF** globally. `submitPlaceCorrection` is the only callable wired for App Check
  (`{enforceAppCheck: ENFORCE_APP_CHECK}`, `ENFORCE_APP_CHECK = CORRECTION_ENFORCE_APP_CHECK==="true"`),
  and its deployed env has NO `CORRECTION_ENFORCE_APP_CHECK` → **false**. getSuggestions/
  getNearbyPlaces/scanCalories/saveScanMeal run **monitoring-only** ("Allowing request with invalid
  AppCheck token because enforcement is disabled").
- **Client: FULLY_INTEGRATED** (`lib/core/security/app_check_bootstrap.dart`, Phase 1.14B.2):
  `FirebaseAppCheckBootstrap.activate()` runs after `Firebase.initializeApp` (main.dart:29);
  `providerFor(isDebug,isAndroid)` → **debug → AndroidProvider.debug** (no embedded token; token
  registered in console) / **release/profile → AndroidProvider.playIntegrity** (never debug);
  activation is **monitoring** (failure → `monitoringUnavailable`, app does NOT crash, legacy path
  safe, trusted callables stay DISABLED until `ready`); `reasonCode` is safe-only (never exception
  text → no token in logs); idempotent; injectable for tests. **16 bootstrap tests PASS** incl.
  "debug diagnostics contain no token/uid".
- **Fail-closed trusted-callable gate** (`trusted_callable_gate.dart`): trusted (place-correction)
  callables are disabled client-side until App Check is `ready`.
- Localized App Check error strings in ms/en/zh/ta (`app_check_error_strings.dart`).

## What needs Firebase console (NOT CLI-verifiable)
- App Check provider registration for the Android app; registered SHA-256 certs; Play Integrity
  linkage; token TTL. Debug-provider tokens are clearly being sent (monitoring warnings prove it),
  but Play Integrity provider registration + SHA + Play linkage must be confirmed in-console.

## Firestore/Storage
- Firestore: auth + owner rules are the **primary** protection (78 `signedIn`/`isOwner` refs);
  App Check is **defense-in-depth**, NOT an auth/rules replacement.
- Cloud Storage: used for **social post images, profile photo, wallet receipts** — App Check would
  add attestation there. **Calorie Scan images are NOT stored** (inline base64 to Vertex, 2.15A) →
  no Storage exposure for scans.

## Verdict
Client integration + safe debug/release separation + observability all present with enforcement
OFF. Ready for a controlled **metrics-only** observation phase; Play Integrity ENFORCEMENT is gated
on a Play-distributed build + console confirmation (a later phase — not enabled here).
