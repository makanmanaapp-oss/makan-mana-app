/**
 * Phase 1C-A1.2 — SINGLE SOURCE OF TRUTH for account-suspension policy across
 * EVERY exported Firebase Function.
 *
 * Each exported symbol in `src/index.ts` MUST have exactly one entry here with a
 * policy of BLOCK / ALLOW / NOT_APPLICABLE. The deterministic coverage test
 * (`__tests__/suspensionPolicyCoverage.test.ts`) fails if:
 *   - any exported function is missing here (an unclassified new endpoint), or
 *   - any entry here is not actually exported (stale), or
 *   - any BLOCK callable's body does not call `requireActiveAuth`, or
 *   - any admin bridge accidentally calls `requireActiveAuth` (Part 12).
 *
 * This module is PURE DATA (no Firebase imports) so it compiles under both the
 * production and the test tsconfig, and can be diffed/reviewed as documentation.
 *
 * Policy meanings:
 *   BLOCK          — authenticated user operation a suspended account must NOT use.
 *                    Callables in this class MUST call requireActiveAuth(request).
 *   ALLOW          — authenticated operation intentionally permitted while
 *                    suspended (self reads, sign-out infra, billing/entitlement
 *                    integrity, notification-device registry). Deliberate allowlist.
 *   NOT_APPLICABLE — not a user-initiated app mutation: admin/owner-gated,
 *                    QA-only, scheduled, trigger, Pub/Sub, or a trusted admin
 *                    bridge. Admin bridges MUST remain usable against a suspended
 *                    target, so they are never guarded.
 */

export type SuspensionPolicy = "BLOCK" | "ALLOW" | "NOT_APPLICABLE";

export type FunctionType =
  | "callable"
  | "http"
  | "scheduled"
  | "trigger"
  | "pubsub";

export interface PolicyEntry {
  readonly policy: SuspensionPolicy;
  readonly type: FunctionType;
  readonly category: string;
  /** Path relative to `functions/src`, used by the coverage test. */
  readonly file: string;
}

/**
 * Every exported Firebase Function. Keep in sync with src/index.ts — the
 * coverage test enforces the bidirectional match.
 */
export const SUSPENSION_POLICY: Readonly<Record<string, PolicyEntry>> = {
  // ---- Recommendation / cost (BLOCK) ----
  getSuggestions: {policy: "BLOCK", type: "callable", category: "recommendation/cost", file: "callable/getSuggestions.ts"},
  getSuggestionsOwn: {policy: "BLOCK", type: "callable", category: "recommendation/cost", file: "callable/getSuggestions.ts"},
  nextSuggestion: {policy: "BLOCK", type: "callable", category: "recommendation/cost", file: "callable/nextSuggestion.ts"},
  nextSuggestionOwn: {policy: "BLOCK", type: "callable", category: "recommendation/cost", file: "callable/nextSuggestion.ts"},
  getNearbyPlaces: {policy: "BLOCK", type: "callable", category: "recommendation/cost", file: "callable/getNearbyPlaces.ts"},
  getNearbyPlacesOwn: {policy: "BLOCK", type: "callable", category: "recommendation/cost", file: "callable/getNearbyPlacesOwn.ts"},
  searchCheckinPlaces: {policy: "BLOCK", type: "callable", category: "recommendation/cost", file: "callable/searchCheckinPlaces.ts"},
  searchCheckinPlacesOwn: {policy: "BLOCK", type: "callable", category: "recommendation/cost", file: "callable/searchCheckinPlaces.ts"},
  setPlaceVouch: {policy: "BLOCK", type: "callable", category: "restaurant-engagement", file: "callable/placeVouchControl.ts"},
  submitFeedback: {policy: "BLOCK", type: "callable", category: "recommendation/feedback", file: "callable/submitFeedback.ts"},
  seedDefaultAlgoConfig: {policy: "BLOCK", type: "callable", category: "config-bootstrap", file: "callable/seedDefaultAlgoConfig.ts"},

  // ---- Social mutation (BLOCK) ----
  createFeedPost: {policy: "BLOCK", type: "callable", category: "social", file: "callable/createFeedPost.ts"},
  repostFeedPost: {policy: "BLOCK", type: "callable", category: "social", file: "callable/repostFeedPost.ts"},
  toggleLike: {policy: "BLOCK", type: "callable", category: "social", file: "callable/toggleLike.ts"},
  checkIn: {policy: "BLOCK", type: "callable", category: "social", file: "callable/checkIn.ts"},
  submitReview: {policy: "BLOCK", type: "callable", category: "social", file: "callable/submitReview.ts"},
  editUserPost: {policy: "BLOCK", type: "callable", category: "social", file: "callable/userContentControl.ts"},
  deleteUserPost: {policy: "BLOCK", type: "callable", category: "social", file: "callable/userContentControl.ts"},
  editUserComment: {policy: "BLOCK", type: "callable", category: "social", file: "callable/userContentControl.ts"},
  deleteUserComment: {policy: "BLOCK", type: "callable", category: "social", file: "callable/userContentControl.ts"},
  followUser: {policy: "BLOCK", type: "callable", category: "social", file: "callable/followControl.ts"},
  unfollowUser: {policy: "BLOCK", type: "callable", category: "social", file: "callable/followControl.ts"},
  muteUser: {policy: "BLOCK", type: "callable", category: "social", file: "callable/followControl.ts"},
  blockUser: {policy: "BLOCK", type: "callable", category: "social", file: "callable/followControl.ts"},
  reportContent: {policy: "BLOCK", type: "callable", category: "social", file: "callable/followControl.ts"},
  createFeedPoll: {policy: "BLOCK", type: "callable", category: "social", file: "callable/feedPoll.ts"},
  voteFeedPoll: {policy: "BLOCK", type: "callable", category: "social", file: "callable/feedPoll.ts"},
  closeFeedPoll: {policy: "BLOCK", type: "callable", category: "social", file: "callable/feedPoll.ts"},

  // ---- Group mutation (BLOCK) ----
  createGroupV2: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupControl.ts"},
  joinGroupV2: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupControl.ts"},
  addGroupMember: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupControl.ts"},
  removeGroupMember: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupControl.ts"},
  changeGroupRole: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupControl.ts"},
  updateGroupSettings: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupControl.ts"},
  pinGroupItem: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupControl.ts"},
  createGroupPoll: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupPoll.ts"},
  voteGroupPoll: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupPoll.ts"},
  closeGroupPoll: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupPoll.ts"},
  setGroupStatus: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupPoll.ts"},
  inviteToGroup: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupInvites.ts"},
  respondGroupInvite: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupInvites.ts"},
  cancelGroupInvite: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupInvites.ts"},
  deleteGroupV2: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupInvites.ts"},
  prepareGroupImageUploadV2: {policy: "BLOCK", type: "callable", category: "group/media", file: "callable/groupImageControl.ts"},
  finalizeGroupImageUploadV2: {policy: "BLOCK", type: "callable", category: "group/media", file: "callable/groupImageControl.ts"},
  removeGroupImageV2: {policy: "BLOCK", type: "callable", category: "group/media", file: "callable/groupImageControl.ts"},
  createGroupInviteLinkV2: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupInviteLinkControl.ts"},
  joinGroupByInviteLinkV2: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupInviteLinkControl.ts"},
  revokeGroupInviteLinkV2: {policy: "BLOCK", type: "callable", category: "group", file: "callable/groupInviteLinkControl.ts"},

  // ---- Profile / preferences / Fit-AI mutation (BLOCK) ----
  updateProfile: {policy: "BLOCK", type: "callable", category: "profile", file: "callable/updateProfile.ts"},
  updateFoodProfile: {policy: "BLOCK", type: "callable", category: "profile", file: "callable/updateFoodProfile.ts"},
  setNotificationPreferences: {policy: "BLOCK", type: "callable", category: "settings", file: "callable/notificationPreferences.ts"},
  scanCalories: {policy: "BLOCK", type: "callable", category: "fit/ai", file: "callable/scanCalories.ts"},
  saveScanMeal: {policy: "BLOCK", type: "callable", category: "fit/meal", file: "callable/saveScanMeal.ts"},
  recalculateUserBrain: {policy: "BLOCK", type: "callable", category: "ai/brain", file: "callable/recalculateUserBrain.ts"},
  resetUserBrain: {policy: "BLOCK", type: "callable", category: "ai/brain", file: "callable/resetUserBrain.ts"},
  submitPlaceCorrection: {policy: "BLOCK", type: "callable", category: "contribution", file: "callable/submitPlaceCorrection.ts"},

  // ---- ALLOW: reads while suspended ----
  getWeeklyReport: {policy: "ALLOW", type: "callable", category: "read/report", file: "callable/getWeeklyReport.ts"},
  getGroupImageUrlV2: {policy: "ALLOW", type: "callable", category: "read/media", file: "callable/groupImageControl.ts"},
  getGroupImageUrlsV2: {policy: "ALLOW", type: "callable", category: "read/media", file: "callable/groupImageControl.ts"},
  getGroupInviteLinkInfoV2: {policy: "ALLOW", type: "callable", category: "read", file: "callable/groupInviteLinkControl.ts"},
  listGroupInviteLinksV2: {policy: "ALLOW", type: "callable", category: "read", file: "callable/groupInviteLinkControl.ts"},
  searchPeopleV2: {policy: "ALLOW", type: "callable", category: "read/search", file: "callable/peopleSearchControl.ts"},

  // ---- ALLOW: notification-device registry (sign-in/out infra) ----
  registerPushDevice: {policy: "ALLOW", type: "callable", category: "notif-infra", file: "callable/pushDeviceControl.ts"},
  unregisterPushDevice: {policy: "ALLOW", type: "callable", category: "notif-infra", file: "callable/pushDeviceControl.ts"},

  // ---- ALLOW: billing / entitlement integrity (preserve Google Play state) ----
  verifyGooglePlaySubscription: {policy: "ALLOW", type: "callable", category: "billing", file: "callable/verifyGooglePlaySubscription.ts"},
  refreshMyPlanStatus: {policy: "ALLOW", type: "callable", category: "billing", file: "callable/refreshMyPlanStatus.ts"},
  redeemCoupon: {policy: "ALLOW", type: "callable", category: "billing", file: "callable/redeemCoupon.ts"},

  // ---- NOT_APPLICABLE: admin/owner-gated callables ----
  adminReviewAction: {policy: "NOT_APPLICABLE", type: "callable", category: "admin", file: "callable/adminReviewAction.ts"},
  hideLegacyAutoPosts: {policy: "NOT_APPLICABLE", type: "callable", category: "admin", file: "callable/hideLegacyAutoPosts.ts"},
  createCoupon: {policy: "NOT_APPLICABLE", type: "callable", category: "admin", file: "callable/createCoupon.ts"},
  backfillPeopleSearchLowerV2: {policy: "NOT_APPLICABLE", type: "callable", category: "admin", file: "callable/peopleSearchBackfillControl.ts"},
  createNotificationFixture: {policy: "NOT_APPLICABLE", type: "callable", category: "qa-only", file: "callable/createNotificationFixture.ts"},
  createNotificationQaFixture: {policy: "NOT_APPLICABLE", type: "callable", category: "qa-only", file: "callable/createNotificationQaFixture.ts"},

  // ---- NOT_APPLICABLE: scheduled ----
  updateBrainMetrics: {policy: "NOT_APPLICABLE", type: "scheduled", category: "background", file: "scheduled/updateBrainMetrics.ts"},
  mealReminderBackfill: {policy: "NOT_APPLICABLE", type: "scheduled", category: "background", file: "scheduled/mealReminders.ts"},
  mealReminderDispatch: {policy: "NOT_APPLICABLE", type: "scheduled", category: "background", file: "scheduled/mealReminders.ts"},
  expireCouponTrials: {policy: "NOT_APPLICABLE", type: "scheduled", category: "background", file: "scheduled/expireCouponTrials.ts"},
  broadcastFanout: {policy: "NOT_APPLICABLE", type: "scheduled", category: "background", file: "scheduled/notificationBroadcast.ts"},

  // ---- NOT_APPLICABLE: triggers / Pub/Sub ----
  onReviewApproved: {policy: "NOT_APPLICABLE", type: "trigger", category: "background", file: "triggers/onReviewApproved.ts"},
  onPostVisibilityChanged: {policy: "NOT_APPLICABLE", type: "trigger", category: "background", file: "triggers/onPostVisibilityChanged.ts"},
  onCommentChanged: {policy: "NOT_APPLICABLE", type: "trigger", category: "background", file: "triggers/onCommentChanged.ts"},
  handleGooglePlayRtdn: {policy: "NOT_APPLICABLE", type: "pubsub", category: "billing/system", file: "triggers/handleGooglePlayRtdn.ts"},

  // ---- NOT_APPLICABLE: trusted admin bridges (MUST stay usable on suspended targets) ----
  controlCenterUserAdminBridge: {policy: "NOT_APPLICABLE", type: "http", category: "admin-bridge", file: "controlCenter/userAdminBridge.ts"},
  controlCenterNotificationAdminBridge: {policy: "NOT_APPLICABLE", type: "http", category: "admin-bridge", file: "triggers/controlCenterNotificationAdminBridge.ts"},
  syncPlaceCoverageToControlCenter: {policy: "NOT_APPLICABLE", type: "http", category: "admin-bridge", file: "controlCenter/placeCoverageSync.ts"},
};

/** Admin bridges that must NEVER call requireActiveAuth (Part 12). */
export const ADMIN_BRIDGE_NAMES: readonly string[] = [
  "controlCenterUserAdminBridge",
  "controlCenterNotificationAdminBridge",
  "syncPlaceCoverageToControlCenter",
];
