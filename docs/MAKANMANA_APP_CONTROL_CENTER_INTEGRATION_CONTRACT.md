# MakanMana — App + Firebase ↔ Control Center Integration Contract

**Phase:** 1A — App + Firebase Backend Integration Readiness Audit
**Scope:** `makan_mana` (Flutter app) + `makan_mana/functions` (Firebase backend) ONLY.
**Explicitly out of scope / NOT opened:** `makanmana-control-center*` (Next.js/Vercel/Supabase Control Center), any Supabase project.
**Nature:** Read-only audit. No feature code, no deploy, no migration, no AAB, no rule/function changes.
**Date basis:** working-tree snapshot (repo root is NOT a git repository).

> This document proves the **APP/FIREBASE side** contract only. It does NOT claim App ↔ Control Center integration is complete.

---

## 1. Production Identity (verified from source)

| Item | Value | Source |
|---|---|---|
| App project (pubspec name) | `makan_mana` | `pubspec.yaml` |
| App version | `0.1.8+13` | `pubspec.yaml` |
| Android applicationId (prod flavor) | `com.makanmana.apps` | `android/app/build.gradle.kts` |
| Flavors | `prod` (no suffix), `qa` (`.qa` suffix, `src/qa/google-services.json`) | `build.gradle.kts` |
| Release signing (upload key SHA-256) | `B9:64:7B:AA:8F:6D:42:15:C5:8B:7A:95:53:A2:50:C2:87:9F:E1:A4:84:68:24:8C:38:34:5A:AF:A2:AD:57:80` | `android/upload-keystore.jks` (alias `upload`) |
| Firebase project ID | `makanmana-c59f3` | `lib/firebase_options.dart`, `firebase.json` |
| messagingSenderId | `1097613804556` | `firebase_options.dart` |
| Storage bucket | `makanmana-c59f3.firebasestorage.app` | `firebase_options.dart` |
| Firestore database | `(default)` | `firebase.json` |
| Functions region | `asia-southeast1` (`REGION` in `functions/src/config/constants.ts`) | `index.ts` `setGlobalOptions` |
| Functions runtime | firebase-functions **v2**, `maxInstances: 10` | `index.ts` |
| App Check | Enabled — `FirebaseAppCheckBootstrap.activate()` (Play Integrity; error strings reference Play Integrity) | `lib/main.dart:29` |
| Auth providers | Email/password, Google Sign-In, Phone number | login screen + `firebase_auth` usage |
| Hosting | `public/` + rewrite `/invite/** → /invite.html` (secure group invite deep links) | `firebase.json` |

No secrets/credentials are reproduced here.

---

## 2. Firebase Data Inventory (authoritative collections)

~100 top-level collections are governed by `firestore.rules` (939 lines). Grouped by domain. Legend — **M-R/M-W** = mobile read/write allowed by rules; **Fn-W** = written by a trusted Cloud Function; **CC** = Control Center relevance.

### 2.1 USER / ACCOUNT / ENTITLEMENT
| Entity | Path | M-R | M-W | Fn-W | CC relevance | Status |
|---|---|---|---|---|---|---|
| Users (private) | `users/{uid}` | own | own **minus protected fields** | yes (plan/coupon/subs/notif prefs) | Read + admin actions | active |
| Public profile | `public_profiles/{uid}` | all | via profile flow | updateProfile | Read | active |
| Food profile | `user_profiles/{uid}` | own | updateFoodProfile (callable) | yes | Read | active |
| Usernames (unique index) | `usernames/{name}` | all | reserved on profile flow | yes | Read | active |
| Plans / entitlements | fields on `users/{uid}` (`plan/planStatus/subscription*`) | own read | **server-only** | verifyGooglePlaySubscription, handleGooglePlayRtdn, refreshMyPlanStatus | Read + admin grant (bridge needed) | active |
| Coupons (definitions) | `coupon_codes/{code}` | — | — | createCoupon | CC create/read (bridge needed) | active |
| Coupon redemptions | `coupon_redemptions/{id}` | own read | — | redeemCoupon, expireCouponTrials | Read | active |
| Daily usage / quota | `daily_usage/{uid}_{date}` | own | own | server | Read | active |
| Push devices / FCM tokens | `pushDevices/{installId}` | own | registerPushDevice/unregister | yes | Read (delivery ops) | active |
| Deletion requests | `deletion_requests/{id}` | own create | own | server processes | Read/admin | partial |

### 2.2 FOOD INTELLIGENCE (place registry, algo, brain, fit, wallet)
| Entity | Path | M-R | M-W | Fn-W | CC relevance | Status |
|---|---|---|---|---|---|---|
| Canonical place details | `place_details/{placeId}` | read | **no (server/enrichment)** | backend/migration | Read + future admin edit | active |
| Place publications (canonical heads) | `place_publications`, `place_publication_heads`, `place_publication_rollbacks` | read | **no** | migration/publication pipeline | Read + admin publish (protected) | active |
| Place aliases / merge / migration | `place_aliases`, `place_merge_*`, `place_migration_*` (~15 collections) | limited | **no** | migration tooling only | Ops/admin read | partial/ops |
| Place corrections (trusted flow) | `place_correction_submissions`, `place_correction_decisions`, `place_correction_rate_limits` | own read | submitPlaceCorrection (callable, flag-gated) | yes | Admin review (bridge candidate) | partial |
| Place reviews | `place_reviews/{id}` | read approved | pending submit | submitReview + onReviewApproved (moderation) | Admin moderation | active |
| Area coverage cells / pools | `food_coverage_cells`, `place_coverage_memberships`, `coverage_metrics`, `area_place_cache` | server | **no** | area coverage pool | **Read via existing coverage sync** | active |
| Suggestions / sessions | `suggestion_sessions`, `suggestions`, `users/{uid}/suggestions` | own | own | getSuggestions/nextSuggestion | Read (analytics) | active |
| Recommendation events | `events`, `menu_recommendations` | own | own/server | server | Read (analytics) | active |
| AI Brain (learning loop) | `user_brain_profiles/{uid}`, `brain_metrics`, `brain_audit` | own read | **no** | updateBrainMetrics, recalc/resetUserBrain | Read + admin reset (bridge candidate) | active |
| Algo config / rollout | `algo_configs`, `algorithm_rollout_config/members/audit` | read | **no** | seedDefaultAlgoConfig, rollout resolver | Admin config (protected; bridge needed) | active |
| Food Memory | user meals: `users/{uid}/meals`, `meals`, `meal_logs`, `meal_items` | own | own | server on scan/save | Read | active |
| Fit / Sport | `fitness_profiles`, `fitness_metrics`, `body_measurements/{uid}/entries`, `workout_sessions`, `sport_preferences`, `health_permissions`, `wearable_connections`, `coach_checkins`, `activity_daily`, `weekly_reports` | own | own (UID-scoped) | scan/report fns | Read (private; no admin) | active |
| Meal Wallet / budget | `budget_profiles`, `budget_periods`, `budget_alerts`, `meal_expenses`, `settlements` | own | own | server | Read (private) | active |
| Scan | `scan_saves` | own | saveScanMeal | scanCalories | Read | active |

### 2.3 SOCIAL
| Entity | Path | M-R | M-W | Fn-W | CC relevance | Status |
|---|---|---|---|---|---|---|
| Feed posts | `feed_posts/{postId}` | per-visibility | createFeedPost/edit/delete callables (+ some client optimistic) | yes | Admin moderation (bridge candidate) | active |
| Comments / replies | `feed_posts/{id}/comments`, `comments`, `public_reply_activity` | read | via flow + onCommentChanged | yes | Admin moderation | active |
| Poll votes | `feed_posts/{id}/pollVotes`, `pollVotes`, `polls`, `votes` | own | createFeedPoll/vote/close | yes | Read | active |
| Reactions / likes | on `feed_posts` | — | toggleLike (callable) | yes | Read | active |
| Reposts / quotes | `feed_posts` (repost/quote) | — | repostFeedPost | yes | Read | active |
| Check-ins / reviews | `checkins`, `place_reviews` | read | checkIn/submitReview | yes | Admin moderation | active |
| Follows / social graph | `follows/{a_b}` | read | followUser/unfollowUser | yes | Read | active |
| Mutes / blocks | `mutes`, `blocks` | own | muteUser/blockUser | yes | Read | active |
| Reports / moderation | `reports`, `evidence` | own create | reportContent, adminReviewAction | yes | **Admin moderation queue (bridge needed)** | active |
| Groups | `groups/{id}` + `members`, `group_sessions`, `group_bills`, `group_invites`, `status` | member-scoped | createGroupV2/join/settings/etc (callables) | yes | Admin read/moderation | active |
| Saved posts (bookmarks) | `users/{uid}/saved_posts` | own | own | — | — | active |
| DMs / conversations | `dm_threads/{id}` + `messages` | participant | client + server | partial | Read (support/abuse) | active |
| People search index | `public_profiles` lower fields | all | searchPeopleV2 / backfill | yes | Read | active |

### 2.4 NOTIFICATIONS
| Entity | Path | M-R | M-W | Fn-W | CC relevance | Status |
|---|---|---|---|---|---|---|
| Notification records | `users/{uid}/notifications/{id}` | own read + read-state | **body/type server-only** | all producers (notifySafely) | Read + admin send (bridge EXISTS) | active |
| Preferences / quiet hours | fields on `users/{uid}` (`notificationPreferences/QuietHours`) | own read | setNotificationPreferences (callable) | yes | Read | active |
| Push delivery state | `push_deliveries`, `pushDevices` | — | server | pushDeliveryService | Read (ops) | active |
| Broadcast campaigns | `notification_broadcast_runs`, `notification_reconcile_state`, `notification_test_recipients` | — | server | broadcastFanout, adminBridge | **CC-owned audience (bridge EXISTS, test-gated)** | partial |

### 2.5 SYSTEM / OPS
| Entity | Path | M-R | M-W | Fn-W | CC relevance | Status |
|---|---|---|---|---|---|---|
| Migration markers | `migration_completion_markers` | — | — | migration tooling | Ops read | ops |
| Audit / status audit | `audit`, `place_status_audit`, `algorithm_rollout_audit`, `place_migration_audit` | — | — | server | **Audit source for CC** | active |
| Caches | `places_cache`, `place_cache_invalidations`, `area_place_cache` | server | — | server | — | active/ops |
| Feature flags / config | client-side `PlaceCorrectionFlags`, `AREA_COVERAGE_POOL_ENABLED`, `algo_configs`, function env `*_ENABLED` | read | **no** | server | Admin config (bridge needed) | active |

> Collections not individually listed above (place_* migration/forensic, `place_import_batches`, `place_discovery_queue`, `place_staging`, `place_source_snapshots`, `place_read_comparisons`, `place_tag_*`, `place_migration_*`) are **backend/ops-only**, not client-writable, and are Control-Center *read/ops* candidates at most.

---

## 3. Source-of-Truth Matrix

| Domain | Source of Truth | App role | Control Center (future) | Admin write path | Supabase/CC mirror role |
|---|---|---|---|---|---|
| Users / account | **Firebase** | R/W own (minus protected) | Read + suspend/flag | **Trusted server bridge required** | Mirror only |
| Profiles (public/food) | **Firebase** | R/W own via callables | Read | Trusted callable | Mirror only |
| Subscriptions / entitlements | **Firebase** (Play = external truth via RTDN) | Read own | Read + manual grant/revoke | **verify/refresh callables; admin-grant bridge MISSING** | Mirror only |
| Coupons | **Firebase** | Redeem own | Create/expire/read | createCoupon/expireCouponTrials (admin gating needed) | Mirror only |
| Places (canonical) | **Firebase** (backend pipeline) | Read only | Read + future admin edit/publish | **Publication pipeline (protected); CC publish bridge MISSING** | Mirror only (aggregate coverage exists) |
| Menus | **Not yet modeled** | — | Future CRUD | Not built | — |
| Reviews | **Firebase** | Submit (moderated) | Moderate | submitReview + onReviewApproved + adminReviewAction | Mirror only |
| Social (posts/comments/etc) | **Firebase** | R/W own via callables | Read + moderate | callables + adminReviewAction; **moderation bridge MISSING** | Mirror only |
| Groups | **Firebase** | member actions via callables | Read + moderate | group callables; admin-moderation bridge MISSING | Mirror only |
| Notifications | **Firebase** | Read own + read-state | Read + admin send | **controlCenterNotificationAdminBridge EXISTS (test-gated)** | Mirror only |
| Food Memory / meals | **Firebase** | R/W own | Read (aggregate) | none (private) | Mirror aggregate only |
| AI Brain | **Firebase** | Read own | Read + admin reset | recalc/resetUserBrain (admin gating needed) | Mirror only |
| Recommendation config / rollout | **Firebase** | Read | Admin config | seed/rollout resolver; **CC config bridge MISSING** | Mirror only |
| Coverage | **Firebase** | none (server) | Read | **syncPlaceCoverageToControlCenter EXISTS (aggregate)** | Mirror (aggregate) |
| Fit / Meal Wallet / Finance | **Firebase** | R/W own | Read aggregate only (privacy) | none | Mirror aggregate only |

**Rule:** Firebase remains authoritative for all app-runtime data. Supabase/Control Center is **mirror + admin-console**, never runtime source of truth.

---

## 4. Current App Write Paths (classification)

- **A. Safe user-owned writes** (rules-scoped to `isOwner`): `users/{uid}` (minus protected fields), `fitness_*`, `meal_*`, `budget_*`, `body_measurements`, `saved_posts`, `favorites`, `sport_preferences`, `health_permissions`, `daily_usage`. Storage: own avatar (`edit_profile_screen`), post images (`social_service`), wallet receipts (`wallet_service`).
- **B. Should remain user actions** (via callables, correct): create post/comment/poll/like/repost/check-in/review, follow/mute/block/report, group create/join/settings, redeemCoupon, register push device, set notif prefs, updateProfile/updateFoodProfile.
- **C. Trusted-server-owned (correctly server-only today):** plan/entitlement (`verifyGooglePlaySubscription`, `handleGooglePlayRtdn`, `refreshMyPlanStatus`), coupon grant, admin/role/moderator flags, notification body/type, brain metrics, place publication/canonical data, algo config. **Rules block client writes to all of these.**
- **D. Future Control Center actions (no bridge yet):** admin suspend user, admin grant/revoke entitlement, moderation decisions at scale, place publish/edit, algo/rollout config changes, banner/merchant/menu CRUD.

**Direct-client-write count:** 24 write call-sites in `lib`, overwhelmingly class A/B. **No class-C leak found** — sensitive fields are rules-protected (see §7). No critical security defect found; nothing modified.

---

## 5. Current Server-Side Write Contracts (Cloud Functions)

**Region** `asia-southeast1`, functions v2. ~60 functions. Highlights by trust class:

- **User-authoritative callables:** getSuggestions, getNearbyPlaces, searchCheckinPlaces, nextSuggestion, submitFeedback, createFeedPost, editUserPost, deleteUserPost, editUserComment, deleteUserComment, repostFeedPost, toggleLike, checkIn, submitReview, createFeedPoll/voteFeedPoll/closeFeedPoll, followUser/unfollowUser/muteUser/blockUser/reportContent, createGroupV2/joinGroupV2/addGroupMember/removeGroupMember/changeGroupRole/updateGroupSettings/pinGroupItem/deleteGroupV2, group image (prepare/finalize/get/remove V2), group invite link (create/get/join/revoke/list V2) + inviteToGroup/respondGroupInvite/cancelGroupInvite, createGroupPoll/voteGroupPoll/closeGroupPoll/setGroupStatus, searchPeopleV2, updateProfile, updateFoodProfile, scanCalories, saveScanMeal, getWeeklyReport, redeemCoupon, refreshMyPlanStatus, verifyGooglePlaySubscription, registerPushDevice/unregisterPushDevice, setNotificationPreferences, recalculateUserBrain/resetUserBrain, submitPlaceCorrection.
- **Admin-authoritative callables:** adminReviewAction (moderation), hideLegacyAutoPosts, createCoupon, seedDefaultAlgoConfig, backfillPeopleSearchLowerV2 (admin-gated dry-run). *(These are admin-in-app; a Control-Center caller path is not yet standardized.)*
- **Triggers:** onReviewApproved, onPostVisibilityChanged, onCommentChanged, **handleGooglePlayRtdn** (Play billing webhook → entitlement), **controlCenterNotificationAdminBridge** (CC inbound), expireCouponTrials.
- **Scheduled:** updateBrainMetrics, mealReminderBackfill/Dispatch, broadcastFanout, expireCouponTrials.
- **QA-only:** createNotificationFixture, createNotificationQaFixture (reject non-emulator/untrusted).

All callables run behind Firebase Auth + App Check (client). `verifyGooglePlaySubscription` / RTDN are the sole writers of subscription fields (Admin SDK).

---

## 6. Existing Sync Mechanisms (App/Backend → Control Center)

| Pipeline | Source | Trigger | Destination | Entities | Idempotency | Delete | Update | Retry | Errors | PII filter | Status |
|---|---|---|---|---|---|---|---|---|---|---|---|
| **Place Coverage Sync** (`syncPlaceCoverageToControlCenter`) | `food_coverage_cells` (production area cells) | `onRequest` HTTP, **manual/read-only** | `https://makanmana-control-center.vercel.app/api/internal/sync/place-operations` | Aggregate coverage cells | `cell_id` upsert | not sent | full-cell recompute | none (manual re-run) | throws on non-2xx, logs | **Strong** — sends only `cell_id/area_key/known/active/closed/open_now counts/coverage_status/timestamps`; **no place names, no user data, no PII** (`placeCoverageSanitizer.ts`) | active, secret-gated (`CONTROL_CENTER_SYNC_SECRET`) |
| **Notification Admin Bridge** (`controlCenterNotificationAdminBridge`) | Control Center → Firebase (inbound) | `onRequest` HTTP | `users/{uid}/notifications` via `notifySafely` | admin notification (ONE recipient) | dedup key in producer | n/a | n/a | client (CC) retries | constant-time secret compare; rejects on failure | admin-type allowlist, rejects critical/preference-bypass, `deliveryPurpose:"test"`, single approved `notification_test_recipients` | **partial** — test-gated; not a mass-send path yet |

**No direct Supabase client** exists in the app/backend. **No DataVault/webhook/batch mirror** beyond the two above. `makan-mana-datavault-*` and Control Center folders are separate projects (not audited).

---

## 7. Security Boundaries (verified, not weakened)

- **Privilege escalation blocked:** `firestore.rules` `protectedUserFields()` prevents any client write to `plan, planStatus, planSource, planUpdatedAt, subscriptionProductId, subscriptionExpiryMillis, subscriptionAutoRenewing, isAdmin, admin, role, roles, permissions, isOwner, owner, moderator, isModerator, customClaims, claims, staff, couponCode, couponRedeemedAt, couponExpiresAt, planBeforeCoupon, couponStatus, notificationPreferences, notificationQuietHours`. `users` create/update = owner + guard; delete = `false`.
- User **cannot** self-grant admin / merchant (no merchant model yet) / paid entitlement / coupon / moderator.
- **Moderation state** is set only by `adminReviewAction` / `onReviewApproved` (server), not client.
- **Canonical place publication** is backend-pipeline-only; not client-writable.
- **Notification body/type/critical** are server-only; CC path is the secret-gated bridge with allowlist.
- **App Check (Play Integrity)** gates client callables.
- **Future CC writes MUST** go through trusted server bridges (never browser → Firestore directly).

**No critical security defect found. No rule weakened. No change made.**

---

## 8. Control Center Required Contracts (INT list)

| ID | Domain | App/Firebase source | Read contract | Write contract | Authorization | Sync | Audit | Status | Missing component |
|---|---|---|---|---|---|---|---|---|---|
| INT-001 | Users | `users/{uid}` + `public_profiles` | required | admin suspend/flag = trusted backend only | server bridge + role | mirror | required | partial | **admin suspension/flag bridge** |
| INT-002 | Entitlements | `users/{uid}.plan/subscription*` | required | admin grant/revoke = trusted backend only | server bridge | mirror | required | partial | **admin entitlement bridge** (verify/refresh exist; no admin-grant) |
| INT-003 | Coupons | `coupon_codes`, `coupon_redemptions` | required | create/expire | admin-gated callable | mirror | required | partial | CC-callable auth wrapper around `createCoupon` |
| INT-004 | Places (canonical) | `place_details`, `place_publications*` | required | future admin edit/publish = pipeline only | server bridge | mirror | required | partial | **CC place publish/edit bridge** |
| INT-005 | Coverage | `food_coverage_cells` | **EXISTS** (aggregate) | none | secret | mirror (aggregate) | logged | **active** | scheduled/auto trigger (currently manual) |
| INT-006 | Social moderation | `feed_posts`, `comments`, `reports`, `checkins`, `place_reviews` | required | moderation decisions | server bridge | mirror | required | partial | **CC moderation-queue bridge** over `adminReviewAction` |
| INT-007 | Groups moderation | `groups`, `members`, `group_bills` | required | admin moderate | server bridge | mirror | required | partial | CC group-admin bridge |
| INT-008 | Notifications | `users/{uid}/notifications`, broadcast runs | required | admin send/broadcast | **EXISTS** (secret bridge, test-gated) | mirror | required | partial | production mass-send audience approval + rate limits |
| INT-009 | Algo/rollout config | `algo_configs`, `algorithm_rollout_*` | required | admin config change | server bridge | mirror | required | partial | **CC algo/rollout config bridge** |
| INT-010 | AI Brain | `user_brain_profiles`, `brain_metrics` | required | admin reset/recalc | server bridge | mirror | required | partial | CC-auth wrapper around recalc/reset |
| INT-011 | Audit trail | `audit`, `*_audit` | required (CC reads) | none | read | mirror | native | active | uniform audit schema for CC |
| INT-012 | Place corrections | `place_correction_submissions/decisions` | required | admin decision | server bridge | mirror | required | partial | CC correction-review bridge |

---

## 9. Missing Bridges (summary)

1. **Admin user suspension/flag** bridge (INT-001).
2. **Admin entitlement grant/revoke** bridge (INT-002) — only Play-verify/refresh exist.
3. **CC-callable auth wrapper** for admin ops (coupons, algo config, brain reset, moderation) — currently admin-in-app only; no standardized Control-Center → Functions authenticated entry (the notification bridge is the only such pattern and is test-gated).
4. **Place publish/edit** bridge (INT-004) and **correction-review** bridge (INT-012).
5. **Social/group moderation queue** bridge (INT-006/007) over existing `adminReviewAction`.
6. **Coverage sync** exists but is **manual** — needs scheduled/auto trigger for freshness (INT-005).
7. **Notification admin bridge** exists but is **test-gated** (single recipient) — needs a production, audited, rate-limited mass audience path (INT-008).
8. **Uniform audit schema** for CC consumption (INT-011).

---

## 10. Future Merchant / Banner Readiness

| Feature | Readiness | Missing app/backend foundation |
|---|---|---|
| App Banner CMS | **PARTIAL** | No banner collection/model, no CC→Firebase banner publish bridge, no client banner surface contract; hosting/config exist. |
| Restaurant Profile V2 | **PARTIAL** | Canonical `place_details`/`place_publications` exist (strong base); no editable "profile V2" schema, no admin edit bridge, no followers/posts model. |
| Menus | **NOT READY** | No menu collection/model at all. |
| Restaurant reviews/comments | **PARTIAL** | `place_reviews` + moderation exist; no restaurant-scoped comment threads or photo attachments model beyond post images. |
| Customer photos (place-scoped) | **PARTIAL** | Storage + image pipeline exist (post/avatar/receipt); no place-photo collection/moderation. |
| Restaurant followers | **NOT READY** | `follows` is user↔user only; no place-follow edge. |
| Restaurant posts | **NOT READY** | `feed_posts` is user-authored; no merchant-authored post identity. |
| Merchant accounts | **NOT READY** | No merchant identity/role; `users` has no merchant claim; no merchant onboarding. |
| Claim Business | **NOT READY** | No claim/verification workflow or ownership edge (place↔merchant). |
| Merchant verification | **NOT READY** | No verification state machine or trusted admin approval bridge. |
| Merchant management / analytics | **NOT READY** | No merchant dashboard contract; analytics events exist (`events`) but not merchant-scoped. |

---

## 11. Risks

1. **No standardized authenticated Control-Center → Functions admin channel** (only the test-gated notification bridge). Building admin features per-feature risks inconsistent auth. → Define ONE `controlCenterAdminBridge` pattern (secret/OIDC + role + audit) first.
2. **Coverage sync is manual** → mirror can go stale; low risk (aggregate, non-runtime).
3. **Some direct client `feed_posts` writes** coexist with callables — audit that no visibility/owner fields are client-settable (rules currently guard; keep it that way when adding merchant posts).
4. **Merchant/menu/banner are green-field** — do NOT bolt onto `users`/`feed_posts`; introduce dedicated `merchants`, `menus`, `banners`, `place_followers` with server-only write.
5. **Entitlement admin-grant has no bridge** — support/ops currently cannot grant Pro without a coupon; acceptable short-term, needed for CC.
6. Repo root is not version-controlled at this level; many sibling backup/mirror folders exist — ensure Phase 1B edits target `makan_mana/` only.

---

## 12. Recommended APP-side Implementation Order (Phase 1B+)

1. **Standardize a trusted `controlCenterAdminBridge`** (secret/OIDC + admin allowlist + per-action audit + rate limit), generalizing the proven notification-bridge pattern.
2. **Audit-schema unification** — a single `audit`/CC-readable shape across admin actions.
3. **Entitlement admin bridge** (grant/revoke Pro/coupon) on top of existing verify/refresh.
4. **User suspension/flag bridge** + reflect a server-only `accountStatus` protected field.
5. **Moderation-queue bridge** over `adminReviewAction` (posts/comments/reviews/groups/reports).
6. **Automate coverage sync** (scheduled) + extend read-only mirrors CC needs.
7. **Place publish/edit + correction-review bridges** (protected pipeline).
8. Only AFTER 1–7: green-field **merchant identity → claim/verify → restaurant profile V2 → menus → banners → merchant posts/followers/analytics**, each server-authoritative with dedicated collections.

**Invariant:** Firebase stays the runtime source of truth; Control Center/Supabase is mirror + admin console; every CC write is a trusted server bridge; no browser → Firestore admin write.

---

## Phase 1C-A1 delta (backend readiness update)

Item 1 above ("standardized trusted `controlCenterAdminBridge`") is now **started, per the narrow-receiver design** (shared foundation + one domain receiver, NOT a mega bridge). Implemented app/Firebase side (validated, **NOT deployed**):

- **Shared trusted-bridge security foundation** (reusable by all future receivers): `functions/src/domain/controlCenterBridge/{bridgeSecurity,auditContract}.ts` (pure) + `functions/src/controlCenter/bridge/{auditStore,idempotency,rateLimit}.ts` — constant-time secret auth, requestId, idempotency/replay, bounded bridge-only rate, unified `admin_audit_events` audit, safe error codes.
- **User admin receiver** `controlCenterUserAdminBridge` (`SUSPEND_USER`/`UNSUSPEND_USER`) → writes server-only `accountStatus*` on `users/{uid}`. INT-001 status: **partial → receiver implemented (not deployed).**
- **Security:** `accountStatus, accountStatusReason, accountStatusChangedAt, accountStatusChangedBy, accountStatusSource` added to `firestore.rules protectedUserFields()` (client can never self-suspend). Server-only stores `admin_audit_events`, `admin_bridge_requests`, `admin_bridge_rate` (Admin SDK only).
- **App enforcement:** single AppShell-level session guard (`accountSuspendedProvider` → `SuspendedAccountScreen`), fail-open while loading.

**Still missing (unchanged):** entitlement / social-moderation / place / AI-brain receivers; automated coverage sync; per-domain flag split; unified-audit adoption in older paths. See `MAKANMANA_CONTROL_CENTER_USER_ADMIN_BRIDGE.md` for the full contract + the Control Center caller requirements (Phase 1C-B1).

### Phase 1C-A1.1 delta (suspension enforcement closeout)
The user-admin receiver is now **enforced and E2E-proven** (still **NOT deployed**): central `requireActiveAuth` guard (rejects suspended callable mutations with `ACCOUNT_SUSPENDED`) applied to key cost/social/user callables (billing left unguarded to protect entitlement sync); Firestore `accountActive()` helper + suspended users blocked from mutating their own doc; Flutter 4-state model (SUSPENDED locks, LOADING/ERROR/ACTIVE fail-open, unsuspend auto-propagates); **real Firestore-emulator HTTP receiver E2E 20/20**; rules immutability **189/189**. INT-001 (Users): **receiver implemented + enforced + E2E-proven; awaiting deploy + Control Center wiring (Phase 1C-B1).**

### Phase 1C-A1.2 delta (complete suspension coverage — READY FOR CC WIRING)
Suspension enforcement is now **complete across every ordinary authenticated app mutation** (still **NOT deployed**):
- **Every exported function classified** in `suspensionPolicy.ts` (BLOCK/ALLOW/NOT_APPLICABLE) with a deterministic `npm test` gate — **0 UNKNOWN**. Every BLOCK callable is statically proven to call `requireActiveAuth`; admin bridges proven never to.
- **~50 callables** now reject suspended accounts with `ACCOUNT_SUSPENDED` (recommendation/cost, social, group, profile, Fit/AI, contribution); billing + reads + notif-device + account-deletion intentionally allow-listed.
- **Direct client Firestore writes** (messaging, comments, group-decision, wallet, Fit/meal content, profile/save) now gated by `accountActive()` — rules `test:rules` **225/0** proving ACTIVE ✓ / LEGACY ✓ / SUSPENDED ✗ per domain.
- **Storage boundary documented** (cross-service reads fail at runtime, bug 4.5B): group media server-mediated + guarded; direct uploads left inert because their referencing mutations are blocked.

**Known ordinary-mutation suspension bypasses: 0.** APP/FIREBASE User Admin receiver is **READY FOR CONTROL CENTER WIRING (Phase 1C-B1)**, pending only owner deploy (functions + rules + secret). Residual (non-blocking): orphan Storage uploads (cost-only, no app surface); `requireActiveAuth` applies to representative-plus-complete BLOCK callables (coverage gate enforces completeness).
