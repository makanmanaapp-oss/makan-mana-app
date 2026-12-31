import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/providers.dart';
import '../coach/coach_text.dart';
import '../coach/meal_habits.dart';
import '../fit/energy_card.dart';
import '../fit/fit_log_sheets.dart';
import '../fit/fit_models.dart';
import '../fit/fit_providers.dart';
import '../fit/fit_widgets.dart';

/// Hub Pro 👑: pusat semua alat AI Food Coach.
/// Bukan Pro: semua kad kelihatan (preview) tapi tap -> paywall.
class ProHubScreen extends ConsumerWidget {
  const ProHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    // Gagal-tertutup: pelan yang gagal dibaca dilayan sebagai 'free'.
    final plan = ref.watch(userPlanProvider).valueOrNull ?? 'free';
    final proOk = plan == 'pro';

    void open(String route) {
      if (proOk) {
        context.push(route);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('lockedPro'))),
        );
        context.push(RoutePaths.paywall);
      }
    }

    final tools = [
      (
        Icons.fitness_center_outlined,
        l.t('hubFit'),
        l.t('hubFitDesc'),
        () => open('/fit/today'),
        false,
      ),
      (
        Icons.insights,
        l.t('proReportTitle'),
        l.t('proReportDesc'),
        () => open('/pro/report'),
        false,
      ),
      (
        Icons.psychology_outlined,
        l.t('proCoachTitle'),
        l.t('proCoachDesc'),
        () => open('/pro/coach'),
        false,
      ),
      (
        Icons.flag_outlined,
        l.t('proGoalTitle'),
        l.t('proGoalDesc'),
        () => open('/pro/diet-goal'),
        false,
      ),
      (
        Icons.sports_gymnastics,
        l.t('smTitle'),
        l.t('smHubDesc'),
        () => open(RoutePaths.fitSportMenu),
        false,
      ),
      (
        Icons.calendar_month_outlined,
        l.t('proPlanTitle'),
        l.t('proPlanDesc'),
        () => open('/pro/meal-plan'),
        false,
      ),
      (
        Icons.photo_camera_outlined,
        l.t('proScanTitle'),
        l.t('proScanDesc'),
        () => open('/pro/scan'),
        false,
      ),
      (
        Icons.how_to_vote_outlined,
        l.t('proGroupTitle'),
        l.t('proGroupDesc'),
        // Buka untuk semua: sertai percuma, buat sesi Pro (gate dlm skrin).
        () => context.push('/group-decision'),
        false,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l.t('proHubTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (!proOk)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.softYellow,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                l.t('proHubTeaser'),
                // SP10.5: banner kuning B-style — teks WAJIB gelap
                // eksplisit (tema gelap default putih atas kuning).
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  color: AppColors.darkText,
                ),
              ),
            )
          else ...const [_TodayCard(), _MonthCard()],
          ...tools.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  onTap: t.$4,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.mm.card,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: context.mm.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          height: 46,
                          width: 46,
                          decoration: BoxDecoration(
                            color: AppColors.primaryRed
                                .withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(t.$1,
                              size: 24, color: AppColors.primaryRed),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.$2,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                  color: context.mm.onCard,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                t.$3,
                                style: TextStyle(
                                  color: context.mm.onCardMuted,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (t.$5)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: context.mm.border,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              l.t('soonBadge'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: context.mm.onCardMuted,
                              ),
                            ),
                          )
                        else if (!proOk)
                          Icon(Icons.lock_outline,
                              size: 20, color: context.mm.iconMuted)
                        else
                          Icon(Icons.chevron_right,
                              color: context.mm.iconMuted),
                      ],
                    ),
                  ),
                ),
              )),
        ],
      ),
    );
  }
}

/// Baki kalori hari ini dan tiga perkara yang paling kerap dibuat.
class _TodayCard extends ConsumerWidget {
  const _TodayCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final targets = ref.watch(nutritionTargetsProvider);
    final profile = ref.watch(fitProfileProvider);
    final today =
        ref.watch(todayMetricsProvider).valueOrNull ?? const DailyMetrics();
    final logs = ref.watch(todayMealLogsProvider).valueOrNull ?? const [];
    final style = OutlinedButton.styleFrom(
        minimumSize: const Size(48, 46),
        padding: const EdgeInsets.symmetric(horizontal: 14));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (targets != null)
          EnergyCard(
            targets: targets,
            today: today,
            next: nextMeal(
              now: DateTime.now(),
              logs: logs,
              caloriesTarget: targets.calories,
              caloriesEaten: today.caloriesIn,
              proteinTarget: targets.proteinG,
              proteinEaten: today.proteinG,
            ),
          )
        // Hanya ajak mengisi profil apabila memang pasti ia belum ada.
        else if (profile.hasValue && profile.value == null)
          FitSectionCard(
            title: l.t('hubQuick'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.t('hubNoTarget'),
                    style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: context.mm.onCard)),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () => context.push('/fit/onboarding'),
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryRed,
                      minimumSize: const Size(48, 46)),
                  child: Text(l.t('hubSetFit')),
                ),
              ],
            ),
          ),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          children: [
            FilledButton.icon(
              onPressed: () => showMealLogSheet(context, ref),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryRed,
                minimumSize: const Size(48, 46),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l.t('hubLog')),
            ),
            OutlinedButton.icon(
              onPressed: () => context.push('/pro/scan'),
              style: style,
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: Text(l.t('hubScan')),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// Apa yang sudah terkumpul dalam 28 hari; disorok sehingga ada isinya.
class _MonthCard extends ConsumerWidget {
  const _MonthCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = [
      for (final (_, m) in ref.watch(recentMetricsProvider).valueOrNull ??
          const <(DateTime, DailyMetrics)>[])
        m
    ];
    final food = days.where((m) => m.caloriesIn > 0).toList();
    final workouts = days.where((m) => m.workoutCompleted).length;
    if (food.isEmpty && workouts == 0) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    // Hari dengan satu hidangan sahaja akan merendahkan purata.
    final full = food.where((m) => m.mealCount >= 2).toList();
    final average = full.isEmpty
        ? null
        : (full.fold(0, (s, m) => s + m.caloriesIn) / full.length).round();
    return FitSectionCard(
      title: l.t('hubMonth'),
      child: Column(
        children: [
          for (final (label, value) in [
            (l.t('hubMonthDays'), '${food.length}/${days.length}'),
            if (average != null)
              (l.t('hubMonthKcal'), '${coachNumber(average)} kcal'),
            (l.t('hubMonthWorkout'), '$workouts'),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 13.5,
                            height: 1.35,
                            color: mm.onCardMuted)),
                  ),
                  const SizedBox(width: 12),
                  Text(value,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: mm.onCard)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
