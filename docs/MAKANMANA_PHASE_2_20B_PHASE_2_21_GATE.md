# Phase 2.20B — Phase 2.21 Entry Gate

## Gate result: NOT READY
`READY_FOR_PHASE_2_21` requires: debug token registered · verified/debug attestation observed · 72h
observation complete · stable requests · no App-Check crash · no privacy leak · no enforcement
rejection · no config drift · Play-Integrity limitation documented.

Status of each:
- debug token registered → **NO (BLOCKED_FIREBASE_CONSOLE_ACCESS)**
- verified/debug attestation observed → **NO** (token unregistered → unverified, request still allowed)
- 72h observation complete → **NO (HOLD_METRICS_WINDOW_INCOMPLETE)**
- stable requests → yes (getSuggestions served; app healthy, 2.20A)
- no App-Check crash → yes
- no privacy leak → yes (NO_EXPOSURE_FOUND; no token/UID/GPS/image logged)
- no enforcement rejection → yes (enforcement OFF; 0 rejections)
- no config drift → yes (all revisions + flags unchanged)
- Play Integrity limitation documented → yes (BLOCKED_PLAY_CONFIGURATION, 2.20/2.20A)

## Recommendation
**HOLD_DEBUG_TOKEN_UNVERIFIED** (root cause **BLOCKED_FIREBASE_CONSOLE_ACCESS**) **+
HOLD_METRICS_WINDOW_INCOMPLETE.**

## To reach READY_FOR_PHASE_2_21 (owner-gated)
1. Owner registers the SM-A055F debug token in Firebase Console (label `SM-A055F-QA-2026`).
2. Reopen 0.1.6+7, confirm the device now reports verified/debug (not solely invalid).
3. Run the 72h non-enforcing observation (enforcement stays OFF) with the 2.20B checkpoints.
4. Then re-evaluate the 2.21 gate.
