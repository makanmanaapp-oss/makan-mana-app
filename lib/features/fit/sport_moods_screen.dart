import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/events/event_types.dart';
import '../../core/providers.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import 'fit_providers.dart';
import 'sport_mood_display.dart';
import 'sport_moods_data.dart';
import 'sport_picker.dart';

class SportMoodsScreen extends ConsumerStatefulWidget {
  const SportMoodsScreen({super.key});

  @override
  ConsumerState<SportMoodsScreen> createState() => _SportMoodsScreenState();
}

class _SportMoodsScreenState extends ConsumerState<SportMoodsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final access = ref.watch(fitAccessProvider);
    final isPro = access == FitAccess.full;
    // BUGFIX auto-exit Sport Mode:
    // 1) valueOrNull - .value melempar semula ralat strim semasa build
    //    (skrin bertukar menjadi ErrorWidget; kelas pepijat sama seperti
    //    pembetulan ISSUE 001.3 pada Fit Today/Monitor).
    // 2) Sandaran konteks - FitnessProfile.fromMap memulangkan null untuk
    //    dokumen separa (tiada heightCm), jadi pengguna tanpa onboarding
    //    Fit lengkap TIDAK pernah nampak mood dipilih walaupun tulisan
    //    Firestore berjaya. Konteks pengguna memuatkan sportMood daripada
    //    fitness_profiles.selectedSportMood / sport_preferences pada
    //    permulaan, dan dikemas kini serta-merta semasa pilihan.
    final profileMood =
        ref.watch(fitProfileProvider).valueOrNull?.selectedSportMood;
    final contextMood = ref.watch(
        makanManaUserContextProvider.select((c) => c.sportMood));
    final selected =
        profileMood ?? (contextMood == 'none' ? null : contextMood);
    final found = findSports(l, _query);

    void onTapMood(SportMood mood, String category) {
      if (!isPro) {
        // Free/Plus: preview + paywall (TIDAK simpan sebagai mood aktif).
        ref.read(eventLoggerProvider).logEvent(
          EventType.sportMoodPreviewed,
          sourceScreen: 'sport_moods',
          metadata: {
            'moodId': mood.id,
            'group': category,
            'intensity': mood.intensity,
            'requiredPlan': 'pro',
          },
        );
        context.push(
          RoutePaths.paywall,
          extra: fitPaywallArgs('sport_mood', 'sport_moods'),
        );
        return;
      }
      // Pro: simpan ke fitness_profiles + kemas kini konteks global.
      // updateSportMood menulis sport_preferences + log sport_mood_selected.
      ref
          .read(makanManaUserContextProvider.notifier)
          .updateSportMood(mood.id);
      ref
          .read(fitServiceProvider)
          .updateProfileFields({'selectedSportMood': mood.id});
      // BUGFIX auto-exit: pop segera tanpa maklum balas kelihatan seperti
      // skrin "tertutup sendiri". Pengesahan ditunjuk melalui messenger akar
      // (kekal selepas pop) supaya pengguna nampak pilihan berjaya.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${l.t('sportMoodSelectedToast')}: '
            '${resolveSportMoodTitle(l, moodId: mood.id)}',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      Navigator.pop(context, mood.id);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.t('fitSportMoodTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: AppColors.softYellow,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              isPro ? l.t('fitSportMoodIntro') : l.t('sportMoodPreviewNote'),
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                  color: AppColors.darkText),
            ),
          ),
          SportSearchField(onChanged: (q) => setState(() => _query = q)),
          // Pilihan sekarang di atas: senarainya panjang.
          if (isPro && _query.trim().isEmpty)
            for (final mood in found.where((m) => m.id == selected))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _MoodTile(
                  mood: mood,
                  selected: true,
                  onTap: () => onTapMood(mood, mood.category),
                ),
              ),
          if (found.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Text(l.t('sportSearchNone'),
                  style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: context.mm.onCardMuted)),
            ),
          for (final category in SportMoodCategories.order)
            if (found.any((m) => m.category == category)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 8),
              child: Row(
                children: [
                  Icon(
                    SportMoodCategories.icons[category],
                    color: AppColors.primaryRed,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  // Expanded: label kategori mesti boleh balut pada skala teks
                  // besar (360dp @ 1.30) - tanpa ini Row melimpah.
                  Expanded(
                    child: Text(
                      resolveSportMoodCategoryLabel(l, category),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: context.mm.onCard,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ...found.where((m) => m.category == category).map(
              (mood) => _MoodTile(
                mood: mood,
                selected: isPro && selected == mood.id,
                locked: !isPro,
                onTap: () => onTapMood(mood, category),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MoodTile extends StatelessWidget {
  const _MoodTile({
    required this.mood,
    required this.selected,
    required this.onTap,
    this.locked = false,
  });

  final SportMood mood;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        tileColor: context.mm.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? AppColors.primaryRed : context.mm.border,
          ),
        ),
        leading: Container(
          height: 42,
          width: 42,
          decoration: BoxDecoration(
            color: AppColors.primaryRed.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(mood.icon, color: AppColors.primaryRed),
        ),
        title: Text(
          resolveSportMoodTitle(l, moodId: mood.id),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          '${l.t(mood.purposeKey)}\n${mood.baseDuration} min - '
          '${resolveIntensityLabel(l, mood.intensity)}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        isThreeLine: true,
        trailing: locked
            ? Icon(Icons.lock_outline, color: context.mm.iconMuted)
            : (selected
                ? const Icon(Icons.check_circle, color: AppColors.healthyGreen)
                : Icon(Icons.chevron_right, color: context.mm.iconMuted)),
      ),
    );
  }
}
