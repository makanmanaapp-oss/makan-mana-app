# Phase 2.20A — App Check Observability (metrics-only)

## Privacy-safe classification (validated)
- **Client activation** (`AppCheckStatus`): state ∈ {notStarted, ready, monitoringUnavailable,
  unsupportedPlatform, failed}; provider ∈ {debug, playIntegrity, none}; `reasonCode` safe-only
  (e.g. `activation_failed`) — **never** exception text/token. Test: "debug diagnostics contain no
  token/uid".
- **Per-request token state** (server-side, monitoring): the Functions runtime logs
  "Allowing request with invalid AppCheck token because enforcement is disabled" → observable
  VERIFIED vs UNVERIFIED signal; the Firebase **App Check console** shows verified/unverified request
  rates while the SDK is active.

## Allowed diagnostic fields (only)
function name · app version · versionCode · platform · **build channel** · masked cohort · auth-present
boolean · App Check classification (VERIFIED/UNVERIFIED/MISSING/INVALID/EXPIRED/DEBUG/UNKNOWN/
TOKEN_FETCH_FAILED) · result category · latency bucket · sanitized reason code.

## Never recorded
raw token · token prefix/suffix/length · full UID · exact GPS · request body · image/base64 · health
· payment. (Verified across 2.15A-D log sanitization + this bootstrap test.)

## Current observability = PARTIAL (sufficient for metrics-only)
Present: App Check console metrics + Cloud Logging monitoring warnings. Not yet: custom per-function
structured App Check metric events with version/channel breakdown (a future, non-blocking
enhancement). No historical enforced metrics are fabricated (App Check was never enforced).
