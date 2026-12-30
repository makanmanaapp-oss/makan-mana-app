# Step 6: Flutter own-data reads and Explore map

Step 6 connects a new Flutter read surface to the Step 4 public RPC contract.
It is source implementation and local verification, not a production cutover.
The default Explore route still opens the existing screen. The new path requires
the explicit compile-time `MM_OWN_DATA_EXPLORE=true` flag and valid public config.
Enabled but invalid configuration shows an unavailable state without loading the
old providers as a fallback. No actual project credentials are embedded.

## Implemented behaviour

- `HttpOwnDataRepository` uses HTTPS public PostgREST area/detail RPCs with a
  publishable key, an 8-second deadline, abortable requests, no redirects, and
  a one-MiB response limit including chunked bodies. It retains only typed public
  fields. Invalid identities, coordinates, status values and malformed responses
  fail closed. It does not call Google, Firebase or a stale data cache.
- Viewport search follows the existing one-degree/100-row API limits. The UI
  requests 50 rows at a time in canonical-ID keyset order, matching PostgreSQL
  UTF-8 C collation, and caps one map session at 300 displayed places. A changed
  viewport clears its previous rows and cursor. Explore searches by itself once
  for the first area, after the user chooses an area or My location, and after a
  filter or food picture is tapped. Moving the map by hand does not issue an
  outlet search: the user presses Search this area. Basemap tile traffic
  still occurs when the native map is moved.
- A shop without its own photo shows one of twenty template pictures chosen from
  its category and name (`lib/core/utils/shop_picture.dart`, files in
  `assets/images/shop_types/`). They were made with an image generator for this
  app, contain no brand or person, and are labelled as illustrations in the UI
  and for screen readers. A picture never states what a shop sells: shops that
  say they are vegetarian get the picture without meat.
- A MapLibre canvas loads OpenFreeMap's Liberty style. Only public own-data rows
  create red outlet pins. Basemap labels remain external cartography; they are
  not imported, treated as registered merchants, or used as recommendation data.
  The attribution control and a visible OpenStreetMap/OpenMapTiles/OpenFreeMap
  credit remain available. Native style failure has an explicit retry state.
- Pin/list selection fetches detail again. Withdrawal removes the old pin;
  reviewed location/name changes update it or remove it from the old viewport.
  An API failure is displayed as unavailable, separately from withdrawal.
  Opening hours and ratings are not invented. Menu, photos, certification
  evidence, directions and legacy restaurant actions remain later contracts.
- GPS is requested only by the My location button. Only a live result is used
  for recentering; a last-known fallback is not labelled as current location.
  Repeated requests can recenter at the same coordinates. Account changes
  recreate the session, cancel its UI timer and ignore old GPS/query/detail work.
- Malay, English, Chinese and Tamil labels are included. The map controls/list
  use one scrollable layout for small viewports and large text. Panning the
  native map consumes its gestures; bottom navigation and swipes outside the
  map retain the existing shell behaviour.

Map browsing does not issue a primary recommendation, consume a 26-hour cooldown,
or write rejection/meal history. The existing recommendation issuer and memory
remain authoritative. The server Functions, SQL overlay and Step 5 baseline
migration bytes are unchanged.

## Verification

Flutter 3.44.4 / Dart 3.12.2 were used with the exact existing dependency versions.
Three pinned packages were added: maplibre_gl, maplibre_gl_platform_interface and
maplibre_gl_web 0.27.1. The existing http 1.6.0 dependency is now direct. No existing
package version changed. Flutter >=3.29 is declared; the dependency graph requires
Dart >=3.7, while the app's existing Dart language-version floor is preserved.

The analyzer reports no issues. The selected regression run passes 240 tests with
zero failures/skips, including 33 new own-data tests plus the existing Explore,
navigation, recommendation delivery, location, account-isolation and detail tests.
Widget tests substitute a deterministic map renderer: they exercise actual
screen/controller/repository wiring without claiming a native map render.
The style URL follows the official OpenFreeMap quick-start guide. A request
from this workspace returned HTTP 403, so remote style parsing and tile
availability were not verified. No native-render or basemap availability pass
is claimed; test the actual phone/network before enabling rollout.

This workspace resumed from an older snapshot during implementation. Step 3's
Git bundle and Step 4/5 patches restored the exact Step 5 commit
`92ed121040386fd1355381d501ef6bcd602f0e15`. All 1,207 source files were independently
matched to its saved SHA-256 manifest before work continued.

An initial SDK startup was rejected by automatic review because Flutter's Azure
bot detection attempted instance-metadata access. Inspection of the verified
official SDK showed that standard `CI=true` short-circuits that probe. All
subsequent SDK checks used CI mode. No instance-metadata response or credentials
were collected. Package archives were independently checked against their
published lockfile hashes, then resolved offline. A separate SDK copy avoided
contention with the earlier stalled tool processes.

## Build and rollout gates

The native MapLibre plugin is part of the build even when the feature flag is
off. Its Android build requires JDK 21 and API 36; iOS requires 13+. Existing app
Java/Kotlin bytecode targets were not changed. The plugin also brings transitive
Google Play base/location libraries; this checkpoint does not remove all Google
dependencies or retire Google Places/Firebase. No paid map provider key is added.

No new Android/iOS binary was built for Step 6. Native rendering, native gesture
handoff, actual device behaviour, hosted PostgREST/Auth, native PostgreSQL races,
large-volume query performance and live merchant publication E2E remain pending.
The Step 3 APK predates this code and cannot validate the map feature. GitHub CI
was updated but not pushed/run. No live schema/record/deployment/billing change
or new paid infrastructure was made.

## Continue on PC

Read OWN_DATA_STEP6_PC_WORK_PROMPT.md. Complete the native database/API gates and
native build/device verification before enabling the map for users. Copy
config/own_data_qa.example.json to an ignored local file and replace the reserved
dummy origin/key only after a reviewed deployment exposes the own-data RPCs.
Pass that file with `--dart-define-from-file=...` when explicitly testing the QA
flavor. A service/secret key is rejected by the client. Do not use the compile-only
Firebase fixture for a release or force-push reconstructed history over the
original repository.
