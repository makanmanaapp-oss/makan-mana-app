# Phase 2.20A — Play Integrity Precheck (no false proof)

| Item | State |
|---|---|
| Android app registered in Firebase | yes (project makanmana-c59f3) |
| Package match | yes (`com.makanmana.apps`) |
| Release signing cert / SHA-256 | **NOT_VERIFIABLE_FROM_CLI** (needs Firebase/Play console) |
| Play Console project linkage | **NOT_VERIFIABLE_FROM_CLI** |
| Play App Signing active? | **NOT_VERIFIABLE_FROM_CLI** |
| Internal testing track ready | not set up (no Play upload yet) |
| Closed testing track ready | not set up |
| Current build | **debug-signed sideloaded** — Play Integrity CANNOT attest |
| Must upload a Play build before attestation | **YES** |

**Play Integrity proof is NOT claimed** — it cannot be proven from a debug-signed sideloaded APK.
A Play internal/closed build must be uploaded (with SHA/App-Signing configured) before Play
Integrity tokens verify.

**Result: BLOCKED_PLAY_CONFIGURATION** for Play Integrity. **Do NOT upload** to Play Console unless
explicitly authorized by the owner. The debug-metrics path is independent and ready now.
