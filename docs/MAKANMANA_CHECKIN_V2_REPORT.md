# MAKANMANA CHECK-IN V2 REPORT

Status: **BLOCKED — deployment and end-to-end production/device validation remain intentionally pending approval.**

## Scope delivered

- Replaced the Check-in restaurant field with a 300 ms debounced searchable picker.
- Search order is MakanMana shared place data (`place_details`, with canonical alias resolution where available), then Google Places Text Search, then explicit manual selection.
- Stale search replies are discarded with a request token. Queries shorter than two characters do not call the backend.
- Selected results auto-fill the coarse area/address label. Manual entries are visibly marked unverified and carry no global place ID.
- Check-in posts now keep a server-derived binding: canonical-or-provider place ID, Google provider ID, name, coarse address/area, public place coordinates, provider, source, verification, and manual status.
- The backend re-resolves every non-manual selected place from trusted server data. Client-supplied names, verification flags, addresses, and coordinates are never trusted.
- A selected place is clickable in the feed to open its restaurant profile; the directions action opens Google Maps with the trusted Google Place ID where available. Manual entries use a name/address Maps query.
- Added BM, English, Chinese, and Tamil copy for picker status and directions.

## Audited architecture and changed paths

| Layer | Paths | Result |
|---|---|---|
| Composer | `lib/features/social/compose_sheet.dart`, `lib/features/social/checkin_place.dart`, `lib/features/social/checkin_place_service.dart` | Picker, debounce, selection/manual state, payload. |
| Client transport | `lib/core/services/social_service.dart` | Sends `checkinPlace` only to the existing callable. |
| Search backend | `functions/src/callable/searchCheckinPlaces.ts`, `functions/src/services/placesService.ts`, `functions/src/index.ts` | Shared-first search, Google fallback, cache to `place_details`. |
| Feed/profile/map | `lib/features/social/post_card.dart`, `lib/features/restaurant/restaurant_detail_screen.dart`, `lib/app/router.dart` | Clickable place profile and directions. |
| Integrity | `functions/src/callable/createFeedPost.ts` | Resolves verified binding server-side; preserves immutable `createdAt`. |
| Copy/tests | `lib/app/localization/app_localizations.dart`, `test/checkin_place_test.dart` | Four-language copy and binding contract tests. |

## Security and data behavior

- Canonical collections remain server-only. The new callable reads through Admin SDK and only returns the small picker snapshot needed by the mobile UI.
- `place_details` remains client read-only; `feed_posts` remains client create/update denied. No Firestore rule change is needed.
- Google fallback caches a public place snapshot into `place_details`; it does not create a canonical registry record or alias.
- Manual fallback is `provider=manual`, `verified=false`, `isManualPlace=true`, with null global/provider IDs.
- `createdAt` is still written once by `createFeedPost`; check-in place work writes no timestamp migration and does not alter social ordering/ranking/privacy algorithms.

## Verification completed

- `flutter analyze` on every changed Flutter path: passed with no issues.
- `flutter test test/checkin_place_test.dart test/social_timestamp_test.dart test/widget_test.dart`: **50 passed**.
- `npm run build` and `npm run test:build` in `functions`: passed.
- Debug APK built successfully and installed on connected Samsung SM-A055F (Android 14): `build/app/outputs/flutter-apk/app-debug.apk`.
- No Firestore rules changes were made or deployed.

## Required deployment, deliberately not run

The new app UI depends on these two function revisions:

```powershell
firebase deploy --only "functions:searchCheckinPlaces,functions:createFeedPost" --project makanmana-c59f3
```

Prerequisite: the existing `GOOGLE_MAPS_API_KEY` Functions secret must remain available to the deployed functions. This command does **not** deploy rules or indexes.

## Remaining closeout

1. Approve the narrow two-function deployment above.
2. On the Android device, verify a shared result, a Google fallback result, manual fallback, area autofill, post creation, profile tap, directions, and persistence after restart.
3. Confirm the resulting Firestore check-in document uses server-derived fields and retains its original `createdAt` after any subsequent social action.

