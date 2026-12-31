import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/app_states.dart';
import '../models/place_summary.dart';
import 'localization/app_localizations.dart';

import '../core/constants/app_constants.dart';
import '../core/entitlement/entitlement.dart';
import '../core/events/event_types.dart';
import '../core/own_data/own_data_place.dart' show MealTime;
import '../core/utils/app_store.dart';
import '../features/badges/badge_screen.dart';
import '../features/add_shop/add_shop_screen.dart';
import '../features/admin/admin_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/phone_login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/explore/own_data/own_data_explore_entry.dart';
import '../features/saved_places/save_guide_screen.dart';
import '../features/saved_places/saved_places_screen.dart';
import '../features/fit/fit_extras_screens.dart';
import '../features/fit/fit_monitor_screen.dart';
import '../features/fit/fit_onboarding_screen.dart';
import '../features/fit/fit_today_screen.dart';
import '../features/fit/fit_view_logger.dart';
import '../features/fit/sport_menu_screen.dart';
import '../features/fit/sport_plan_screen.dart';
import '../features/fit/sport_moods_screen.dart';
import '../features/history/history_screen.dart';
import '../features/home/home_screen.dart';
import '../features/language/language_screen.dart';
import '../features/legal/legal_screens.dart';
import '../features/meal_time/meal_places_screen.dart';
import '../features/merchant/merchant_center_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/paywall/coupon_screen.dart';
import '../features/paywall/paywall_screen.dart';
import '../features/place_corrections/correction_providers.dart';
import '../features/place_corrections/submission_history_screen.dart';
import '../features/privacy/privacy_screen.dart';
import '../features/pro/calorie_scan_screen.dart';
import '../features/pro/coach_screen.dart';
import '../features/pro/diet_goal_screen.dart';
import '../features/pro/group_decision_screen.dart';
import '../features/pro/meal_plan_screen.dart';
import '../features/pro/pro_hub_screen.dart';
import '../features/pro/weekly_report_screen.dart';
import '../features/profile/edit_profile_screen.dart';
import '../features/profile/extras_screens.dart';
import '../features/profile/food_preference_screens.dart';
import '../features/profile/profile_makanan_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/restaurant/restaurant_detail_screen.dart';
import '../features/reviews/rating_page.dart';
import '../features/settings/settings_screen.dart';
import '../features/notifications/notification_settings_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/groups/group_bills_screen.dart';
import '../features/groups/group_hub_screen.dart';
import '../features/groups/group_invite_preview_screen.dart';
import '../features/groups/group_settings_screen.dart';
import '../features/social/compose_sheet.dart';
import '../features/social/edit_food_profile_screen.dart';
import '../features/social/feed_screen.dart';
import '../features/social/follow_list_screen.dart';
import '../features/dm/dm_conversation_screen.dart';
import '../features/dm/dm_inbox_screen.dart';
import '../features/social/food_profile_screen.dart';
import '../features/social/media_viewer_screen.dart';
import '../features/social/my_activity_screen.dart';
import '../features/social/social_providers.dart';
import '../features/social/threads/post_screen.dart';
import '../features/social/threads/search_screen.dart';
import '../features/tongtong/tongtong_screens.dart';
import '../features/wallet/wallet_models.dart';
import '../features/wallet/wallet_screens.dart';
import '../features/splash/splash_screen.dart';
import '../features/suggestions/suggestion_screen.dart';
import '../features/theme_picker/theme_picker_screen.dart';
import '../features/notifications/notification_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: RoutePaths.splash,
    errorBuilder: (context, state) => const _LostPage(),
    routes: [
      GoRoute(
        path: RoutePaths.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: RoutePaths.language,
        builder: (context, state) => const LanguageScreen(),
      ),
      GoRoute(
        path: RoutePaths.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: RoutePaths.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      StatefulShellRoute(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        navigatorContainerBuilder: buildMainNavigationContainer,
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: RoutePaths.home,
              builder: (context, state) => const HomeScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: RoutePaths.explore,
              builder: (context, state) => const OwnDataExploreEntry(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: RoutePaths.history,
              builder: (context, state) => const HistoryScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: RoutePaths.profile,
              builder: (context, state) => const ProfileScreen(),
            ),
          ]),
        ],
      ),
      GoRoute(
        path: RoutePaths.breakfast,
        builder: (context, state) =>
            const MealPlacesScreen(meal: MealTime.breakfast),
      ),
      GoRoute(
        path: RoutePaths.lunch,
        builder: (context, state) => const MealPlacesScreen(meal: MealTime.lunch),
      ),
      GoRoute(
        path: RoutePaths.night,
        builder: (context, state) => const MealPlacesScreen(meal: MealTime.night),
      ),
      GoRoute(
        path: RoutePaths.addShop,
        builder: (context, state) => const AddShopScreen(),
      ),
      GoRoute(
        path: RoutePaths.badges,
        builder: (context, state) => const BadgeScreen(),
      ),
      GoRoute(
        path: RoutePaths.suggestion,
        builder: (context, state) => const SuggestionScreen(),
      ),
      GoRoute(
        path: RoutePaths.restaurant,
        builder: (context, state) => RestaurantDetailScreen(
          placeId: state.pathParameters['placeId'] ?? '',
          initialPlace:
              state.extra is PlaceSummary ? state.extra as PlaceSummary : null,
        ),
      ),
      GoRoute(
        path: RoutePaths.paywall,
        builder: (context, state) => PaywallScreen(
          args: state.extra is PaywallArgs ? state.extra as PaywallArgs : null,
        ),
      ),
      GoRoute(
        path: RoutePaths.themePicker,
        builder: (context, state) => const ThemePickerScreen(),
      ),
      GoRoute(
        path: RoutePaths.privacy,
        builder: (context, state) => const PrivacyScreen(),
      ),
      GoRoute(
        path: RoutePaths.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: RoutePaths.notificationSettings,
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: RoutePaths.merchantCenter,
        builder: (context, state) => const MerchantCenterScreen(),
      ),
      GoRoute(
        path: RoutePaths.fitToday,
        builder: (context, state) => const FitViewLogger(
          eventType: EventType.fitTodayViewed,
          sourceScreen: 'fit_today',
          child: FitTodayScreen(),
        ),
      ),
      GoRoute(
        path: RoutePaths.fitMonitor,
        builder: (context, state) => const FitViewLogger(
          eventType: EventType.monitorViewed,
          sourceScreen: 'fit_monitor',
          child: FitMonitorScreen(),
        ),
      ),
      GoRoute(
        path: RoutePaths.fitOnboarding,
        builder: (context, state) => const FitOnboardingScreen(),
      ),
      GoRoute(
        path: RoutePaths.fitSportMoods,
        builder: (context, state) => const SportMoodsScreen(),
      ),
      GoRoute(
        path: RoutePaths.fitSportMenu,
        builder: (context, state) => const SportMenuScreen(),
      ),
      GoRoute(
        path: RoutePaths.fitSportPlan,
        builder: (context, state) => SportPlanScreen(
            sport: state.extra is String ? state.extra! as String : null),
      ),
      GoRoute(
        path: RoutePaths.fitReports,
        builder: (context, state) => const FitReportsScreen(),
      ),
      GoRoute(
        path: RoutePaths.fitWearables,
        builder: (context, state) => const FitWearablesScreen(),
      ),
      GoRoute(
        path: RoutePaths.fitHealthPermissions,
        builder: (context, state) => const HealthPermissionsScreen(),
      ),
      // V4: Meal Wallet.
      GoRoute(
        path: RoutePaths.mealWallet,
        builder: (context, state) => const MealWalletScreen(),
      ),
      GoRoute(
        path: RoutePaths.mealWalletAdd,
        builder: (context, state) {
          final extra = state.extra as Map<String, String?>?;
          return AddExpenseScreen(
            placeId: extra?['placeId'],
            placeName: extra?['placeName'],
          );
        },
      ),
      GoRoute(
        path: RoutePaths.mealWalletBudget,
        builder: (context, state) => const BudgetSettingsScreen(),
      ),
      // V4: Tong-Tong Bill.
      GoRoute(
        path: RoutePaths.tongTong,
        builder: (context, state) => const TongTongListScreen(),
      ),
      GoRoute(
        path: RoutePaths.tongTongCreate,
        builder: (context, state) =>
            CreateBillScreen(seed: state.extra as MealExpense?),
      ),
      GoRoute(
        path: '/tong-tong/:billId',
        builder: (context, state) =>
            BillDetailScreen(billId: state.pathParameters['billId'] ?? ''),
      ),
      // V4: My Activity.
      GoRoute(
        path: RoutePaths.myActivity,
        builder: (context, state) => const MyActivityScreen(),
      ),
      // PART 1 Phase 1.11 — sejarah laporan pelapor (titik masuk flag-gated).
      GoRoute(
        path: RoutePaths.placeReports,
        builder: (context, state) => Consumer(
          builder: (context, ref, _) => SubmissionHistoryScreen(
            repository: ref.watch(placeCorrectionRepositoryProvider),
          ),
        ),
      ),
      GoRoute(
        path: RoutePaths.social,
        // ?tab=groups → buka terus tab Grup (inbox jemputan) untuk group_invite.
        builder: (context, state) => FeedScreen(
          initialTab: FeedScreen.tabIndexFor(state.uri.queryParameters['tab']),
        ),
      ),
      GoRoute(
        path: '/social/search',
        builder: (context, state) =>
            ThreadSearchScreen(query: state.uri.queryParameters['q'] ?? ''),
      ),
      GoRoute(
        path: '/social/post/:postId',
        builder: (context, state) => PostScreen(
          postId: state.pathParameters['postId'] ?? '',
          initial:
              state.extra is FeedPostData ? state.extra as FeedPostData : null,
        ),
      ),
      // Front Page Redesign 1 — Notification Center.
      GoRoute(
        path: RoutePaths.notifications,
        builder: (context, state) => const NotificationScreen(),
      ),
      // SP10.3: skrin daftar berasingan (bukan toggle dlm login).
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      // SP10.1B: log masuk nombor telefon (OTP sebenar).
      GoRoute(
        path: '/phone-login',
        builder: (context, state) => const PhoneLoginScreen(),
      ),
      // PROMPT 12: tebus kod kupon → Pro Trial.
      GoRoute(
        path: '/coupon',
        // App Store tidak membenarkan kod membuka ciri berbayar.
        redirect: (_, __) => isAppleStore ? RoutePaths.paywall : null,
        builder: (context, state) => const CouponScreen(),
      ),
      // PROMPT 11: halaman legal in-app (wajib sebelum public beta).
      GoRoute(
        path: '/terms',
        builder: (context, state) => const TermsScreen(),
      ),
      GoRoute(
        path: '/guidelines',
        builder: (context, state) => const CommunityGuidelinesScreen(),
      ),
      GoRoute(
        path: '/support',
        builder: (context, state) => const SupportScreen(),
      ),
      GoRoute(
        path: '/compose',
        builder: (context, state) => ComposePage(
          groupId: state.uri.queryParameters['groupId'],
          initialType: state.uri.queryParameters['type'],
          // SP8: mod quote repost.
          quoteOfPostId: state.uri.queryParameters['quoteOf'],
          quoteSource: state.extra is FeedPostData
              ? (state.extra as FeedPostData).data
              : null,
        ),
      ),
      GoRoute(
        path: '/rate',
        builder: (context, state) =>
            RatingPage(args: state.extra! as RatingArgs),
      ),
      GoRoute(
        path: '/edit-profile',
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminScreen(),
      ),
      GoRoute(
        path: RoutePaths.savedPlaces,
        builder: (context, state) => SavedPlacesScreen(
          sharedText: state.extra is String ? state.extra as String : null,
        ),
      ),
      GoRoute(
        path: RoutePaths.saveGuide,
        builder: (context, state) => const SaveGuideScreen(),
      ),
      GoRoute(
        path: '/favorites',
        builder: (context, state) => const FavoritesScreen(),
      ),
      GoRoute(
        path: '/taste',
        builder: (context, state) => const TasteProfileScreen(),
      ),
      // Prompt 3: Profile Makanan hub + editor selera.
      GoRoute(
        path: RoutePaths.profileMakanan,
        builder: (context, state) => const ProfileMakananScreen(),
      ),
      GoRoute(
        path: RoutePaths.pmDietAllergy,
        builder: (context, state) => const DietAllergyScreen(),
      ),
      GoRoute(
        path: RoutePaths.pmBudgetRadius,
        builder: (context, state) => const BudgetRadiusScreen(),
      ),
      GoRoute(
        path: RoutePaths.pmCuisine,
        builder: (context, state) => const FavouriteCuisineScreen(),
      ),
      GoRoute(
        path: RoutePaths.pmSpice,
        builder: (context, state) => const SpiceLevelScreen(),
      ),
      GoRoute(
        path: RoutePaths.pmMealTime,
        builder: (context, state) => const MealTimeScreen(),
      ),
      GoRoute(
        path: '/food-memory',
        builder: (context, state) => const FoodMemoryScreen(),
      ),
      GoRoute(
        path: '/help',
        builder: (context, state) => const HelpScreen(),
      ),
      // Pro Tools 👑 (Milestone 5+).
      GoRoute(
        path: '/pro',
        builder: (context, state) => const ProHubScreen(),
      ),
      GoRoute(
        path: '/pro/report',
        builder: (context, state) => const WeeklyReportScreen(),
      ),
      GoRoute(
        path: '/pro/coach',
        builder: (context, state) => const CoachScreen(),
      ),
      GoRoute(
        path: '/pro/diet-goal',
        builder: (context, state) => const DietGoalScreen(),
      ),
      GoRoute(
        path: '/pro/meal-plan',
        builder: (context, state) => const MealPlanScreen(),
      ),
      GoRoute(
        path: '/pro/scan',
        builder: (context, state) => const CalorieScanScreen(),
      ),
      GoRoute(
        path: '/group-decision',
        builder: (context, state) => const GroupDecisionScreen(),
      ),
      GoRoute(
        path: '/group-vote',
        builder: (context, state) =>
            GroupVoteScreen(sessionId: state.extra! as String),
      ),
      // Deep link lama /group: hala ke inbox tab Groups sebenar dan bukan
      // skrin "akan datang". Tiada apa-apa dalam app menjana laluan ini lagi,
      // tetapi pautan luaran lama masih patut mendarat di tempat berguna.
      GoRoute(
        path: RoutePaths.group,
        redirect: (context, state) => '/social?tab=groups',
      ),
      // ---------- V4 Social: profil makanan awam + follow ----------
      GoRoute(
        path: RoutePaths.editFoodProfile,
        builder: (context, state) => const EditFoodProfileScreen(),
      ),
      GoRoute(
        path: '/u/:uid',
        builder: (context, state) =>
            FoodProfileScreen(uid: state.pathParameters['uid'] ?? ''),
      ),
      // Social Prompt 7: DM V1 — inbox + perbualan 1-lawan-1.
      GoRoute(
        path: '/dm',
        builder: (context, state) => const DmInboxScreen(),
      ),
      GoRoute(
        path: '/dm/chat/:otherUid',
        builder: (context, state) => DmConversationScreen(
            otherUid: state.pathParameters['otherUid'] ?? ''),
      ),
      // Social Prompt 3: media viewer skrin penuh untuk gambar post.
      GoRoute(
        path: '/post/:postId/media',
        builder: (context, state) => MediaViewerScreen(
          postId: state.pathParameters['postId'] ?? '',
          initialPost:
              state.extra is FeedPostData ? state.extra as FeedPostData : null,
          // SP8: buka pada indeks gambar yang ditap dalam carousel.
          initialIndex: int.tryParse(state.uri.queryParameters['i'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/u/:uid/followers',
        builder: (context, state) => FollowListScreen(
          uid: state.pathParameters['uid'] ?? '',
          mode: 'followers',
        ),
      ),
      GoRoute(
        path: '/u/:uid/following',
        builder: (context, state) => FollowListScreen(
          uid: state.pathParameters['uid'] ?? '',
          mode: 'following',
        ),
      ),
      // ---------- V4 Group Hub ----------
      // Susunan penting: laluan statik sebelum :groupId.
      GoRoute(
        path: '/groups/:groupId/settings',
        builder: (context, state) =>
            GroupSettingsScreen(groupId: state.pathParameters['groupId'] ?? ''),
      ),
      GoRoute(
        path: '/groups/:groupId/bills/create',
        builder: (context, state) {
          // SP6: prefill dari check-in/post grup (pilihan).
          final extra = state.extra is Map ? state.extra as Map : const {};
          return GroupCreateBillScreen(
            groupId: state.pathParameters['groupId'] ?? '',
            prefillPlaceName: extra['placeName'] as String?,
            prefillTotal: (extra['total'] as num?)?.toDouble(),
            sourcePostId: extra['postId'] as String?,
          );
        },
      ),
      GoRoute(
        path: '/groups/:groupId',
        builder: (context, state) =>
            GroupHubScreen(groupId: state.pathParameters['groupId'] ?? ''),
      ),
      // HOTFIX 4.6 — secure group invite deep link (/invite/{token}).
      GoRoute(
        path: '/invite/:token',
        builder: (context, state) => GroupInvitePreviewScreen(
            token: state.pathParameters['token'] ?? ''),
      ),
    ],
  );
});

/// Pautan lama atau tersalah: mesej biasa dan jalan pulang, bukan ralat teknikal.
class _LostPage extends StatelessWidget {
  const _LostPage();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: AppEmptyState(
        face: MoodFace.lost,
        title: l.t('pageLost'),
        ctaLabel: l.t('backHome'),
        onCta: () => context.go(RoutePaths.home),
      ),
    );
  }
}
