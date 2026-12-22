# MakanMana — PART 1 / Phase 1.14B.2
## Flutter App Check Client Activation, Debug/Release Provider Safety & Pre-Enforcement Readiness

Status: **PASS (client integration).** App Check is now activated in the Flutter
client with a safe debug/release provider split, a monitoring-mode bootstrap, and a
gated trusted callable that stays disabled by default. **No enforcement, no deploy,
no production action.** Production remains legacyOnly; all feature flags OFF.

---

## 1. Prior state
Phase 1.14B.1 found `FirebaseAppCheck.activate(...)` **absent** from the client → App
Check client was NOT READY. This phase closes that code-side gap.

## 2. Dependency
`firebase_app_check: any` → resolved **0.4.5** (compatible with `firebase_core 4.11.0`;
no other Firebase package upgraded). Debug APK builds with the native plugin.

## 3. Bootstrap architecture
`lib/core/security/app_check_bootstrap.dart` — `FirebaseAppCheckBootstrap`:
- `providerFor(isDebug, isAndroid)` (pure): Android+debug → debug provider;
  Android+release/profile → **Play Integrity**; non-Android → none (no-op).
- `activate({activator, isDebugOverride, isAndroidOverride})`: idempotent; injectable
  activator so **tests never contact production**; returns an `AppCheckStatus`
  (`AppCheckInitializationState`: notStarted / ready / monitoringUnavailable /
  unsupportedPlatform / failed).
- `debugDiagnostics()`: `kDebugMode`-only map (provider/state/reason) — **no token, no
  UID, no secrets**; returns null in release.
- Real activation uses `AndroidDebugProvider()` / `AndroidPlayIntegrityProvider()` with
  **no `debugToken`** — token registration stays a console/owner action.

## 4. Initialization order (`main.dart`)
`WidgetsFlutterBinding.ensureInitialized()` → `Firebase.initializeApp(...)` →
**`FirebaseAppCheckBootstrap.activate()`** → (Crashlytics) → `runApp(...)`. Activation
is **monitoring**: failure sets `monitoringUnavailable` and the legacy app keeps
running; the trusted callable stays disabled until status is `ready`.

## 5. Debug provider behaviour
`AndroidDebugProvider` under debug builds only; never a hardcoded token; token added in
the Firebase console by the owner. (Test scans the source: no hardcoded token literal.)

## 6. Release provider behaviour
`AndroidPlayIntegrityProvider` for release/profile; **never** the debug provider; no
silent fallback to debug; activation failure surfaces safely as `monitoringUnavailable`.
Enforcement remains OFF (server-side, undeployed).

## 7. Test/emulator behaviour
Tests inject a fake activator (`activator: (_) async {}`) and override
`isDebug`/`isAndroid` — no real App Check token, no production contact. Idempotent.

## 8. Trusted repository gate
`lib/features/place_corrections/trusted_callable_gate.dart` —
`TrustedCallableGate.canUseTrustedCallable({authed, isSample})` is **true only if**:
`trustedCorrectionCallableAvailable` (flag, default false) **AND** App Check `ready`
**AND** authenticated **AND** not sample. Default = closed → `LocalPlaceCorrectionRepository`.

## 9. Local repository default
Unchanged — `placeCorrectionRepositoryProvider` still returns
`LocalPlaceCorrectionRepository`; `trustedCorrectionCallableAvailable=false`.

## 10. Safe error model
`trusted_callable_errors.dart` — `TrustedCallableError` (appCheckNotInitialized,
appCheckTokenUnavailable, appCheckRejected, playIntegrityUnavailable,
trustedCallableDisabled, unauthenticated, temporaryBackendFailure) mapped to safe l10n
keys. Never shows raw Firebase exception text, project IDs, tokens, or mismatch data.

## 11. Localization
`app_check_error_strings.dart` — 5 new keys × 4 languages (ms/en/zh/ta). l10n gate
**1486 → 1491** (locked by `typography_qa_test.dart`).

## 12. Debug diagnostics
`kDebugMode`-only; provider/state/reason only; no token/UID. Hidden in release.

## 13. Android configuration
- applicationId (debug): **com.makanmana.apps** ✅
- `google-services.json`: project **makanmana-c59f3** ✅; contains `com.makanmana.apps`
  (live) and a legacy `com.makanmana.app` — **owner: confirm the live app is `.apps`**
  and that the legacy entry is not selected at runtime (do not remove without proof).
- minSdk 24 / targetSdk 36 unchanged; no package-name change; no manifest debug override
  into release.

## 14. Play Integrity prerequisites (OWNER CONSOLE)
- Register the Android app in Firebase Console → App Check → **Play Integrity**.
- Ensure the app's **SHA-256** (Play App Signing key + upload key) is registered in the
  Firebase project so Play Integrity can attest release builds.
- Add debug tokens for test devices (debug provider) — do not enable global debug in prod.

## 15. Enforcement state
**OFF.** Callable `enforceAppCheck` is env-gated (`CORRECTION_ENFORCE_APP_CHECK` unset)
and `submitPlaceCorrection` is undeployed. Recommended: deploy in monitoring first,
enable enforcement only after verified token success.

## 16. Verification results
- `firebase_app_check` 0.4.5 resolved; `flutter pub get` OK.
- `flutter analyze --no-pub`: **No issues**.
- `flutter test`: **652/652** (+16 App Check tests).
- targeted App Check tests: **16/16**; trusted correction repo + corrections + migration
  flags: green.
- l10n gate: **1491**.
- `flutter build apk --debug`: **Built** (with native App Check plugin).
- Release APK: **not built** this phase (avoids signing/upload concerns; documented).
- Backend/Control Center: unchanged (no shared-contract change) — backend 504/44/147,
  CC 42/31/39.

## 17. Remaining owner-console actions
App Check registration + Play Integrity + SHA + debug tokens; App Check console
enforcement remains OFF; owner claims/IAM/backup (Phase 1.14B.1) still pending.

## 18. GO/HOLD for Phase 1.14B.3
Client activation is complete and tested. **Phase 1.14C remains HOLD** pending the
owner-console/ops items (App Check registration, claims, IAM, backup, production
field-name confirmation). No enforcement, deploy, or production action occurred.
