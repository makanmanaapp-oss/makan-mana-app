# Phase 2.15A-D — Calorie Scan Controlled Deployment

Security hardening + controlled production deploy of the Phase 2.15A remediation. No Algorithm 2
scoring / mood / AI-Brain / rollout / membership change. No Play upload. Wave_2 not activated.

## What deployed
| Target | Before | After | Change |
|---|---|---|---|
| Cloud Function `saveScanMeal` | (none) | **savescanmeal-00001-qek** | created |
| Cloud Function `scanCalories` | scancalories-00005-kix | **scancalories-00006-mah** | updated (log sanitization) |
| Firestore rules | — | released **2026-08-04T16:26Z** | `users/{uid}/scan_saves/{actionId}` explicit deny |

- Project **makanmana-c59f3**, region **asia-southeast1**, Node 22 (2nd gen).
- Commands: `firebase deploy --only functions:saveScanMeal,functions:scanCalories --project
  makanmana-c59f3` then `firebase deploy --only firestore:rules --project makanmana-c59f3`.
- Deploy timestamp (server): functions **2026-08-04T16:26:44–46Z**, rules **2026-08-04T16:26Z**.
- Build source commit: **N/A** (working directory is not a git repository).
- **No unrelated functions deployed** (only the two named).
- `saveScanMeal`: `onCall` (auth-gated callable, **not** raw `onRequest`/HTTP), timeout 30s, 256MiB.

## Security hardening in this deploy
1. **Firestore rules** — explicit deny of client create/read/update/delete/list on
   `users/{uid}/scan_saves/**` (idempotency records are Admin-SDK-only). Proven by rules-emulator
   tests (unauthenticated, UID-owner, and cross-UID all denied; existing `meals` subcollection
   still works for its owner).
2. **actionId validation** — server rejects anything not matching `^[A-Za-z0-9_-]{8,128}$` before
   the transaction (no slash / dot-path / whitespace / control / Unicode / over/under-length). The
   UID is taken from `request.auth.uid` only; the client cannot supply a target UID.

## Pre-deploy gate (all PASS)
- functions build/typecheck: clean
- backend unit tests: **772 PASS**
- idempotency emulator tests: **4 PASS**
- rules emulator tests: **4 PASS**
- Flutter tests: **747 PASS** (unchanged from 2.15A — no client change this phase)
- localization: typography_qa_test PASS (1530)
- static analysis: clean

## Post-deploy smoke (Part H)
- **Unauthenticated `saveScanMeal`** → HTTP **401 UNAUTHENTICATED** ("Sila log masuk dahulu.").
  No meal/event/metric created (probe menuName `x` count = 0).
- **Authenticated Free/Pro/malformed/actionId probes + direct prod scan_saves client access** →
  `BLOCKED_SAFE_AUTH_PROBE` (no pre-existing safe authenticated-replay harness; a privileged
  harness was **not** built). These paths are proven by the deployed code + emulator tests:
  Pro-gate (`plan!=="pro"→PRO_REQUIRED`), payload/actionId validation, and the rules deny are the
  exact code/rules now in production.

## Client
- QA build `0.1.4+5` (debug) built and installed on the designated device only (see client-build
  report). The client save path calls the now-deployed `saveScanMeal`; functions were deployed
  **before** the client build, per the required ordering.
