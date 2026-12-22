# MakanMana — Control Center → Firebase User Admin Bridge (Phase 1C-A1)

**Scope:** App/Firebase backend ONLY (`makan_mana` + `makan_mana/functions`). Control Center was NOT modified.
**Status:** Receiver + shared security foundation **implemented and validated; NOT deployed.** Control Center caller wiring is Phase 1C-B1.
**Architecture decision:** a **shared trusted-bridge security foundation** + **one narrow domain receiver** (user admin). NOT a mega admin bridge. Future receivers (entitlement/social/place/AI-brain) reuse the same foundation and are out of scope here.

---

## 1. Architecture

```
Control Center (server, already built)                Firebase backend (this phase)
  http-command-adapter → FIREBASE_ADMIN_BRIDGE_URL  ──▶  controlCenterUserAdminBridge (onRequest, POST)
  Authorization: Bearer <FIREBASE_ADMIN_BRIDGE_SECRET>     │
                                                            ├─ verifyBridgeSecret (constant-time)      [domain/controlCenterBridge/bridgeSecurity]
                                                            ├─ isValidRequestId                          "
                                                            ├─ checkBridgeRate (bridge-only)           [controlCenter/bridge/rateLimit]
                                                            ├─ parseUserAdminCommand (allowlist)       [domain/userAdmin/userAccountStatus]
                                                            ├─ claimRequest (idempotency)              [controlCenter/bridge/idempotency]
                                                            ├─ computeTransition (idempotent)          [domain/userAdmin/userAccountStatus]
                                                            ├─ users/{uid}.set(accountStatus…) Admin SDK
                                                            ├─ writeAdminAuditEvent (unified)          [controlCenter/bridge/auditStore]
                                                            └─ completeRequest (cache result)
```

**Shared foundation (reusable by every future bridge):**
- `functions/src/domain/controlCenterBridge/bridgeSecurity.ts` — PURE: `verifyBridgeSecret`, `constantTimeEqual`, `bearerToken`, `isValidRequestId`, `rateWindowKey`, error codes + `httpStatusFor`.
- `functions/src/domain/controlCenterBridge/auditContract.ts` — PURE: unified `AdminAuditEvent` shape, `buildAuditEvent`, `redactMetadata` (strips secrets).
- `functions/src/controlCenter/bridge/{auditStore,idempotency,rateLimit}.ts` — Firestore-backed helpers.

**Receiver:** `functions/src/controlCenter/userAdminBridge.ts` → exported as `controlCenterUserAdminBridge` (region `asia-southeast1`, v2, `maxInstances:3`, secret `USER_ADMIN_BRIDGE_SECRET`).

---

## 2. Endpoint / function

- **Function:** `controlCenterUserAdminBridge` (HTTP `onRequest`, server-only; NOT a client callable).
- **Method:** `POST` only (405 otherwise).
- **Secret:** `USER_ADMIN_BRIDGE_SECRET` (Firebase secret param). Control Center must send it as `Authorization: Bearer <secret>`. This corresponds to the Control Center env `FIREBASE_ADMIN_BRIDGE_SECRET` (+ `FIREBASE_ADMIN_BRIDGE_URL` → this function's URL).

## 3. Authentication & authorization

- **Authentication:** shared bridge secret, compared in **constant time** (`node:crypto timingSafeEqual`). Reuses the exact model proven by `controlCenterNotificationAdminBridge`. The secret/token is **never logged**.
- **Authorization/trust model:** the secret proves the caller is the **Control Center server**, which has already enforced its own Supabase RBAC (owner/admin, maker≠checker). The bridge **NEVER** trusts `users/{uid}.isAdmin`, request-body role/owner claims, or any client-writable field. The `actor` in the payload is recorded for **audit only**.
- No OIDC in this phase (would break parity with the proven notification bridge). The foundation is abstracted so an OIDC/service-identity upgrade can be added later without changing receivers.

## 4. Supported actions (Phase 1C-A1)

| Action | Effect |
|---|---|
| `SUSPEND_USER` | `accountStatus → suspended` (+ reason/changedAt/changedBy/source) |
| `UNSUSPEND_USER` | `accountStatus → active` (+ metadata) |

**Explicitly NOT supported** (rejected as `INVALID_ACTION`): `DELETE_USER, GRANT_ADMIN, GRANT_MERCHANT, EDIT_PLAN, GRANT_PRO, REVOKE_SUBSCRIPTION, EDIT_PRIVATE_PROFILE, PASSWORD_RESET, EMAIL_CHANGE`.

## 5. Request schema

```jsonc
POST <FIREBASE_ADMIN_BRIDGE_URL>
Authorization: Bearer <USER_ADMIN_BRIDGE_SECRET>
Content-Type: application/json
{
  "requestId": "req_...",         // 8..120 url-safe chars; correlation + replay key
  "action": "SUSPEND_USER",       // or UNSUSPEND_USER
  "targetUid": "<firebase uid>",  // ^[A-Za-z0-9_-]{1,128}$
  "reason": "policy abuse",       // 3..500 chars, required
  "actor": "cc:owner:42"          // CC admin identity — AUDIT ONLY (optional)
}
```

## 6. Response schema

```jsonc
// 200 OK (fresh)
{ "status":"OK","action":"SUSPEND_USER","targetUid":"u1",
  "before":"active","after":"suspended","changed":true,"requestId":"req_..." }
// 200 OK (idempotent replay — same requestId)
{ "status":"OK","idempotent":true, ...storedResult }
// error
{ "status":"ERROR","errorCode":"NOT_FOUND" }
```

## 7. Error codes

`UNAUTHENTICATED(401)` · `UNAUTHORIZED(403)` · `INVALID_ACTION(400)` · `INVALID_TARGET(400)` · `INVALID_REASON(400)` · `NOT_FOUND(404)` · `CONFLICT(409)` · `RATE_LIMITED(429)` · `REPLAY_REJECTED(409)` · `INTERNAL_ERROR(500)`. Responses never include stack traces or secrets.

## 8. Idempotency

`admin_bridge_requests/{module__requestId}` (server-only). First call for a `requestId` performs the mutation and caches the result; a retry returns the stored result (`idempotent:true`) without re-applying. **State-level idempotency** also applies: suspending an already-suspended account is `changed:false` (no repeated write).

## 9. Rate protection

`admin_bridge_rate/{module__window}` fixed-window counter (default **60 ops / 60 s per module**). Applies **only** to the trusted bridge — it does NOT touch normal app traffic and is not a global limiter.

## 10. Audit (unified contract)

Every action writes `admin_audit_events/{eventId}` (server-only, append-only from clients):
`eventId, requestId, module, action, actor, targetType, targetId, before, after, status(OK|IDEMPOTENT|ERROR), errorCode, metadata, source, createdAt`.
`redactMetadata` strips any `secret/token/authorization/password/api_key/private_key/bearer/credential` key. **No passwords/tokens/secrets/keys/auth headers are ever persisted.**

## 11. Firestore fields (`users/{uid}`)

`accountStatus` (`active`|`suspended`), `accountStatusReason`, `accountStatusChangedAt`, `accountStatusChangedBy`, `accountStatusSource` (`control_center`). These are **distinct** from the pre-existing `disabled`/`deletedAt` (notification-terminal) flags. All five are **server-only** — added to `firestore.rules protectedUserFields()`, so normal users can NEVER self-suspend/unsuspend or forge suspension metadata (same proven mechanism as `isAdmin`/`plan`).

**Firebase Auth `disabled` decision:** intentionally **NOT** toggled by this bridge. Application `accountStatus` is authoritative for suspension in this phase (keeps auth-provider side-effects out of the moderation loop). Revisit if a future requirement needs to also revoke Auth sessions.

## 12. App enforcement

Single authoritative client guard (not scattered): `lib/features/account/account_status_guard.dart` exposes `accountSuspendedProvider` (derived from `myUserDocProvider`). `AppShell.build` short-circuits to `SuspendedAccountScreen` (sign-out only) when `accountStatus=='suspended'`, blocking the **entire** authenticated shell (nav included). **Fail-open** while the user doc loads — only an explicit `suspended` value locks. Server-side per-callable write-blocking is a documented follow-up (there is no single callable-auth chokepoint today; each callable inlines `request.auth?.uid`).

## 13. Tests

- Pure unit (`node --test`): `bridgeSecurity.test.ts` (missing/wrong/valid secret, requestId validity, rate window, error mapping), `auditContract.test.ts` (full contract, secret redaction, size bounds), `userAccountStatus.test.ts` (action allowlist incl. forbidden set, target/reason validation, valid + idempotent suspend/unsuspend).
- Rules (emulator): `accountStatus*` protection via the existing `protectedUserFields` suite (183 rules tests pass — rules load + no regression).
- Flutter widget: `test/account_status_guard_test.dart` (suspended blocked, active passes, missing status fails open).
- Results: functions `tsc` clean · unit **1021/0** · rules-emulator **183/0** · flutter analyze clean · flutter suite **1236/0**.

## 14. Control Center contract required for Phase 1C-B1 (CC side, not this phase)

1. Set env `FIREBASE_ADMIN_BRIDGE_URL` = deployed URL of `controlCenterUserAdminBridge`; `FIREBASE_ADMIN_BRIDGE_SECRET` = the `USER_ADMIN_BRIDGE_SECRET` value.
2. `http-command-adapter` posts the request schema above (requestId = CC command id for idempotency; actor = CC admin identity).
3. Keep the write behind the existing global gate (`ADMIN_PRODUCTION_WRITES_ENABLED`/`ADMIN_EXTERNAL_ACTIONS_ENABLED`) — or, preferably, a **per-domain user-admin gate** (Phase 1B recommended splitting the global flags).
4. Persist the bridge response + mirror the resulting `accountStatus` into CC's user mirror; surface `errorCode` in the CC user UI.
5. Only `SUSPEND_USER`/`UNSUSPEND_USER` are accepted; do not send other actions until later phases add their receivers.

**Deploy note (owner):** deploying requires `firebase deploy --only functions:controlCenterUserAdminBridge` + setting the `USER_ADMIN_BRIDGE_SECRET` secret + the Firestore rules deploy for the `accountStatus` protection. **Not performed in this phase.**

---

## Phase 1C-A1.1 — Backend suspension enforcement + real E2E (closeout)

### Active-account backend guard
`functions/src/utils/requireActiveAuth.ts` → `requireActiveAuth(request, preloadedUserData?)`: requires Firebase Auth, resolves the authoritative uid, reads `users/{uid}.accountStatus`, and rejects an explicit `suspended` with `HttpsError("permission-denied", "ACCOUNT_SUSPENDED", {appError:"ACCOUNT_SUSPENDED"})`. Legacy/missing status ⇒ active. Never trusts a client-supplied uid; never leaks the admin reason. Accepts a preloaded user doc to avoid a duplicate read.

### Allow / deny policy (authenticated entry points)
| Category | Examples | Suspended? |
|---|---|---|
| Cost-generating recommendation | `getSuggestions`, `nextSuggestion` | **DENY** |
| Social mutation | `createFeedPost`, `toggleLike`, `checkIn`, (repost/review/poll/follow/group — same pattern) | **DENY** |
| User-data mutation | `updateProfile`, (updateFoodProfile — same pattern) | **DENY** |
| AI/scan mutation | `scanCalories` | **DENY** |
| Billing sync/entitlement | `verifyGooglePlaySubscription`, `handleGooglePlayRtdn`, `refreshMyPlanStatus`, `redeemCoupon` | **ALLOW** (see Billing) |
| Read own suspension state / sign-out | client reads own `users/{uid}`; sign-out | **ALLOW** |
| Control Center bridges, triggers, RTDN, scheduled jobs, public reads | — | **NOT GUARDED** (correct) |

**Applied this phase:** `getSuggestions`, `nextSuggestion`, `createFeedPost`, `toggleLike`, `checkIn`, `updateProfile`, `scanCalories`. **Remaining (same one-line `requireActiveAuth` swap, mechanical follow-up):** `repostFeedPost`, `submitReview`, `updateFoodProfile`, `feedPoll.*`, `followControl.*`, `groupControl.*`, `userContentControl` comments.

### Billing decision
Billing verification/sync (`verifyGooglePlaySubscription`, `refreshMyPlanStatus`, RTDN, `redeemCoupon`) is **left UNGUARDED** so a suspension can never desync/corrupt Google Play entitlement records or stop RTDN processing. Suspension is a moderation state, not a billing state. Google Play billing architecture is unchanged.

### Firestore direct-write enforcement
`firestore.rules`: reusable `accountActive()` helper (get-based; legacy/missing ⇒ active; server/Admin SDK & public reads unaffected). Applied cheaply (via `resource.data`, no extra read) to `users/{uid}` **update** so a suspended user cannot mutate its own profile directly. Broader per-collection application uses `accountActive()` (one get() per write) and is a measured follow-up — the callable guard already covers server-mediated mutations.

### Legacy-account compatibility
Users without `accountStatus` are treated as **active** everywhere (`normaliseStatus`, `requireActiveAuth`, rules `.get('accountStatus','active')`). Active + legacy users are provably unaffected (rules-emulator tests).

### Flutter suspension state model
`AccountStatusState { loading, active, suspended, error }` from the live UID-scoped `myUserDocProvider`. Policy: **SUSPENDED locks the shell; LOADING/ERROR/ACTIVE pass through (fail-open)** — never a permanent loading/error trap on a transient read; the brief pre-resolve window is backstopped server-side by `requireActiveAuth`. **Unsuspend propagates automatically** (live listener → provider re-emits `active` → shell restored; no manual cache clear). Account switch yields a fresh UID-scoped status. Localization complete (`accountSuspendedTitle/Body` ×4). No deep-link bypass: the guard is at the AppShell (wraps every authenticated branch).

### Evidence (all fresh)
- **Real HTTP receiver E2E** (Firestore emulator, `test:emulator:userAdmin`): 14 receiver + 6 guard = **20/20**. Covers GET/no-auth/wrong-secret/invalid-body/action/target/reason/NOT_FOUND, suspend persist + metadata + audit-once + idempotent retry, state-idempotent, unsuspend, rate bridge-scoped, no unrelated data mutated.
- **Rules immutability + protection** (`test:rules`, +6 → **189/189**): normal user cannot forge `accountStatus*`; suspended user cannot mutate own doc; active + legacy users can; no client can create/read/update/delete `admin_audit_events` / `admin_bridge_requests` / `admin_bridge_rate`.
- **Audit immutability:** clients denied (rules); server appends (Admin SDK); retries do NOT create duplicate audit (idempotency — E2E scenario proven).
- functions `tsc` clean · unit **1021/0** · flutter analyze clean · flutter suite **1236/0**.

---

## Phase 1C-A1.2 — COMPLETE suspension coverage across all mutation entry points

### Single source of truth + future-proof gate
`functions/src/controlCenter/suspensionPolicy.ts` classifies **every** exported Firebase Function as `BLOCK | ALLOW | NOT_APPLICABLE`. The deterministic gate `__tests__/suspensionPolicyCoverage.test.ts` (in `npm test`) FAILS if: a new export is unclassified (UNKNOWN), an entry is stale, a **BLOCK callable's body doesn't call `requireActiveAuth`**, or an **admin bridge references `requireActiveAuth`** (Part 12). This stops a future developer adding a mutation endpoint without a suspension decision.

### Full callable BLOCK/ALLOW/NOT_APPLICABLE matrix (authenticated surface)
**BLOCK (suspended → `ACCOUNT_SUSPENDED`) — every callable guarded by `requireActiveAuth`:**
`getSuggestions, nextSuggestion, getNearbyPlaces, searchCheckinPlaces, submitFeedback, seedDefaultAlgoConfig` (recommendation/cost/config); `createFeedPost, repostFeedPost, toggleLike, checkIn, submitReview, editUserPost, deleteUserPost, editUserComment, deleteUserComment, followUser, unfollowUser, muteUser, blockUser, reportContent, createFeedPoll, voteFeedPoll, closeFeedPoll` (social); `createGroupV2, joinGroupV2, addGroupMember, removeGroupMember, changeGroupRole, updateGroupSettings, pinGroupItem, createGroupPoll, voteGroupPoll, closeGroupPoll, setGroupStatus, inviteToGroup, respondGroupInvite, cancelGroupInvite, deleteGroupV2, prepareGroupImageUploadV2, finalizeGroupImageUploadV2, removeGroupImageV2, createGroupInviteLinkV2, joinGroupByInviteLinkV2, revokeGroupInviteLinkV2` (group); `updateProfile, updateFoodProfile, setNotificationPreferences, scanCalories, saveScanMeal, recalculateUserBrain, resetUserBrain, submitPlaceCorrection` (profile/Fit-AI/contribution).

**ALLOW (intentional allowlist while suspended):** `getWeeklyReport, getGroupImageUrlV2, getGroupImageUrlsV2, getGroupInviteLinkInfoV2, listGroupInviteLinksV2, searchPeopleV2` (reads); `registerPushDevice, unregisterPushDevice` (sign-in/out notification-device registry infra); `verifyGooglePlaySubscription, refreshMyPlanStatus, redeemCoupon` (billing/entitlement integrity — preserves Google Play state; Phase 1C-A1.1 decision, Part 11).

**NOT_APPLICABLE:** admin/owner-gated (`adminReviewAction, hideLegacyAutoPosts, createCoupon, backfillPeopleSearchLowerV2`), QA-only (`createNotificationFixture, createNotificationQaFixture`), scheduled (`updateBrainMetrics, mealReminderBackfill, mealReminderDispatch, expireCouponTrials, broadcastFanout`), triggers/Pub-Sub (`onReviewApproved, onPostVisibilityChanged, onCommentChanged, handleGooglePlayRtdn`), and trusted admin bridges — `controlCenterUserAdminBridge, controlCenterNotificationAdminBridge, syncPlaceCoverageToControlCenter` — which **must remain usable against a suspended target** and are never guarded.

### Direct Firestore-write enforcement (`accountActive()`)
Social/group/follow/review **create/update** paths were already server-only (`write:false`, now covered by the guarded callables). The remaining **client-direct** mutation paths now carry `accountActive()` (get-based; legacy/missing ⇒ active; server/Admin SDK & all reads unaffected):
- **Messaging:** `dm_threads` create/update, `dm_threads/messages` create.
- **Social:** `feed_posts/{id}/comments` create, `feed_posts` delete (own), `place_reviews` delete (own).
- **Group decision:** `group_sessions` create/update/delete, `group_sessions/votes` create/update.
- **Wallet:** `meal_expenses` create/update/delete, `meal_items` create/delete, `group_bills` create/update/delete, `group_bills/settlements` create/update, `budget_profiles`/`budget_periods`/`budget_alerts` write.
- **Fit / meal content:** `fitness_profiles`, `sport_preferences`, `coach_checkins`, `body_measurements` (+entries), `meal_logs` create, `workout_sessions` create, `menu_recommendations` create, `users/{uid}/meals`.
- **Profile / save:** `user_profiles`, `users/{uid}/saved_posts`, `users/{uid}/favorites` (and `users/{uid}` update from 1C-A1.1).

**Documented direct-write allowlist (intentionally NOT status-gated — verified by machine sweep of every write-capable rule, not hand-audit):** all **reads**; `deletion_requests` create (account-deletion / legal flow); `coupon_redemptions` read (billing status); `users/{uid}/notifications` update (mark-as-read only — self read-state toggle: `isRead/readAt/openedAt/status`); `events` create (telemetry); `daily_usage`, `suggestion_sessions`, `users/{uid}/suggestions` (counters/caches for already-blocked recommendation ops); `fitness_metrics`, `activity_daily`, `weekly_reports`, `wearable_connections`, `health_permissions` (automated device-health sync / derived — a shell-locked suspended client produces none); `users/{uid}` create (new-account bootstrap; blocked once the doc exists). These are deliberate, not "unguarded by omission".

### Storage enforcement boundary (Part 5)
Group media uses the **server-mediated signed-URL trusted path** (`group_images` = `read,write:false`), gated by the now-BLOCK-guarded `prepare/finalizeGroupImageUploadV2`. The three **direct** client uploads (`feed_images`, `profile_images`, `wallet_images`) **cannot** reference `accountStatus`: cross-service Firestore reads from Storage rules were **proven to fail at runtime in this project (bug 4.5B)** — see the `group_images` comment in `storage.rules` — so adding `firestore.get()` there would risk breaking uploads for ALL users. **Decision: no storage.rules change.** Compensating control: every Firestore mutation that would make such an upload visible (`createFeedPost`, `updateProfile`/`public_profiles`, wallet writes) is now suspension-blocked, so any blob a suspended client uploads is an **inert orphan** with no app-visible surface; size (5 MB) and content-type caps remain. Residual = storage-cost only (orphan blobs), not a content/privacy/social bypass. Migrating these three flows to server-mediated signed URLs is the future hardening (deferred — avoids inventing a new media architecture now).

### Evidence (all fresh)
- Deterministic coverage gate + representative-domain wiring: **npm test 1026/0** (+5 vs 1C-A1.1).
- Direct-write rules (`test:rules`, +36 → **225/225**): messaging / comment / wallet(expense,bill,budget) / group-session / Fit(profile,body,meal-log) / profile / saved-post each proven ACTIVE ✓, LEGACY ✓, SUSPENDED ✗; plus suspended can still READ own data, file `deletion_requests`, and write `events`.
- Receiver + guard E2E **20/20** unchanged; bridges verified NEVER to call `requireActiveAuth`.
- functions `tsc` clean · flutter analyze clean · flutter suite **1236/0**.
