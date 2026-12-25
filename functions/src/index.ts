import {setGlobalOptions} from "firebase-functions/v2";

import {REGION} from "./config/constants";

setGlobalOptions({region: REGION, maxInstances: 10});

export {getSuggestions, getSuggestionsOwn} from "./callable/getSuggestions";
export {getNearbyPlaces} from "./callable/getNearbyPlaces";
export {getNearbyPlacesOwn} from "./callable/getNearbyPlacesOwn";
export {searchCheckinPlaces, searchCheckinPlacesOwn} from "./callable/searchCheckinPlaces";
export {setPlaceVouch} from "./callable/placeVouchControl";
export {submitFeedback} from "./callable/submitFeedback";
export {seedDefaultAlgoConfig} from "./callable/seedDefaultAlgoConfig";
export {updateBrainMetrics} from "./scheduled/updateBrainMetrics";
export {recalculateUserBrain} from "./callable/recalculateUserBrain";
export {resetUserBrain} from "./callable/resetUserBrain";
export {createFeedPost} from "./callable/createFeedPost";
export {repostFeedPost} from "./callable/repostFeedPost";
export {toggleLike} from "./callable/toggleLike";
export {checkIn} from "./callable/checkIn";
export {submitReview} from "./callable/submitReview";
export {getWeeklyReport} from "./callable/getWeeklyReport";
export {onReviewApproved} from "./triggers/onReviewApproved";
export {onPostVisibilityChanged} from "./triggers/onPostVisibilityChanged";
export {onCommentChanged} from "./triggers/onCommentChanged";
export {updateProfile} from "./callable/updateProfile";
export {scanCalories} from "./callable/scanCalories";
export {saveScanMeal} from "./callable/saveScanMeal";
export {adminReviewAction} from "./callable/adminReviewAction";
export {hideLegacyAutoPosts} from "./callable/hideLegacyAutoPosts";
export {mealReminderBackfill, mealReminderDispatch} from "./scheduled/mealReminders";
export {
  editUserPost,
  deleteUserPost,
  editUserComment,
  deleteUserComment,
} from "./callable/userContentControl";
// V4 Social + Group
export {
  followUser,
  unfollowUser,
  muteUser,
  blockUser,
  reportContent,
} from "./callable/followControl";
export {
  createGroupV2,
  joinGroupV2,
  addGroupMember,
  removeGroupMember,
  changeGroupRole,
  updateGroupSettings,
  pinGroupItem,
} from "./callable/groupControl";
// HOTFIX 4.5C — imej grup server-mediated V2 (signed upload/resolve).
export {
  prepareGroupImageUploadV2,
  finalizeGroupImageUploadV2,
  getGroupImageUrlV2,
  getGroupImageUrlsV2,
  removeGroupImageV2,
} from "./callable/groupImageControl";
// HOTFIX 4.6 — secure group invite links + people search.
export {
  createGroupInviteLinkV2,
  getGroupInviteLinkInfoV2,
  joinGroupByInviteLinkV2,
  revokeGroupInviteLinkV2,
  listGroupInviteLinksV2,
} from "./callable/groupInviteLinkControl";
export {searchPeopleV2} from "./callable/peopleSearchControl";
// HOTFIX 4.6A — admin-gated people-search backfill (dry-run by default).
export {backfillPeopleSearchLowerV2} from "./callable/peopleSearchBackfillControl";
export {
  createGroupPoll,
  voteGroupPoll,
  closeGroupPoll,
  setGroupStatus,
} from "./callable/groupPoll";
// FIX 3: jemputan grup peribadi + pemadaman grup selamat (owner soft-delete).
export {
  inviteToGroup,
  respondGroupInvite,
  cancelGroupInvite,
  deleteGroupV2,
} from "./callable/groupInvites";
export {updateFoodProfile} from "./callable/updateFoodProfile";
// PROMPT 12: kupon Pro Trial
export {redeemCoupon} from "./callable/redeemCoupon";
export {refreshMyPlanStatus} from "./callable/refreshMyPlanStatus";
// FINAL PRE-AAB — verifikasi langganan Google Play (server-authoritative).
export {prepareGooglePlayBilling} from "./callable/prepareGooglePlayBilling";
export {prepareAppleBilling} from "./callable/prepareAppleBilling";
export {verifyGooglePlaySubscription} from "./callable/verifyGooglePlaySubscription";
export {verifyAppleSubscription} from "./callable/verifyAppleSubscription";
export {appStoreServerNotifications} from "./callable/appStoreServerNotifications";
export {handleGooglePlayRtdn} from "./triggers/handleGooglePlayRtdn";
export {createCoupon} from "./callable/createCoupon";
export {expireCouponTrials} from "./scheduled/expireCouponTrials";
// Notification V2 - push device registry + user preferences.
export {registerPushDevice, unregisterPushDevice} from "./callable/pushDeviceControl";
export {setNotificationPreferences} from "./callable/notificationPreferences";

// Phase 1.14A — callable pembetulan dipercayai (BELUM DI-DEPLOY; berpagar-pemilik).
export {submitPlaceCorrection} from "./callable/submitPlaceCorrection";
export {nextSuggestion, nextSuggestionOwn} from "./callable/nextSuggestion";
export {onLegacyRecommendationSkipped} from "./triggers/onLegacyRecommendationSkipped";
// Notification V2 - trusted Control Center test bridge.
export {controlCenterNotificationAdminBridge} from "./triggers/controlCenterNotificationAdminBridge";

// Notification V2 - bounded broadcast worker; runtime gates remain OFF unless explicitly enabled.
export {broadcastFanout} from "./scheduled/notificationBroadcast";

// Notification V2 - Supabase control-plane claim/sync worker.
export {broadcastControlPlaneSync} from "./scheduled/notificationBroadcastControlPlane";

// Control Center — privacy-safe production sync/control bridges.
export {syncPlaceCoverageToControlCenter} from "./controlCenter/placeCoverageSync";
export {
  syncAiBrainToControlCenter,
  syncAiBrainProfileMirrorToControlCenter,
} from "./controlCenter/aiBrainSync";
export {syncPlaceReferencesToControlCenter} from "./controlCenter/placeReferenceSync";
export {
  syncUserToDataVault,
  syncSocialPostToDataVault,
  syncAiBrainProfileToDataVault,
  reconcileUniversalDataVault,
} from "./controlCenter/dataVaultSync";
export {controlCenterAiBrainAdminBridge} from "./controlCenter/aiBrainAdminBridge";
export {controlCenterMasterPlaceAdminBridge} from "./controlCenter/masterPlaceAdminBridge";
export {
  syncSubscriptionsToControlCenter,
  syncSubscriptionsToControlCenterEvery5Hours,
} from "./controlCenter/subscriptionMirrorSync";
export {
  syncUsersToControlCenter,
  syncUsersToControlCenterEvery5Hours,
} from "./controlCenter/userMirrorSync";
export {
  syncCouponsToControlCenter,
  syncCouponsToControlCenterEvery5Hours,
} from "./controlCenter/couponMirrorSync";
export {controlCenterCouponAdminBridge} from "./controlCenter/couponAdminBridge";

// Upgrade 1D + Wave 2 — Firebase-authenticated merchant proposal bridge.
export {
  getMyMerchantState,
  registerMerchantAccount,
  submitMerchantPlaceClaim,
  submitMerchantPlace,
  submitMerchantProfileUpdate,
} from "./callable/merchantBusiness";

// Wave 2 — authenticated, read-only public projection of the active canonical publication.
export {getRestaurantProfileV2} from "./callable/getRestaurantProfileV2";

// Wave 3B — restaurant Content & Engagement (server-authorized; reuses feed_posts,
// separate restaurant-follow + first-class menu comments). No final UI in 3B.
export {createRestaurantPost} from "./callable/createRestaurantPost";
export {followRestaurant, unfollowRestaurant} from "./callable/restaurantFollowControl";
export {createMenuComment} from "./callable/menuCommentControl";
export {replyToRestaurantMenuComment} from "./callable/restaurantReplyControl";

// Wave 5 — CMS & Discovery. Runtime projection for mobile, the ONE trusted
// Control Center -> Firebase CMS bridge, and the narrow CMS mirror. All reuse
// the existing Wave 3C/4 transports. NOT DEPLOYED.
export {getCmsContent} from "./callable/getCmsContent";
export {controlCenterCmsAdminBridge} from "./controlCenter/cmsAdminBridge";
export {controlCenterCmsMediaUpload} from "./controlCenter/cmsMediaBridge";
export {
  mirrorCmsContentOnWrite,
  reconcileCmsMirrorDaily,
  mirrorCmsCollectionOnWrite,
  reconcileCmsCollectionMirrorDaily,
} from "./controlCenter/cmsMirrorSync";

// Wave 4 — the ONE trusted Control Center -> Firebase commercial bridge, and
// the narrow Firebase -> Control Center promotion mirror. Both reuse the
// existing Wave 3C transports (bearer secret + /api/internal/sync/mirror).
// NOT DEPLOYED.
export {controlCenterPromotionAdminBridge} from "./controlCenter/promotionAdminBridge";
export {
  mirrorPromotionOnWrite,
  reconcilePromotionMirrorDaily,
} from "./controlCenter/promotionMirrorSync";

// Wave 4 — Commercial Tools: merchant promotion write plane. Reuses the Wave 3
// merchant bridge authorization unchanged; `restaurant_promotions` stays
// server-write-only under rules, so these are the entire write surface.
export {
  listMerchantPromotions,
  createPromotion,
  updatePromotion,
  setPromotionStatus,
} from "./callable/merchantPromotionControl";

// Wave 3C — narrow read-only engagement mirror (Firebase -> Control Center) and
// the Firebase-authoritative menu-comment moderation receiver. NOT DEPLOYED.
// Primary freshness path: event-driven Firestore triggers (restaurant posts +
// menu comments). The manual/scheduled reconcilers below are drift repair only.
export {
  onRestaurantPostMirrorWrite,
  onMenuCommentMirrorWrite,
} from "./triggers/onEngagementMirrorWrite";
export {
  syncSocialEngagementToControlCenter,
  syncSocialEngagementToControlCenterEvery5Hours,
} from "./controlCenter/socialEngagementMirrorSync";
export {controlCenterSocialModerationBridge} from "./controlCenter/socialModerationBridge";

// Wave 6 — Merchant Analytics. Aggregates are derived SERVER-SIDE from the
// existing `events/` stream plus the server-authoritative follow and menu
// comment collections; a client can append a raw event but can never write a
// counter. The read plane reuses the Wave 1 merchant authorization unchanged.
export {getMerchantAnalytics} from "./callable/getMerchantAnalytics";
export {
  aggregateAnalyticsEventOnCreate,
  aggregateRestaurantFollowOnCreate,
  aggregateRestaurantUnfollowOnDelete,
  aggregateMenuCommentOnCreate,
  reconcileAnalyticsDaily,
} from "./analytics/analyticsJobs";
export {
  mirrorAnalyticsDailyOnWrite,
  reconcileAnalyticsMirrorDaily,
} from "./controlCenter/analyticsMirrorSync";

// B5 — CMS banner analytics. A SEPARATE aggregate from merchant analytics: a
// banner belongs to a placement, not to a restaurant.
export {
  aggregateCmsAnalyticsEventOnCreate,
  reconcileCmsAnalyticsDaily,
} from "./analytics/cmsAnalyticsJobs";
export {
  mirrorCmsAnalyticsOnWrite,
  reconcileCmsAnalyticsMirrorDaily,
} from "./controlCenter/cmsAnalyticsMirrorSync";
