import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/providers.dart';
import '../../core/services/apple_auth_service.dart';
import '../../core/utils/app_store.dart';
import '../../core/widgets/menu_group.dart';
import '../paywall/coupon_status.dart';
import '../paywall/own_coupon.dart';
import '../saved_places/saved_places_providers.dart' show ownMyShopsProvider;
import '../social/social_providers.dart' show myUserDocProvider;

/// SP10: Tetapan — Akaun, Penampilan (System/Light/Dark), Bahasa, Pelan.
/// Bukan redesign besar; cukup untuk semua benda penting mudah dijumpai.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final language = ref.watch(languageProvider).languageCode;
    final firebaseReady = ref.watch(firebaseReadyProvider);
    final themeMode = ref.watch(appearanceProvider);
    final user = ref.watch(authRepositoryProvider).currentUser;
    final plan = ref.watch(userPlanProvider).valueOrNull ?? 'free';

    // 10.1B-PHONE-CLOSE: akaun telefon tiada email — papar nombor; provider
    // dipapar ikut providerData SEBENAR.
    final account = (user?.email?.isNotEmpty ?? false)
        ? user!.email!
        : (user?.phoneNumber?.isNotEmpty ?? false)
            ? user!.phoneNumber!
            : l.t('devMode');
    final provider = switch (
        user?.providerData.map((p) => p.providerId).toList() ??
            const <String>[]) {
      final p when p.contains('google.com') => 'Google',
      final p when p.contains('phone') => l.t('phoneNumberHint'),
      _ => l.t('providerEmailPassword'),
    };
    final trial =
        ref.watch(ownCouponProvider).valueOrNull?.trialAt(DateTime.now()) ??
            couponTrialInfo(ref.watch(myUserDocProvider).valueOrNull);

    return Scaffold(
      appBar: AppBar(title: Text(l.t('settingsLabel'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          MenuGroup(
            label: l.t('accountSection'),
            children: [
              MenuRow(
                icon: Icons.person_outline,
                label: account,
                subtitle: provider,
              ),
            ],
          ),
          MenuGroup(
            label: l.t('appearanceLabel'),
            children: [
              for (final (mode, prefValue, key, icon) in [
                (
                  ThemeMode.system,
                  'system',
                  'appearanceSystem',
                  Icons.brightness_auto_outlined
                ),
                (
                  ThemeMode.light,
                  'light',
                  'appearanceLight',
                  Icons.light_mode_outlined
                ),
                (
                  ThemeMode.dark,
                  'dark',
                  'appearanceDark',
                  Icons.dark_mode_outlined
                ),
              ])
                Semantics(
                  selected: themeMode == mode,
                  child: MenuRow(
                    icon: icon,
                    label: l.t(key),
                    onTap: () => ref
                        .read(appearanceProvider.notifier)
                        .setAppearance(prefValue),
                    trailing: Icon(
                      themeMode == mode
                          ? Icons.check_circle
                          : Icons.circle_outlined,
                      color: themeMode == mode
                          ? AppColors.primaryRed
                          : context.mm.onCardFaint,
                      size: 22,
                    ),
                  ),
                ),
            ],
          ),
          MenuGroup(
            label: l.t('settingsPreferences'),
            children: [
              MenuRow(
                icon: Icons.palette_outlined,
                label: l.t('spinThemeTitle'),
                onTap: () => context.push(RoutePaths.themePicker),
              ),
              MenuRow(
                icon: Icons.language,
                label: l.t('languageLabel'),
                value: switch (language) {
                  'en' => 'English',
                  'zh' => '中文',
                  'ta' => 'தமிழ்',
                  _ => 'Bahasa Melayu',
                },
                onTap: () => context.push(RoutePaths.language),
              ),
              MenuRow(
                icon: Icons.notifications_outlined,
                label: l.t('notifSettingsTitle'),
                onTap: () => context.push(RoutePaths.notificationSettings),
              ),
            ],
          ),
          MenuGroup(
            label: l.t('planLabel'),
            children: [
              MenuRow(
                icon: Icons.card_membership,
                label: trial.isActive
                    ? l.t('planProTrial')
                    : l.t(switch (plan) {
                        'plus' => 'planPlus',
                        'pro' => 'planPro',
                        _ => 'planFree',
                      }),
                subtitle: trial.isActive && trial.expiresAt != null
                    ? '${l.t('couponActiveUntil')} '
                        '${formatTrialDate(trial.expiresAt!)}'
                    : null,
                value: l.t('upgradeAction'),
                valueColor: AppColors.primaryRed,
                onTap: () => context.push(RoutePaths.paywall),
              ),
              // PROMPT 12: masukkan kod kupon → Pro Trial.
              if (!isAppleStore)
                MenuRow(
                  icon: Icons.confirmation_number_outlined,
                  label: l.t('couponEntrySettings'),
                  enabled: firebaseReady,
                  onTap: () => context.push('/coupon'),
                ),
            ],
          ),
          // ---------- PROMPT 11: Perundangan & Sokongan ----------
          MenuGroup(
            label: l.t('legalSection'),
            children: [
              for (final (labelKey, icon, route) in [
                ('privacyLabel', Icons.privacy_tip_outlined, '/privacy'),
                ('termsLabel', Icons.description_outlined, '/terms'),
                ('guidelinesLabel', Icons.groups_outlined, '/guidelines'),
                ('supportLabel', Icons.support_agent_outlined, '/support'),
              ])
                MenuRow(
                  icon: icon,
                  label: l.t(labelKey),
                  onTap: () => context.push(route),
                ),
              MenuRow(
                icon: Icons.article_outlined,
                label: l.t('licencesLabel'),
                onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'MakanMana',
                    applicationVersion: kAppVersionLabel),
              ),
              // Padam Akaun — hantar permintaan (deletion_requests).
              MenuRow(
                icon: Icons.delete_outline,
                label: l.t('deleteAccountLabel'),
                enabled: firebaseReady && user != null,
                onTap: () => _requestDeletion(context, ref, user!.uid),
              ),
            ],
          ),
          // Baris diagnostik Firebase ialah alat DALAMAN: pengguna akhir tidak
          // boleh bertindak atasnya, dan keadaan 'DEV' ialah perkataan debug
          // pada permukaan pengeluaran. Kekalkan untuk binaan QA sahaja.
          if (kDebugMode)
            MenuGroup(
              children: [
                MenuRow(
                  icon: Icons.cloud_outlined,
                  label: 'Firebase',
                  value: firebaseReady ? 'OK' : 'DEV',
                  valueColor: firebaseReady
                      ? AppColors.openGreen
                      : AppColors.warningOrange,
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              kAppVersionLabel,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.mm.onCardMuted),
            ),
          ),
        ],
      ),
    );
  }

  /// PROMPT 11: permintaan pemadaman akaun (beta-safe) — tulis
  /// deletion_requests/{auto}, kemudian log keluar. TIADA hard delete
  /// data sosial/grup dari client (diproses selamat oleh pasukan).
  Future<void> _requestDeletion(
      BuildContext context, WidgetRef ref, String uid) async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.t('deleteAccountLabel')),
        content: Text(l.t('deleteAccountBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l.t('cancelAction')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              l.t('deleteAccountConfirm'),
              style: const TextStyle(color: AppColors.primaryRed),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final user = ref.read(authRepositoryProvider).currentUser;
    try {
      // Rekod dalam Supabase kita dibuang sekarang juga. Didahulukan: jika
      // gagal, tiada permintaan separuh jalan dan pengguna boleh cuba lagi.
      await ref.read(ownMyShopsProvider)?.forget(uid);
      await FirebaseFirestore.instance.collection('deletion_requests').add({
        'uid': uid,
        'email': user?.email ?? '',
        'phoneNumber': user?.phoneNumber ?? '',
        'displayName': user?.displayName ?? '',
        'requestedAt': FieldValue.serverTimestamp(),
        'status': 'pending',
        'source': 'app',
        'notes': '',
      }).timeout(const Duration(seconds: 10));
      await AppleAuthService.revoke(FirebaseAuth.instance.currentUser);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('deleteRequestSent'))),
        );
      }
      // Front Page Redesign 1 — putuskan token push akaun sebelum sign-out.
      await ref
          .read(notificationServiceProvider)
          .detach(ref.read(currentUidProvider));
      await ref.read(authRepositoryProvider).signOut();
      if (context.mounted) context.go(RoutePaths.login);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('authErrNetwork'))),
        );
      }
    }
  }
}
