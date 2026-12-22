# Phase 2.20B — 72-Hour Metrics Observation

**Status: NOT STARTED — blocked at Part A.** The 72-hour non-enforcing observation window depends on
registering the QA device debug token first, which could not be performed (see DEBUG_TOKEN_SECURITY).

## Why the window did not start
- **Part A requires Firebase Console** (App Check → Manage debug tokens). This is an owner GUI action.
- The `firebase` CLI has **no** App Check debug-token command (`firebase appcheck:apps` → "not a
  Firebase command"). There is no CLI/agent path to register the token.
- The debug token is a **secret**; the phase's absolute locks forbid obtaining/printing/storing it.
- → **BLOCKED_FIREBASE_CONSOLE_ACCESS** for registration → the T+0…T+72 checkpoints cannot begin.

## Baseline captured (for when the window later starts)
- server UTC 2026-08-05T06:01Z · build 0.1.6+7 · SM-A055F/Android 14 · debug-sideloaded channel.
- mYGira Pro (cohort 4e5a9f33bd) · meal 1 · workout 1 · scan 1 · brainVersion 27 ·
  profile updatedAt 1785873426.
- Enforcement OFF (App Check / Firestore / Storage); live%/shadow% 0; beta 2.

## Checkpoints (all pending)
| Checkpoint | Verified | Invalid | Missing | Fetch-fail | Callable OK | Crash | App-Check errors |
|---|---|---|---|---|---|---|---|
| T+0 / +6 / +24 / +48 / +72 | NOT_STARTED | — | — | — | — | — | — |

No metrics are fabricated. Per-function App Check telemetry = NOT_TRACKED (console aggregate only).

## To start (owner action)
Owner registers the SM-A055F debug token in the Firebase Console (label `SM-A055F-QA-2026`), confirms
`DEBUG_TOKEN_REGISTERED=true`, then a 72h non-enforcing observation begins (enforcement stays OFF).
