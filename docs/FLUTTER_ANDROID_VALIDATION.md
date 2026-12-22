# Flutter and Android verification, Step 3

Status: local source verification passed. No GitHub push, backend deployment,
production write, billing change or Play upload. Physical-device and live
user/merchant end-to-end checks remain unperformed.

This continues Step 2 commit `4b1e93dd6eac033e5f9f0083d3d741ce21182f6b` on
`upgrade/own-data-phase1-20261102`. The repository still has reconstructed
history. Passing these checks does not establish equivalence to original
Android ceeee5c or a currently installed/deployed app.

## What changed

- Added ten behavioral controller tests: waiting for authoritative Next,
  double taps, offline retry, exhausted pools, fictional results, late replies,
  real legacy-card feedback, old Spin entry points and explicit sample handling.
- Restored the emulator-only native QA google-services file omitted by recovery,
  byte-for-byte from verified common ancestor 413878937406aed44c1bc75331dc84aa634531da.
  Its exact blob is recorded in integration_custody_20261102/STEP3_QA_CONFIG_PROVENANCE.json.
  Original production configuration and signing files remain excluded.
- Strengthened QA configuration tests to require the exact dead project, zero
  project number, emulator key and empty OAuth clients. They no longer require
  opening or distributing the production google-services file.
- Pinned the recommendation CI workflow to Flutter 3.44.4 and enforce-lockfile,
  and included controller/isolation tests. This workflow is prepared but has not
  been pushed or run on GitHub for this branch.
- Added braces for three analyzer findings in the Step 2 client changes.
  No backend implementation or dependency lockfile changed in Step 3.
- Added ignore rules for local production Firebase config and the generated
  compile-only CI fixture, while retaining the explicit emulator QA file.

## Executed checks

| Check | Result |
| --- | --- |
| Flutter SDK | 3.44.4, framework ad70ec4617166f1c38e5d2bfd388af71fda14f06, Dart 3.12.2; exact project metadata match |
| Official SDK archive | SHA-256 c853cda0312a162854c481fe6a1bc286d84fbb74bfab7037c39750061dc9b466 verified |
| flutter pub get --enforce-lockfile | PASS; project and backend lockfiles unchanged |
| flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings | PASS: No issues found |
| Twelve selected Flutter regression files | PASS: 149 test cases, zero skipped, zero failures |
| Android QA debug compile | PASS: assembleQaDebug, arm64, API 36, NDK 28.2.13676358 |
| Java compiler | javac 17.0.21, portable JDK verified against the official release asset SHA-256 |
| Compiled package | package: name='com.makanmana.apps.qa' versionCode='18' versionName='0.1.9' platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36' compileSdkVersionCodename='16' |
| QA APK signature | apksigner verify passed |
| Compiled Firebase resources | Verified emulator-only project and key; production project absent from selected Firebase resource values |
| Backend source continuity | All tested backend source hashes remain identical to Step 2's 1,682-domain / 18-emulator passing source; those suites were not redundantly rerun |
| Actual phone UI and live services | NOT RUN |

The first Flutter analyze run had three style infos. After adding braces, the
analyzer was clean and the same 149 tests passed again. No assertion was relaxed
to silence a test failure. These are selected regression tests, not a claim that
every historical Flutter test or live integration was run.

The first native attempt found only a JRE with no Java compiler. A verified
portable JDK 17.0.21 was then supplied. The first cold JDK build reached the
15-minute command limit; the subsequent incremental build completed successfully
in 110.45 seconds. Both earlier outcomes remain in the delivery logs.

## QA build details

The build uses the throwing compile-only Dart Firebase options fixture and
the emulator-only native QA file. It does not carry a usable production Firebase
configuration. QA startup still requires the verified local emulator services
through the existing bootstrap gate. A compiled APK is not proof of successful
device startup or backend connectivity.

Command:

```sh
flutter build apk --debug --flavor qa --no-pub --target-platform android-arm64 --dart-define=MM_QA_BACKEND_HOST=127.0.0.1
```

APK size: 127,753,285 bytes. SHA-256: `1e40bb88dd061a69913b5bbb8192173bf8783c5fbb1c8adf3fe75f3bb2e6cda9`.
This is a debug QA artifact, not a production AAB or a Play release. The source
handoff records its identity; it does not replace any app on a phone.

Cold toolchain setup installed Flutter, Android command-line tools 16.0, API 36,
build tools 36.0.0 and the pinned NDK in an isolated scratch toolchain. Gradle also
installed API 34/35 and CMake 3.22.1 required by locked plugins. SDK caches,
keystores and generated machine-specific build config are excluded from the
source branch. The isolated Gradle cache uses a 3 GiB heap for
the 8 GiB validation environment; the project's Gradle configuration is preserved.

## Reproduction and remaining work

Use Flutter 3.44.4 with the existing lockfile. On a credential-free analysis/test
checkout, copy scripts/ci/firebase_options_test_stub.dart to the ignored/local
lib/firebase_options.dart path only for testing. Never use this fixture for a
production release. The new workflow lists all twelve test files and commands.

The delivery package includes raw logs, all 149 case names, SDK/QA provenance,
compiled-resource checks and machine-readable results. Its Git bundle contains
the full source history prepared in this workspace. Reconcile changes into
original Android Git history before any production release.

Next product implementation remains direct own-data supply, merchant/canonical
identity migration and Explore map. Google provider calls and Firebase have not
been retired. No paid service was provisioned or billing setting changed.
