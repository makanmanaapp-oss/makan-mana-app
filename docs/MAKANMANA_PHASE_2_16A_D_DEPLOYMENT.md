# Phase 2.16A-D — Fit Validation & Weekly Report: Controlled Deployment

Controlled deployment of the Phase 2.16A remediation. **Firestore rules deployed; client build
prepared but NOT yet installed (device disconnected).** No functions deployed. No scoring/mood/
brain/rollout change. No Play upload. Wave_2 not activated.

## What deployed
| Target | Result |
|---|---|
| Firestore rules (`fitProfileInBounds` on `fitness_profiles`) | **Released 2026-08-04T18:53Z** (compiled OK) |
| Cloud Functions | **NONE** (rules-only deploy) |

- Project **makanmana-c59f3**. Command: `firebase deploy --only firestore:rules`.
- Prior rules included the 2.15A-D `scan_saves` deny (already live); this release adds the Fit
  profile numeric bounds (height/weight/age/trainingDays/sessionDuration/stepTarget).
- Build source commit: N/A (working dir not a clean git checkout of this change).

## Rules bounds (deployed)
`fitProfileInBounds`: height 100–250cm, weight 25–400kg, age 10–120, trainingDaysPerWeek 1–7,
sessionDurationMinutes 5–240, stepTarget 0–100000. Each field validated **only when present**, so
a non-body partial merge (e.g. Sport Mood) still passes; a write touching any bounded field must be
in range. Cross-UID writes denied (`isOwner`). Reads unchanged.

## Post-deploy probe (Part E)
Production authenticated rules probe = **BLOCKED_SAFE_AUTH_PROBE** (no pre-existing safe auth
harness; a privileged harness was NOT built; and the directive forbids editing the profile via UI).
The deployed rules are **byte-identical** to the emulator-tested rules — **7/7 PASS** (valid accepted;
height=0, impossible weight/age, trainingDays 0/8, sessionDuration/stepTarget out-of-range all
rejected; non-body merge allowed; cross-UID denied). The production release compiled successfully.

## Weekly Report sample-path fix (Part C)
Removed the `?? 4/5/7850/71` sample fallbacks (`history_screen.dart`, 2.16A) AND a second
production sample path found this phase: `fit_monitor_screen.dart` Pro branch
`?? _sampleReport(l)` → now `?? const <String,dynamic>{}` (honest empty; `_sampleReport` remains
only behind the non-Pro locked paywall preview).

## Client build (Part F) — built, install pending
QA debug APK **0.1.5 / versionCode 6** built (172.7 MB). **Not installed** — the SM-A055F was
disconnected during install (Parts G/H blocked). Reconnect the device to complete install +
on-device UI smoke before Phase 2.16B.

## Regression (Part D) — all PASS
Flutter 769, Fit validation 13, Weekly-report state 10, rules-emulator 7, typography 1543,
static analysis clean.
