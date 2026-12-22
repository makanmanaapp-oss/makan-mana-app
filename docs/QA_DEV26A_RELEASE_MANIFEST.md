# QA-DEV26A Release Manifest

Generated 2026-08-21 from the currently mixed working tree. This is an
inventory and release-selection aid only; it stages, commits, deploys, or
deletes nothing.

## Gate rule

`A` and `C` are the client candidate and its required test evidence. `B` is
still empty for local backend source files: the mixed tree cannot prove that
any current backend source is deployed. QA-DEV26B separately verified the
active production Firestore rules release, recorded below; that verification
does not promote an untraceable local `F` file into `B`.

| Class | Count | Meaning |
| --- | ---: | --- |
| A | 48 | Client candidate required by approved DEV25B/DEV25C/DEV25D/DEV26A/DEV26B work |
| B | 0 | Current backend confirmed already deployed |
| C | 46 | Required test or golden candidate |
| D | 182+ | Documentation only; all `docs/**` and `review/**` remain non-product files |
| E | 6 groups | Backups, QA fixtures, diagnostic images/reports and helper scripts — exclude |
| F | 50+ | Backend/rules/index candidates and untraceable historic work — manual review |

## A — release-required client

All rows below belong in the client source set; `Prod AAB` says whether the
file itself belongs in a production AAB. “Approved area” is based only on the
named QA scope, not on an inferred git history.

| Path(s) | Why required / approved area | Prod AAB | Backend deployed |
| --- | --- | --- | --- |
| `android/app/build.gradle.kts`; `android/app/src/main/AndroidManifest.xml`; `android/app/src/main/kotlin/com/makanmana/makan_mana/MainActivity.kt` | Android notification/channel and QA-flavour client integration; DEV25B/DEV25C | Yes | N/A |
| `android/app/src/main/res/drawable/ic_stat_makanmana.xml` | Notification icon used by client | Yes | N/A |
| `android/app/src/qa/google-services.json` | QA flavour configuration only | No — QA only | N/A |
| `pubspec.yaml`; `pubspec.lock` | Required dependency resolution for current client | Yes | N/A |
| `lib/app/localization/app_localizations.dart` | MakanMana branding, Activity copy and DEV26A Malay/CJK/Tamil copy | Yes | N/A |
| `lib/app/router.dart`; `lib/features/shell/app_shell.dart` | Global main-navigation swipe and retained shell; DEV25C | Yes | N/A |
| `lib/core/constants/app_colors.dart`; `lib/core/constants/app_constants.dart`; `lib/features/home/home_palette.dart` | Bright theme / compact visual system; DEV25B | Yes | N/A |
| `lib/core/models/makanmana_user_context.dart`; `lib/core/providers/makanmana_user_context_provider.dart` | Profile/Fit context used by client | Yes | N/A |
| `lib/core/providers/location_context_provider.dart`; `lib/core/services/location_service.dart`; `lib/core/location/malaysia_state_resolver.dart`; `lib/core/location/malaysia_state_hero_voice.dart` | Live location and Malaysia state presentation; approved location-client area | Yes | N/A |
| `lib/core/services/cloud_suggestion_service.dart`; `lib/features/suggestions/suggestion_repository.dart`; `lib/features/taxonomy/taxonomy_data.dart` | Algo2/Spin/Explore client inputs | Yes | N/A |
| `lib/features/home/home_screen.dart`; `lib/features/home/home_local_hero.dart`; `lib/features/explore/explore_screen.dart`; `lib/features/restaurant/restaurant_detail_screen.dart` | Home, local hero, compact Search and Explore experience | Yes | N/A |
| `lib/features/history/history_screen.dart` | DEV26B History edge-swipe handoff to the retained global shell pager | Yes | N/A |
| `lib/features/profile/profile_screen.dart`; `lib/features/settings/settings_screen.dart` | Profile redesign and locale entry point | Yes | N/A |
| `lib/features/groups/group_hub_screen.dart` | Group redesign client | Yes | N/A |
| `lib/core/notifications/notification_destination.dart`; `lib/features/notifications/notification_model.dart`; `lib/features/notifications/notification_providers.dart`; `lib/features/notifications/notification_screen.dart`; `lib/features/notifications/activity_filter.dart`; `lib/features/notifications/notification_preferences.dart`; `lib/features/notifications/notification_settings_provider.dart`; `lib/features/notifications/notification_settings_screen.dart` | Notification Activity, routing, filters and preferences; DEV25C/DEV26 | Yes | Requires parity |
| `lib/core/services/social_service.dart`; `lib/features/social/comment_sheet.dart`; `lib/features/social/compose_sheet.dart`; `lib/features/social/food_profile_screen.dart`; `lib/features/social/post_card.dart`; `lib/features/social/social_providers.dart`; `lib/features/social/social_time.dart`; `lib/features/social/checkin_place.dart`; `lib/features/social/checkin_place_service.dart`; `lib/features/social/feed_poll_card.dart`; `lib/features/social/poll_form.dart` | Threads composer, social timestamps/check-in and Feed Poll client | Yes | Requires parity |

Excluded from A: `lib/core/services/notification_qa_fixture_service.dart` is a
QA fixture, and `lib/core/services/*pre-server-prepare.bak` are backups.

## B — release-required and already deployed backend

None confirmed. The deployed function names are checked separately, but a
function-name listing is not source/hash parity proof.

## C — tests and goldens required with the candidate

| Path(s) | Why required / task | Prod AAB | Backend deployed |
| --- | --- | --- | --- |
| `test/explore_pagination_controller_test.dart`; `test/location_consistency_test.dart`; `test/location_service_test.dart`; `test/malaysia_state_resolver_test.dart`; `test/home_local_hero_voice_test.dart` | Explore/location client regression | No | N/A |
| `test/main_navigation_pager_test.dart`; `test/history_edge_swipe_handoff_test.dart`; `test/notification_activity_test.dart`; `test/notification_screen_widget_test.dart`; `test/notification_settings_test.dart`; `test/social_profile_test.dart`; `test/social_timestamp_test.dart` | DEV25C navigation/social regression plus DEV26B History edge handoff | No | N/A |
| `test/checkin_place_test.dart`; `test/feed_poll_test.dart`; `test/group_image_test.dart` | Social, Feed Poll and group client regression | No | N/A |
| `test/home_food_hero_carousel_test.dart`; `test/home_layout_order_test.dart`; `test/home_redesign_viewport_test.dart`; `test/profile_redesign_test.dart`; `test/typography_qa_test.dart`; `test/subscription_billing_test.dart` | Home/profile/branding/billing and DEV25D stabilisation | No | N/A |
| `test/goldens/home_normal412_s10_bright.png`; `test/goldens/home_normal412_s10_dark.png`; `test/goldens/home_normal412_s13_bright.png`; `test/goldens/home_normal412_s13_dark.png`; `test/goldens/home_scrolled_normal_bright.png` | Accepted Home visual baselines | No | N/A |
| `test/goldens/home_small360_s10_bright.png`; `test/goldens/home_small360_s10_dark.png`; `test/goldens/home_small360_s13_bright.png`; `test/goldens/home_small360_s13_dark.png` | Accepted compact Home visual baselines | No | N/A |
| `test/goldens/home_large430_s10_bright.png`; `test/goldens/home_large430_s10_dark.png`; `test/goldens/home_large430_s12_bright.png`; `test/goldens/home_large430_s12_dark.png`; `test/goldens/home_small320_s10_bright.png`; `test/goldens/home_small320_s10_dark.png`; `test/goldens/home_small320_s12_bright.png`; `test/goldens/home_small320_s12_dark.png` | Added large/small Home visual baseline coverage | No | N/A |
| `test/goldens/profile_normal412_s10_bright.png`; `test/goldens/profile_normal412_s10_dark.png`; `test/goldens/profile_normal412_s13_bright.png`; `test/goldens/profile_normal412_s13_dark.png`; `test/goldens/profile_small360_s10_bright.png`; `test/goldens/profile_small360_s10_dark.png`; `test/goldens/profile_small360_s13_bright.png`; `test/goldens/profile_small360_s13_dark.png` | Accepted profile visual baselines | No | N/A |

## F — manual review required before any selection

The following are potentially release-relevant, but neither their introduction
nor deployed parity can be demonstrated from this mixed tree. Do not add them
to a release selection until individually reviewed.

* `firestore.rules`; `firestore.indexes.json`; `functions/package.json`.
* All modified `functions/src/**` files shown by `git status`.
* All untracked backend candidates: `functions/src/callable/{feedPoll.ts,notificationPreferences.ts,searchCheckinPlaces.ts}`; `functions/src/domain/billing/billingNotifications.ts`; all `functions/src/domain/feedPoll/**`; all `functions/src/domain/notifications/**`; `functions/src/scheduled/notificationBroadcast.ts`; `functions/src/services/mealReminderSchedule.ts`; `functions/src/triggers/controlCenterNotificationAdminBridge.ts`.

## QA-DEV26B production Rules verification

Read-only verification on 2026-08-21 found the active production release
`projects/makanmana-c59f3/releases/cloud.firestore`, pointing to ruleset
`projects/makanmana-c59f3/rulesets/d1ce4659-7439-40d9-89a4-16f1371ef91e`
(updated `2026-08-20T19:29:52.899564Z`). The downloaded active source has
SHA-256 `918FD45C08F7F5AF235083692531273FA1FA3935702B01A229918A719D812BCB`.
It is intentionally not compared for a full-tree match with the mixed local
rules file.

The active source enforces the required live behaviour: owner-only user and
fitness/brain profile reads; client-immutable plan/subscription fields;
owner-only notification reads and read/open updates; visibility-controlled
social posts; server-only direct post/poll-vote writes; signed-in public
profile/follow reads with server writes; member-restricted private group,
member, poll/status and invite access; and Tong-Tong group-bill access only
for listed participants (with host creation/deletion and participant-scoped
settlements).

QA-DEV26B also fixes the History nested-pager gesture conflict without
altering its internal four-tab swipe: only 52 logical-pixel screen edges
handoff a drag beyond 72 logical pixels to the retained shell (left: Explore;
right: Profile). Centre drags remain owned by the History TabBarView.

## D/E — non-product files and suspicious/unrelated WIP

* D: `docs/localization/fit_zh_ta_review.md`, every untracked `docs/**` item,
  and every untracked `review/**` item are documentation/review evidence only.
* E: `firestore.rules.SUSPECT_BACKUP`, `firestore.rules.prebilling-20260813.bak`,
  `lib/core/services/mock_purchase_service.pre-server-prepare.bak`,
  `lib/core/services/purchase_service.pre-server-prepare.bak`, all
  `test/failures/**`, all `reports/**`, `functions/mm_setup.cjs`, and
  `scripts/update_makanmana_qa.ps1` are excluded from a release source set.
* E: `functions/src/callable/createNotificationFixture.ts`,
  `functions/src/callable/createNotificationQaFixture.ts`, and
  `lib/core/services/notification_qa_fixture_service.dart` are QA-only fixture
  paths. They must not be deployed or shipped unless separately approved.

## Untracked-file audit

The working tree contains **723** untracked paths at audit time: 182 under
`docs/**`, 403 under `reports/**`, 84 under `test/**`, 16 client/Android paths,
and 33 backend/rules paths. The individually actionable client, test and
backend paths are enumerated above; the remaining documentation, report and
failure-artifact paths are deliberately grouped by their exact path classes
below because they cannot enter either an AAB or a backend deployment.

Untracked product candidates are explicitly recorded above under A, C or F.
All remaining untracked paths fall under the exact directory classes below:

| Exact path class | Classification | Release action |
| --- | --- | --- |
| `docs/**/*.md`, `docs/evidence/**`, `review/**` | D | Keep as evidence; exclude from app/backend release selection |
| `reports/**` | E | Diagnostic/history output; exclude |
| `test/failures/**` | E | Golden-test failure artifacts; exclude |
| `firestore.rules*.bak`, `firestore.rules.SUSPECT_BACKUP`, `*pre-server-prepare.bak` | E | Backup; exclude |
| `functions/src/**` not listed in B | F | Review deployed parity first |
| `android/app/src/qa/google-services.json` | A, QA-only | Required for QA build only; never production AAB |

No file was deleted, staged, committed, stashed, reset, or deployed while
producing this manifest.
