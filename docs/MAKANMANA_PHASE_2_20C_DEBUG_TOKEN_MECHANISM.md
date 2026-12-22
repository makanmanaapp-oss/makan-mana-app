# Phase 2.20C — App Check Debug Token Mechanism (dev-only, secure)

**Enforcement stays OFF.** No scoring/rollout/entitlement/mood/AI-Brain/Fit change.

## Mechanism
`lib/core/security/app_check_bootstrap.dart` (`_realActivate`) now supplies the Android debug
provider's token from a **compile-time secure env var**:

- `AndroidDebugProvider(debugToken: token)` where
  `token = const String.fromEnvironment('APP_CHECK_DEBUG_TOKEN')` (empty → `null` → SDK auto-generates
  the device's own token).
- **DEBUG builds only.** Release/profile use `AndroidPlayIntegrityProvider()` with **no debug token
  and no fallback** (`providerFor` is build-mode authoritative; verified by 16 tests incl.
  "release build NEVER selects the debug provider").
- The token is **never** hardcoded, logged, committed, or placed in diagnostics
  (test: "bootstrap source has no hardcoded debug token", "debug diagnostics contain no token/uid").

## How the owner supplies the token (secretly)
Set the token ONLY as an environment variable, then build — the value never appears in source or in
command output when referenced as `$env:...`:

PowerShell (Windows):
```
$env:APP_CHECK_DEBUG_TOKEN = "<paste the Firebase-registered token here>"
flutter build apk --debug --dart-define=APP_CHECK_DEBUG_TOKEN=$env:APP_CHECK_DEBUG_TOKEN
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```
bash:
```
export APP_CHECK_DEBUG_TOKEN="<...>"
flutter build apk --debug --dart-define=APP_CHECK_DEBUG_TOKEN="$APP_CHECK_DEBUG_TOKEN"
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

Alternative (device auto-token, no value needed): build without the define; the app auto-generates a
device-local token (stored only on-device) and logs it once — register **that** token in the Firebase
Console. Either path keeps the token out of source/repo.

## Safety
- `.gitignore` extended so `*.appcheck.env` / `appcheck_debug_token*` can never be committed.
- Release path unchanged (Play Integrity only). Enforcement remains OFF.
- After QA, the owner can revoke the token in the Firebase Console (App Check → Manage debug tokens).

## Verify (on device)
Reopen the debug build → run getSuggestions → the Cloud Logging
"Allowing request with invalid AppCheck token because enforcement is disabled" warning should
**disappear** (token now verified/debug), while enforcement stays OFF.
