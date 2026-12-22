# Phase 2.20 — App Check Test Matrix (for a LATER controlled build)

No forged tokens. Tests to run when a metrics/enforcement build exists.

| # | Scenario | Expected (metrics mode) | Expected (enforced) |
|---|---|---|---|
| 1 | Debug build + registered debug token | verified | allowed |
| 2 | Debug build WITHOUT registered token | unverified (logged) | rejected |
| 3 | Play-distributed internal/closed build | verified via Play Integrity | allowed |
| 4 | Valid authenticated user | verified | allowed |
| 5 | Unauthenticated request | auth fails first (unaffected by App Check) | auth-reject |
| 6 | Missing App Check token | unverified (logged) | rejected |
| 7 | Invalid token | unverified (logged) | rejected |
| 8 | Expired token | refresh then verified | allowed after refresh |
| 9 | Free account | verified (same as any) | allowed |
| 10 | Pro account | verified | allowed |
| 11 | Owner/internal | verified | allowed (keep QA access) |
| 12 | Legacy non-beta | verified | allowed (App Check ⟂ rollout) |
| 13 | Offline token cache | cached token used / graceful | graceful (no crash) |
| 14 | Token refresh | new token obtained | seamless |
| 15 | App upgrade | re-attest on new version | allowed |
| 16 | Account switch | token unchanged (device-bound) | allowed |
| 17 | Unsupported device (Play Integrity) | unverified | rejected → needs fallback/min-version |

Client-side automated tests already exist: `test/app_check_bootstrap_test.dart` (provider
separation, no-token-leak, localized errors) — 16 PASS.
