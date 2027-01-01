/// Safe, shared notification destination contract.
///
/// The backend stores only an internal route or a typed entity reference.  This
/// resolver never accepts external URLs and deliberately returns null when a
/// target cannot be represented safely by the current app.
library;

import '../constants/app_constants.dart';

class NotificationDestinationResolver {
  const NotificationDestinationResolver._();

  static String? resolve({
    required String? type,
    String? destinationId,
    String? deepLink,
  }) {
    final normalizedType = type?.trim() ?? '';
    final id = destinationId?.trim() ?? '';
    // Pelayan menghantar pautan umum '/social' bersama ID siaran. Pautan umum
    // itu membuka feed sahaja, jadi ID siaran yang dikehendaki diutamakan.
    final generic = deepLink == RoutePaths.social &&
        id.isNotEmpty &&
        _aboutPost.contains(normalizedType);
    if (!generic && _isSafeInternalRoute(deepLink)) return deepLink;

    switch (normalizedType) {
      case 'social_reaction':
      case 'social_comment':
      case 'social_reply':
      case 'social_mention':
      case 'social_repost':
      case 'social_quote':
      case 'socialReaction':
      case 'socialComment':
      case 'socialReply':
      case 'socialMention':
      case 'socialRepost':
      case 'socialQuote':
        return id.isNotEmpty
            ? '/social/post/${Uri.encodeComponent(id)}'
            : RoutePaths.social;
      case 'social_follow':
      case 'socialFollow':
        return id.isNotEmpty ? '/u/$id' : null;
      // PROMPT 2.2A — an invitee may NOT access the private group yet, so we do
      // NOT route to /groups/{id} (which would deny). Route to the existing
      // Groups-tab pending-invite inbox, which lists ONLY the current user's own
      // active invites (invitee == self). This safely handles every case:
      // active→shows the invite card (accept/decline); wrong-recipient→not in
      // their list (no exposure); accepted/declined/revoked/expired/missing→not
      // pending→not shown (safe). No new screen; reuses respondGroupInvite UI.
      case 'group_invite':
      case 'groupInvite':
        return '/social?tab=groups';
      case 'group_invite_accepted':
      case 'group_update':
      case 'groupInviteAccepted':
      case 'groupUpdate':
        return id.isNotEmpty ? '/groups/$id' : '/social?tab=groups';
      case 'tongtong_bill_created':
      case 'tongtongBillCreated':
        return id.isNotEmpty ? '/tong-tong/${Uri.encodeComponent(id)}' : null;
      case 'weekly_report_ready':
      case 'weeklyReportReady':
      case 'fit_reminder':
      case 'meal_reminder':
      case 'fitReminder':
      case 'mealReminder':
      case 'fit_coach':
      case 'fitCoach':
        return RoutePaths.fitToday;
      case 'subscription_updated':
      case 'subscription_started':
      case 'subscription_renewed':
      case 'subscription_cancelled':
      case 'trial_ending':
      case 'payment_issue':
      case 'subscriptionUpdated':
      case 'subscriptionStarted':
      case 'subscriptionRenewed':
      case 'subscriptionCancelled':
      case 'trialEnding':
      case 'paymentIssue':
      case 'subscription':
        return RoutePaths.paywall;
      case 'restaurant':
      case 'food_suggestion':
      case 'foodSuggestion':
      case 'reminder':
        return id.isNotEmpty ? '/restaurant/$id' : null;
      case 'social':
        return id.isNotEmpty ? '/u/$id' : RoutePaths.social;
      case 'group':
        return id.isNotEmpty ? '/groups/$id' : '/social?tab=groups';
      case 'coupon':
        return '/coupon';
      case 'support':
        return '/support';
      case 'system':
        return _isSafeInternalRoute(id) ? id : null;
      // Account-security, campaign, payment and system records are still
      // useful in the center, but do not navigate until a safe screen exists.
      default:
        return null;
    }
  }

  static const _aboutPost = {
    'social_reaction', 'social_comment', 'social_reply', 'social_mention', //
    'social_repost', 'social_quote', 'socialReaction', 'socialComment', //
    'socialReply', 'socialMention', 'socialRepost', 'socialQuote',
  };

  static bool _isSafeInternalRoute(String? value) {
    if (value == null || !value.startsWith('/') || value.startsWith('//')) {
      return false;
    }
    return !value.contains('://') && !value.contains('..');
  }
}
