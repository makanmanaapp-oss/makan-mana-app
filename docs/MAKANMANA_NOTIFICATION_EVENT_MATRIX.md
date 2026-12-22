# MakanMana Notification Event Matrix

Prompt 2 wires only authoritative social and group producers to the shared
contract. Each production row below calls `createNotification()` through the
server-only producer guard; no producer writes `users/{uid}/notifications`
directly.

**Prompt 3 / 3.1 update — FCM push is LIVE.** Push-eligible categories
(`social`, `group`, plus the `critical` allowlist) now deliver FCM push through
the single entry point `notifySafely()` → `createNotification()` →
`deliverNotificationPush()` to the recipient's ACTIVE multi-device registry
(`users/{uid}/pushDevices`, server-only). Delivery is device-level idempotent,
prunes only permanently-invalid tokens, records to `users/{uid}/push_deliveries`
with a MASKED token only, and is failure-safe (never undoes the in-app record).
Account-switch safety is authoritative: a token re-registered under a new user
disables the stale binding via a `collectionGroup(pushDevices).token` query
backed by a deployed COLLECTION_GROUP index. Push tray display uses the branded
`makanmana_activity` channel (default) / `makanmana_important` (critical, HIGH)
with a white monochrome small icon. Foreground messages do NOT post to the tray
(no `flutter_local_notifications`); taps resolve via the canonical record with an
owner gate. Status legend: **PRODUCTION VERIFIED (push)** = real push observed on
a physical device this session; **PUSH DEPLOYED — NOT LIVE VERIFIED** = producer
deployed and push-wired, single live push not individually re-driven (identical
`notifySafely` path). Tong-Tong remains CONTRACT ONLY (not push-wired).

| Producer | Event / type | Authoritative source | Recipient rule | Stable `sourceEventId` | Self suppress | Destination | In-app / push | Preference | Privacy | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Social | like / `social_reaction` | `toggleLike` transaction | post author from transaction | `reaction:{postId}:{actorUid}` | Yes | social feed | In-app + Push (FCM) | social | two-way block check; no post body | **PRODUCTION VERIFIED (push)** |
| Social | new comment / `social_comment` | `onCommentChanged` Firestore trigger | post author | `comment:{commentId}` | Yes | social feed | In-app + Push (FCM) | social | two-way block check; no comment text | **PUSH DEPLOYED — NOT LIVE VERIFIED** |
| Social | reply / `social_reply` | `onCommentChanged` Firestore trigger | parent-comment author when `parentCommentId` exists | `reply:{commentId}` | Yes | social feed | In-app + Push (FCM) | social | two-way block check; no comment text | **PUSH DEPLOYED — NOT LIVE VERIFIED (where parent ID exists)** |
| Social | follow / `social_follow` | `followUser` transaction | followed account | `follow:{actorUid}:{targetUid}` | Yes | actor profile | In-app + Push (FCM) | social | callable already rejects two-way blocks | **PUSH DEPLOYED — NOT LIVE VERIFIED** |
| Social | repost / `social_repost` | `repostFeedPost` callable | original post author | `repost:{newPostId}` | Yes | social feed | In-app + Push (FCM) | social | current callable’s privacy and two-way block checks | **PUSH DEPLOYED — NOT LIVE VERIFIED** |
| Social | quote / `social_quote` | `repostFeedPost` callable | original post author | `quote:{newPostId}` | Yes | social feed | In-app + Push (FCM) | social | current callable’s privacy and two-way block checks | **PUSH DEPLOYED — NOT LIVE VERIFIED** |
| Social | mention/share / `social_mention` | — | — | — | — | — | — | social | no authoritative mention parser or share event | **NOT AVAILABLE** |
| Groups | invite / `group_invite` | `inviteToGroup` callable | validated invitee | `group-invite:{inviteId}` | Yes | centre-only | In-app + Push (FCM) | group | two-way block check; private invite has no unsafe group route | **PUSH DEPLOYED — NOT LIVE VERIFIED** |
| Groups | invite accepted / `group_invite_accepted` | `respondGroupInvite` transaction | original inviter | `group-invite-accepted:{inviteId}` | Yes | validated group | In-app + Push (FCM) | group | two-way block check | **PUSH DEPLOYED — NOT LIVE VERIFIED** |
| Groups | role change / `group_update` | owner-only `changeGroupRole` callable | target member | `group-role:{groupId}:{targetUid}:{previousRole}:{role}` | Yes | validated group | In-app + Push (FCM) | group | role is server-authoritative; two-way block check | **PUSH DEPLOYED — NOT LIVE VERIFIED** |
| Groups | membership/settings/pin/removal | — | — | — | — | — | — | group | no per-member recipient fan-out introduced | **NOT AVAILABLE** |
| Tong-Tong | bill/payment / `tongtong_bill_created`, `tongtong_payment_request`, `tongtong_payment_updated` | — | — | — | — | no route until safe screen exists | — | tongtong | existing bill/payment writes are client-side, so no trusted producer | **CONTRACT ONLY / NOT AVAILABLE** |
| Fit | reminder / `fit_reminder` | recipient | Normally | Fit Today | Yes / later | fit | no health metric snapshot | Contract only |
| Food | meal reminder / `meal_reminder` | recipient | Normally | Fit Today | Yes / later | food | no sensitive meal data copied | Contract only |
| Reports | weekly ready / `weekly_report_ready` | report owner | Normally | Fit Today (report route later) | Yes / later | report | check report access on open | Contract only |
| Billing | subscription/trial/payment / `subscription_updated`, `trial_ending`, `payment_issue` | plan owner | `payment_issue` allowed critical | Paywall | Yes / later | billing | no receipt/payment secrets | Contract only |
| Account | security / `account_security` | account owner | Critical exception | center-only until safe target exists | Yes / later | security | minimal account event summary | Contract only |
| System | announcement/maintenance/release / `system_announcement`, `system_maintenance`, `system_feature_update` | explicit recipient selection later | N/A | approved internal link only | Yes / later | system | backend allowlist only | Contract only |
| Marketing | campaign / `marketing_campaign` | opted-in recipients later | N/A | approved internal link only | Yes / later | marketing | no audience data in record | Contract only |

All future adapters must call `createNotification`; they must not write
`users/{uid}/notifications` directly. Retries use `type + recipientUid +
sourceEventId` for deterministic de-duplication.

## Prompt 4 — user preference mapping

Canonical record: `users/{uid}.notificationPreferences` (server-only, written
via the validated `setNotificationPreferences` callable). Shape:
`{ schemaVersion, master:{inAppEnabled,pushEnabled}, <category>:{inAppEnabled,
pushEnabled}, quietHours:{quietHoursEnabled,quietHoursStart,quietHoursEnd,
timezone} }`. The policy engine resolves eligibility ONCE per notification via
`resolvePreference(prefs, category, isCritical)` = critical bypass → master →
per-category → marketing opt-in. `inAppEnabled=false` ⇒ `createNotification`
returns `suppressed_preference` (no record, no unread bell). `pushEnabled=false`
⇒ push policy `suppressed_preference` (record may still exist), never a false
`sent`/`failed`. Quiet hours suppress non-critical push only (no queue).

| Canonical category | Types | In-app pref key | Push pref key | Settings section | Default | Critical |
|---|---|---|---|---|---|---|
| social | reaction/comment/reply/mention/follow/repost/quote | `social.inAppEnabled` | `social.pushEnabled` | Social | opt-out (ON) | no |
| group | invite / invite_accepted / update | `group.inAppEnabled` | `group.pushEnabled` | Groups | opt-out (ON) | no |
| food | meal_reminder | `food.*` | `food.*` | Food & Meals | opt-out (ON) | no |
| fit | fit_reminder | `fit.*` | `fit.*` | Fit Coach | opt-out (ON) | no |
| report | weekly_report_ready | `report.*` | `report.*` | Fit Coach | opt-out (ON) | no |
| billing | subscription_updated / trial_ending / payment_issue | `billing.*` | `billing.*` | Billing & Account | opt-out (ON) | `payment_issue` only |
| account | (reserved) | `account.*` | `account.*` | Billing & Account | opt-out (ON) | no |
| security | account_security | `security.*` | `security.*` | Billing & Account | opt-out (ON) | `account_security` |
| system | announcement/maintenance/feature_update | `system.*` | `system.*` | System | opt-out (ON) | no |
| marketing | marketing_campaign | `marketing.*` | `marketing.*` | Marketing | **opt-in (OFF)** | no |
| tongtong | tongtong_* | — | — | (frozen, not user-controllable) | contract only | no |

**Critical bypass:** `payment_issue` (category billing) and `account_security`
(category security) always bypass master + category + quiet-hours per
`CRITICAL_TYPES`; a preference document can never mark any other type critical.
**Master:** `master.pushEnabled=false` suppresses ALL non-critical push;
`master.inAppEnabled=false` suppresses ALL non-critical in-app. Master OFF does
not erase stored per-category values (restored when master returns).

## Prompt 4A — independent channels + push-only records + IANA timezone

**Independent channel contract** — In-App and Push are decided separately by
`resolveNotificationPersistence(pref, pushEligibleType)`:

| In-App | Push | Result |
|---|---|---|
| ON | ON | visible canonical record + push eligible |
| ON | OFF | visible canonical record + push `suppressed_preference` (0 FCM) |
| OFF | ON (push-eligible type) | ONE canonical record, `inAppVisible:false` — never shown / never counted, but present so a push tap resolves the recipient-owned record → `NotificationDestinationResolver` |
| OFF | OFF | no record, no push |
| critical | (masters OFF) | visible canonical record + push (bypass) |

`inAppVisible` is a **server-owned** NotificationRecord field (default/missing ⇒
visible). Clients can only write `isRead/readAt/openedAt/status` (rules
`hasOnly`), never `inAppVisible`. The Notification Center stream + older-page
query + unread badge all skip `inAppVisible==false` (one logical record per
event; dedup unchanged). A push-only invisible record is created ONLY when push
is actually deliverable (push-eligible type), never for non-push categories.
Push tap still: `notificationId` → recipient-owned canonical record → resolver
(no raw-route trust). Read/open state is moot for push-only records (they are
never surfaced regardless of status).

**IANA timezone** — quiet-hours evaluation uses `localMinuteOfDay(nowMs, tz)`
(DST-aware `Intl`), so the stored `quietHours.timezone` MUST be a named IANA id
(`Asia/Kuala_Lumpur`, `UTC`, …). The client reads the OS zone via the
`makanmana/notif_settings` → `getTimezone` channel (`TimeZone.getDefault().id`,
no GPS) and only stores a named zone; abbreviations/offsets (`MYT`, `+08`,
`GMT+8`) are rejected client-side AND by `setNotificationPreferences`
(`isServerUsableTimezone`). Fallback: previously-stored valid zone, else the
server default — never a stored abbreviation.

## Prompt 4.1 — production status (deployed makanmana-c59f3, 2026-08-18)

Deployed: `firestore:rules` + `setNotificationPreferences` (new) + 7 audited
producers (`toggleLike, onCommentChanged, followUser, repostFeedPost,
inviteToGroup, respondGroupInvite, changeGroupRole` — the exact exports that call
`notifySafely`; the other 12 exports don't produce notifications and were not
redeployed). Small-batch rollout, zero CPU-quota issues.

| Capability | Status |
|---|---|
| User Notification Preferences | **PRODUCTION VERIFIED** (real UI save → callable → schemaVersion 2, master, social.pushEnabled, updatedAt) |
| Independent In-App / Push | **PRODUCTION VERIFIED** (live matrix A/B/C/D on a 2-installation account) |
| Push-only canonical record | **PRODUCTION VERIFIED** (In-App OFF + Push ON → `inAppVisible:false`, bell +0, hidden from Center, push `sent`) |
| Quiet Hours | **PRODUCTION VERIFIED** (window incl. current KL time → `suppressed_quiet_hours`; disable → `sent`, no replay) |
| IANA timezone | **PRODUCTION VERIFIED** (`Asia/Kuala_Lumpur` stored; abbreviations rejected) |
| Master In-App OFF + Push ON | **PRODUCTION VERIFIED** (push-only record, push `sent` — master In-App does not disable Push) |
| Marketing preference | **PRODUCTION VERIFIED — DEFAULT ONLY** (OFF/OFF; no producer) |
| Critical preference bypass | **AUTOMATED VERIFIED** (no production fabrication of account_security/payment_issue) |

Missing-preference default regression: an event to a user with no preference doc
still produces a visible in-app record (`inAppVisible:true`) and is push-eligible
— existing users are never silently changed. Backward compatible.

## Prompt 5 — Fit/Food/Billing/System producers (CODE phase, no deploy)

Each producer routes source-event → `notifySafely` → `createNotification` →
preference resolver → in-app visibility → push policy → multi-device delivery
(no parallel pipeline). Push categories now include food/fit/report/billing/
system (marketing OFF, tongtong frozen). All copy is generic/lock-screen-safe;
no health or billing secrets enter a record/push/log.

| Type | Category | Authoritative source | Dedup key | Critical | Destination | Privacy | Status |
|---|---|---|---|---|---|---|---|
| `meal_reminder` | food | scheduled lunch/dinner (fixed MYT, existing product cadence) | `meal:{slot}:{MYT-date}` | no | Fit Today | generic (no diet/health) | **CODE READY** |
| `fit_reminder` | fit | — (no scheduled-workout model exists) | (workout schedule id when built) | no | Fit Today | generic | **CONTRACT ONLY** |
| `weekly_report_ready` | report | — (`getWeeklyReport` is on-demand; no stored generation) | reportId (when built) | no | Fit reports | generic | **CONTRACT ONLY** |
| `subscription_started` | billing | RTDN `SUBSCRIPTION_PURCHASED`(4), verified entitlement | `rtdn:{messageIdHash}` | no | Paywall/plan | generic | **CODE READY** |
| `subscription_renewed` | billing | RTDN `SUBSCRIPTION_RENEWED`(2) | `rtdn:{messageIdHash}` | no | Paywall/plan | generic | **CODE READY** |
| `subscription_cancelled` | billing | RTDN `SUBSCRIPTION_CANCELED`(3) | `rtdn:{messageIdHash}` | no | Paywall/plan | generic ("access until period end") | **CODE READY** |
| `subscription_updated` | billing | (fallback; not emitted by RTDN mapping) | — | no | Paywall/plan | generic | **CONTRACT ONLY** |
| `subscription_expiring` | — | no approved reminder window | — | no | — | — | **NOT SUPPORTED** (not a canonical type) |
| `trial_ending` | billing | no approved timing policy (Play trial vs coupon) | — | no | Paywall | generic | **CONTRACT ONLY** |
| `payment_issue` | billing | RTDN `ON_HOLD`(5) / `IN_GRACE_PERIOD`(6), verified | `rtdn:{messageIdHash}` | **YES** | Paywall/plan | generic (no token/order/card) | **CODE READY** |
| `account_security` | security | — (no trusted security-event source yet) | (source event when built) | **YES** | Account/security | generic but urgent | **CONTRACT ONLY** |
| `system_announcement`/`system_maintenance`/`system_feature_update` | system | Control Center (Prompt 6) — server-only `emitSystemNotification`, no public callable | broadcast/incident id | no | approved internal screen | generic | **CONTRACT READY (Prompt 6)** |
| `marketing_campaign` | marketing | — (Prompt 6/7; default OFF/OFF) | — | no | — | — | **NOT ADDED** |
| `tongtong_*` | tongtong | — (client-authored writes; frozen) | — | no | — | — | **HOLD** |

**Billing failure isolation (Part 51):** the RTDN notification hook runs AFTER
verified entitlement + acknowledgement and is failure-safe (`notifySafely` never
throws + an extra `.catch`) — a notification error never undoes verification,
acknowledgement, the entitlement write, or RTDN completion. One notification per
RTDN message (`rtdn:{messageIdHash}`); reprocessing/redelivery dedups.

## Prompt 5A — meal reminder: recipient-local, schedule-driven (CODE, no deploy)

The Prompt-5 meal reminder (fixed-MYT crons + pushDevices audience + 5000 cap +
MYT-date dedup) is replaced by a recipient-local, schedule-driven design:

- **Audience** is `meal_reminder_schedules/{uid}__{slot}` (server-only, rules
  deny client r/w), NOT `pushDevices`. `pushDevices.enabled` is used ONLY as
  evidence of an active app installation to POPULATE schedules (Part 7); the
  in-app-vs-push decision is the preference resolver's, not device presence.
- **Timing** is the recipient's LOCAL wall-clock in their canonical IANA zone
  (lunch 12:15, dinner 19:00 local), DST-aware (`nextMealDueAtMs` derives the
  offset at the target date; no stored UTC offsets). Timezone comes from
  `notificationPreferences.quietHours.timezone` → else `Asia/Kuala_Lumpur`.
- **Scheduler**: `mealReminderBackfill` (daily, populates/refreshes schedules +
  timezone changes) + `mealReminderDispatch` (every 15 min, queries only DUE
  schedules `enabled && nextDueAt<=now`, fans through Notification V2, advances
  `nextDueAt` one local day). Bounded per run (≤10k); leftovers continue next
  run — no silent 5000 loss.
- **Dedup** = `meal:{slot}:{recipient-local-date}` → one reminder per recipient
  local date; retries/overlaps/concurrency idempotent (createNotification dedup;
  advance-after-notify order survives crashes).
- **Timezone change** recalcs schedules on `setNotificationPreferences` (tz
  touched) + the daily backfill (eventual). Missing/deleted/disabled accounts
  re-checked immediately before notify and skipped. Legacy topic stays removed.

Indexes: `meal_reminder_schedules` composite (`enabled`,`nextDueAt`) NEW;
`pushDevices.enabled` requires BOTH scopes — **COLLECTION** (per-user
`loadActiveDevices`/`unregisterPushDevice` push path) AND **COLLECTION_GROUP**
(backfill audience query). NOTE: a field override MUST include the COLLECTION
scope explicitly; declaring only COLLECTION_GROUP removes Firestore's automatic
single-field index and breaks push delivery for ALL categories.

---

## PROMPT 5.1 — PRODUCTION DEPLOY + LIVE QA (project makanmana-c59f3, asia-southeast1)

Deployed & live-verified on device/prod:

- **Indexes**: `meal_reminder_schedules` composite READY; `pushDevices.enabled`
  COLLECTION + COLLECTION_GROUP READY (COLLECTION scope was added after a live
  dispatch surfaced a `FAILED_PRECONDITION` that had broken push delivery
  project-wide — see index note above).
- **Rules**: `meal_reminder_schedules` + `notification_reconcile_state` deny
  client r/w (prod smoke: HTTP 403 read+write; normal profile update 200).
- **Functions**: `mealReminderDispatch` (every 15 min UTC) + `mealReminderBackfill`
  (daily 03:30 KL) + `handleGooglePlayRtdn` (Pub/Sub `play-rtdn`, retry) +
  `registerPushDevice`/`unregisterPushDevice`/`setNotificationPreferences`.
  Legacy `lunchReminder`/`dinnerReminder` (topic) DELETED — no double-scheduler.
- **Live dispatch QA** (real recipient-local timezones, no Firestore fabrication):
  meal_reminder record created (category food, `inAppVisible=true`, per-slot copy,
  → Fit Today); `nextDueAt` advances one local day (no replay); recipient-local
  dedup collapses same-local-date occurrences across a timezone change; food-OFF
  preference → no record + no push, schedule still advances; quiet hours → in-app
  record kept, push `suppressed_quiet_hours` (single `_policy` marker); tz change
  recomputes schedules; last-installation logout disables schedules, re-register
  re-enables. Push routing (food→FCM) executes end-to-end (delivery record
  written; transport itself proven live on the identical path in 3.1A).
- **Billing RTDN**: `handleGooglePlayRtdn` DEPLOYED + wired; RTDN→notification
  mapping/dedup/push-eligibility AUTOMATED VERIFIED (unit suite). Live
  license-tester purchase flow (started/renewed/cancelled/payment_issue) is
  owner/Play-Console action — not reproducible from CLI; labeled DEPLOYED
  AUTOMATED VERIFIED.
- **Contract-only (no authoritative producer, none deployed)**: fit_reminder,
  weekly_report_ready, account_security, system_* (server-only boundary),
  marketing (not added), Tong-Tong (HOLD).

---

## PROMPT 7 — production broadcast fanout (makanmana-c59f3, asia-southeast1)

Firestore-run-driven fanout engine, **DEPLOYED + LIVE-QA VERIFIED** (QA-only), shipped **gated OFF**.

- **Worker**: `broadcastFanout` (onSchedule `*/2 * * * *` Etc/UTC, maxInstances 1). Atomically LEASES one due `notification_broadcast_runs/{runId}`, resolves audience in bounded pages (≤300/page, ≤3000/invocation), fans each recipient through **notifySafely** (same V2 engine — no direct FCM, no bypass), advances a cursor, folds honest metrics, completes or resumes. Race-safe (lease), resumable (cursor), bounded.
- **Exactly-once**: `sourceEventId = admin_broadcast:{campaignId}:v{version}` → one canonical record per recipient per campaign VERSION via createNotification dedup. Re-run / scheduler-retry / worker-restart → **0 duplicates** (verified live).
- **Gating**: `NOTIFICATION_BROADCAST_DELIVERY_ENABLED` (production) + `NOTIFICATION_BROADCAST_QA_ENABLED` (QA) — narrow, independent of the global flags. A QA run is additionally restricted to the `test_recipients` audience. **Both ship OFF.**
- **Safety proven live (QA recipients only)**: 1 canonical record/recipient; recipient-language copy (EN vs BM); multi-device 1 record → N device deliveries; idempotent re-run → 0 dup; cancelled run never claimed; future-scheduled run 0 premature delivery; preferences/quiet-hours/marketing enforced by V2.
- **Audiences**: test_recipients, all_eligible, locale_{bm,en,zh,ta}, plan_{free,plus,pro}, app_version. Plan/app_version return **Not Available** when the authoritative field is absent (never guessed). No sensitive targeting.
- **Rules**: `notification_broadcast_runs` (+ subcollections) deny client r/w (server-only).
- **Index**: `notification_broadcast_runs (status ASC, scheduledAt ASC)` READY.
- **Control plane** (Supabase `0026`, validated 13/13 vs real Postgres; owner applies): `notification_campaign_runs` (aggregate mirror, no raw UIDs/tokens) + `queue_now` (approved→run+delivering; browser cannot forge status) + `run_sync` (Firebase→Supabase aggregate metrics). **"Push sent" = FCM accepted, never device-delivery-confirmed.** No open-rate/CTR until a real receipt exists.

Matrix status: system_announcement / system_maintenance / system_feature_update / marketing_campaign — **BROADCAST FANOUT PRODUCTION VERIFIED (QA-only); mass broadcast gate OFF**. Mass production broadcast is NOT activated (owner enables the gate + applies 0026 + deploys Control Center).
