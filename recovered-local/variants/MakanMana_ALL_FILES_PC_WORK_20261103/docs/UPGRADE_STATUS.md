# MakanMana upgrade status

The target remains the approved transformation master specification. This file
separates implemented source from remaining product work. Current work is on a
reconstructed Android Git history, not a verified production checkout.

| Area | Current source status |
| --- | --- |
| Android v18 source custody | Recovered snapshot plus explicitly documented common-ancestor supplements |
| Global outlet cooldown | Implemented: rolling 26 hours, aliases, permanent/longer rejection memory and Tier A before Tier B |
| Approved merchant recommendation supply | Existing publication bridge integrated; new approved outlets enter stored queues |
| Backend verification | 1,682 domain tests and 18 actual Firestore emulator/callable tests passed at Step 2; backend source unchanged in Step 3 |
| Flutter verification | Step 6: Flutter 3.44.4 / Dart 3.12.2, clean analyzer, 240 selected regression tests passed without skips, including 33 new own-data tests |
| Android native verification | See FLUTTER_ANDROID_VALIDATION.md and the package's machine-readable build result |
| Actual device and live publication E2E | Not performed in this workspace |
| Own-data public read foundation | Step 4 SQL/publication foundation plus Step 6 typed Flutter public read adapter; rollout-gated Explore route wired in source, not deployed |
| Merchant claim and outlet identity migration | Existing Control Center workflows retained; read-only branch-first match preview added. Authenticated UI integration, private draft matching and identity migration remain pending |
| Step 4 verification | 30 isolated Node 22.23.4/PGlite tests passed, zero skips. Native full-schema concurrency, PostgREST, device and live integration remain pending |
| Step 5 baseline integration | All 55 original Control Center migrations replayed with exact Git-blob verification. Actual register/claim/approve/apply/save/withdraw workflow exercised; complete isolated suite now 40 tests. Native concurrency harness and CI job prepared, not executed |
| Explore map | Step 6 source: MapLibre/OpenFreeMap canvas, own outlet pins, manual area search, bounded pagination, refreshed detail, opt-in GPS and four languages. Flag off by default; native rendering/build/device and hosted API remain pending |
| Google provider retirement | Not done |
| Firebase retirement | Not done; retire each capability only after its replacement is verified |
| Production release / Play upload | Not done |

Current Step 6 evidence is in OWN_DATA_STEP6.md and OWN_DATA_STEP6_VALIDATION.json.
Step 5 SQL evidence remains historical. Firebase Functions and SQL bytes are
unchanged; their previous results are carried forward. Flutter source/dependencies
changed in Step 6 and were rechecked. The Step 3 native APK predates this code;
there is no new native-build or device result for Step 6.
Flutter validation evidence is in FLUTTER_ANDROID_VALIDATION.md. Step 1 and Step 2
documents remain historical checkpoint records and must not override newer
validation results. Physical-device testing and original-history reconciliation
remain separate from passing local source and emulator checks.
