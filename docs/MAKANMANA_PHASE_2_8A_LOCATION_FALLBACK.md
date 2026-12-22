# Phase 2.8A — Honest Location Fallback Disclosure

Client-side fix (no deploy, no new build). Fixes the Phase 2.8 finding: when
location permission is denied / unavailable, the app showed default-fallback (KL)
results under "Around your location", implying the user's real current location.

## Root cause
Home ([home_screen.dart](../lib/features/home/home_screen.dart)) and Explore
([explore_screen.dart](../lib/features/explore/explore_screen.dart)) chose the
location label from `locationName ?? 'yourArea'` **without checking the location
source**. When there are no coordinates (`source='none'` → server uses KL default),
the label still read "Around your location".

## Location-source model (shared, single source of truth)
[lib/core/location/location_display.dart](../lib/core/location/location_display.dart):
`LocationDisplayKind { deviceOrStored, manual, defaultFallback }`
- `resolve({lat, manualName})` — pure resolver used by all surfaces.
- `deviceOrStored` (real coords) → label `yourArea` ("Around your location") ALLOWED.
- `manual` (name set) → label `near` + area name.
- `defaultFallback` (no coords, no manual) → label `locDefaultArea`
  ("Around KL (default location)"), notice `locFallbackNotice`
  ("Location unavailable. Showing suggestions around Kuala Lumpur."),
  and `allowsCurrentLocationClaim=false`.

Does NOT change fallback coordinates or fallback policy — only the disclosure.

## UI implementation
- **Home**: location chip label uses `LocationDisplay.resolve(lat: ctx.currentLat,
  manualName: ctx.locationName)`. Fallback → "Around KL (default location)".
  The chip is already tappable → "choose area" action exists.
- **Explore**: `_buildNearLocationLabel` uses the shared resolver; on fallback it
  appends a non-blocking notice (`locFallbackNotice`), muted, max 2 lines,
  theme-aware (`context.mm`), no overflow, no debug terms, no raw `noClientCoords`.
- Existing recommendation results remain visible (fallback pool unchanged).

## Recovery
When permission/service is restored, `locationContextProvider` re-resolves GPS →
`ctx.currentLat` becomes non-null → resolver returns `deviceOrStored` → fallback
notice removed automatically (no reinstall; reactive via provider watch).

## Account-switch safety
`resolve()` is a pure function of the current account's `(lat, manualName)`. On
`currentUidProvider` change, `makanManaUserContext` is cleared + reloaded
([app.dart:28](../lib/app/app.dart#L28)), so account A's fallback state cannot
populate account B. Verified by test 7 (pure resolver) + existing account-switch
invalidation.

## Localization (4 languages)
New keys `locDefaultArea`, `locFallbackNotice`, `chooseArea` added to ms/en/zh/ta.
zh/ta are **machine-translated, pending native review** (marked in-file). No
hard-coded visible strings. `enableLocation` + `near` already existed in 4 langs.

## Tests
- `test/location_display_test.dart` (11 tests): resolver states, denial, service-off,
  manual, recovery, account-switch purity, 4-language key presence, honest-string checks.
- `test/typography_qa_test.dart` updated: msKeys 1509 → 1512 (+3 keys × 4 langs).
- Flutter suite **729 pass**; `flutter analyze` (changed files) clean.

## No production change
No Functions deploy (getSuggestions 00031-cip, getNearbyPlaces 00018-qin unchanged),
no app build/upload, no Play upload. Beta 2 members, live%/shadow%=0, App Check OFF.
