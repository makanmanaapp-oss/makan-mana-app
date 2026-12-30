import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/widgets/app_states.dart';
import '../coach/coach_text.dart';
import 'energy_card.dart';
import 'fit_charts.dart';
import 'fit_models.dart';
import 'fit_providers.dart';
import 'fit_widgets.dart';
import 'sport_mood_display.dart';
import 'workout_engine.dart';

class FitMonitorScreen extends ConsumerWidget {
  const FitMonitorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final access = ref.watch(fitAccessProvider);
    final locked = access != FitAccess.full;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('fitMonitorTitle')),
        actions: [
          IconButton(
            tooltip: l.t('fitTodayTitle'),
            onPressed: () => context.push('/fit/today'),
            icon: const Icon(Icons.today_outlined),
          ),
        ],
      ),
      body: LockedProOverlay(
        locked: locked,
        paywallArgs: fitPaywallArgs('pro_monitor', 'pro_monitor'),
        child: _MonitorBody(preview: locked),
      ),
    );
  }
}

class _MonitorBody extends ConsumerWidget {
  const _MonitorBody({required this.preview});

  final bool preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final profileAsync = ref.watch(fitProfileProvider);
    if (!preview && !profileAsync.hasValue) {
      return profileAsync.hasError
          ? AppErrorState(
              message: l.t('sectionLoadFailed'),
              retryLabel: l.t('retryAction'),
              onRetry: () => ref.invalidate(fitProfileProvider),
            )
          : const Center(child: CircularProgressIndicator());
    }
    // valueOrNull: elak build ranap bila strim profil ralat (ISSUE 001.3).
    final profile = profileAsync.valueOrNull;
    if (!preview && profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l.t('fitSetupPrompt'),
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => context.push('/fit/onboarding'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryRed,
                  minimumSize: const Size(220, 48),
                ),
                child: Text(l.t('fitStartSetup')),
              ),
            ],
          ),
        ),
      );
    }

    // Ditonton SELEPAS pemeriksaan profil: nutritionTargetsProvider membaca
    // .value strim profil secara dalaman dan melempar semula ralat strim -
    // laluan biasa mesti selamat dahulu (ISSUE 001.3).
    final targets = ref.watch(nutritionTargetsProvider);
    // Laluan Pro (bukan pratonton) membaca strim sebenar. `.value` melontar
    // pada AsyncError (kotak kelabu); valueOrNull sahaja pula akan melukis
    // carta KOSONG yang kelihatan seperti minggu tanpa aktiviti. Phase 2.16A
    // sudah menetapkan laluan Pro tidak boleh memalsukan data - jadi bacaan
    // yang gagal dilaporkan sebagai kegagalan.
    final live = preview
        ? const <AsyncValue<Object?>>[]
        : <AsyncValue<Object?>>[
            ref.watch(weeklyMetricsProvider),
            ref.watch(bodyEntriesProvider),
            ref.watch(recentWorkoutsProvider),
            ref.watch(fitWeeklyReportProvider),
          ];
    if (live.any((a) => a.hasError && !a.hasValue)) {
      return AppErrorState(
        message: l.t('sectionLoadFailed'),
        retryLabel: l.t('retryAction'),
        onRetry: () {
          ref.invalidate(weeklyMetricsProvider);
          ref.invalidate(bodyEntriesProvider);
          ref.invalidate(recentWorkoutsProvider);
          ref.invalidate(fitWeeklyReportProvider);
        },
      );
    }
    final weekly = preview
        ? _sampleWeek()
        : ref.watch(weeklyMetricsProvider).valueOrNull ?? const [];
    final bodyEntries = preview
        ? _sampleBody()
        : ref.watch(bodyEntriesProvider).valueOrNull ?? const [];
    final workouts = preview
        ? _sampleWorkouts()
        : ref.watch(recentWorkoutsProvider).valueOrNull ?? const [];
    // Phase 2.16A: the Pro production path must never fall back to sample data.
    // _sampleReport stays only behind the non-Pro locked preview (paywall).
    final report = preview
        ? _sampleReport(l)
        : ref.watch(fitWeeklyReportProvider).valueOrNull ??
            const <String, dynamic>{};

    final stepTarget = (profile?.stepTarget ?? 8000).toDouble();
    final names = MaterialLocalizations.of(context).narrowWeekdays;
    String dayName(DateTime d) => names[d.weekday % 7];
    final labels = [for (final d in weekly) dayName(d.$1)];
    final trainingDays =
        profile == null ? null : trainingWeekdays(profile);
    final score = [
      for (final (day, m) in weekly)
        if (!m.hasData)
          0.0
        else
          _dayScore(profile, targets, m,
              trainingDays == null || trainingDays.contains(day.weekday)),
    ];
    // Hari tanpa rekod makanan bukan "0 kalori": ia tidak dilukis.
    final eaten = [for (final d in weekly) if (d.$2.caloriesIn > 0) d];
    final weights = [
      for (final e in bodyEntries)
        if ((e['weightKg'] as num? ?? 0) > 0)
          (_dayMonth(e['date'] as String?), (e['weightKg'] as num).toDouble())
    ];
    final hasScore = weekly.any((d) => d.$2.hasData);
    final hasSteps = weekly.any((d) => d.$2.steps > 0);
    final streak = preview ? 3 : ref.watch(trainingStreakProvider);
    Widget empty(String key) => Text(
          l.t(key),
          style: TextStyle(
            height: 1.4,
            color: context.mm.onCardMuted,
            fontWeight: FontWeight.w600,
          ),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        FitSectionCard(
          title: l.t('fitWeeklyScore'),
          trailing: streak < 1
              ? null
              : Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.warmYellow.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$streak ${l.t('fitStreakDays')}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: context.mm.onCard,
                    ),
                  ),
                ),
          child: hasScore
              ? WeeklyBarChart(
                  values: score,
                  dayLabels: labels,
                  target: 75,
                  color: AppColors.healthyGreen,
                )
              : empty('fitNoDataYet'),
        ),
        FitSectionCard(
          title: l.t('fitStepsTrend'),
          child: hasSteps
              ? WeeklyBarChart(
                  values: [for (final d in weekly) d.$2.steps.toDouble()],
                  dayLabels: labels,
                  target: stepTarget,
                  color: const Color(0xFF0EA5E9),
                )
              : empty('fitNoStepsYet'),
        ),
        FitSectionCard(
          title: l.t('fitCaloriesTrend'),
          child: eaten.length < 2
              ? empty('fitCaloriesTrendEmpty')
              : TrendLineChart(
                  values: [for (final d in eaten) d.$2.caloriesIn.toDouble()],
                  target: (targets?.calories ?? 1900).toDouble(),
                  labels: [for (final d in eaten) dayName(d.$1)],
                  color: AppColors.primaryRed,
                ),
        ),
        FitSectionCard(
          title: l.t('fitBodyTrend'),
          child: weights.length < 2
              ? empty('fitBodyTrendEmpty')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      CoachText('fitWeightChange', {
                        'a': weights.first.$2.toStringAsFixed(1),
                        'b': weights.last.$2.toStringAsFixed(1),
                      }).of(l),
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: context.mm.onCard),
                    ),
                    const SizedBox(height: 10),
                    TrendLineChart(
                      values: [for (final w in weights) w.$2],
                      color: AppColors.warningOrange,
                      labels: [weights.first.$1, weights.last.$1],
                    ),
                  ],
                ),
        ),
        if (!preview) const EnergyTrendCard(),
        FitSectionCard(
          title: l.t('fitWeeklyReport'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                coachLine(l, report['coachSummary']) ?? l.t('fitNoDataYet'),
                style:
                    const TextStyle(fontWeight: FontWeight.w700, height: 1.45),
              ),
              if (coachLine(l, report['comparison']) case final before?) ...[
                const SizedBox(height: 6),
                Text(before,
                    style: TextStyle(
                        height: 1.4, color: context.mm.onCardMuted)),
              ],
              const SizedBox(height: 4),
              for (final r in (report['recommendations'] as List?) ?? const [])
                _Recommendation(text: coachLine(l, r) ?? ''),
            ],
          ),
        ),
        FitSectionCard(
          title: l.t('fitRecentWorkouts'),
          child: workouts.isEmpty
              ? Text(
                  l.t('fitNoWorkoutYet'),
                  style: TextStyle(color: context.mm.onCardMuted),
                )
              : Column(
                  children: workouts
                      .take(5)
                      .map((w) => _WorkoutRow(data: w))
                      .toList(),
                ),
        ),
      ],
    );
  }

  static double _dayScore(FitnessProfile? profile, NutritionTargets? targets,
      DailyMetrics m, bool trainingDay) {
    final t = profile == null
        ? targets ??
            const NutritionTargets(
              calories: 1900,
              proteinG: 120,
              carbsG: 220,
              fatG: 55,
              waterMl: 2500,
            )
        : NutritionTargets.fromProfile(profile, trainingDay: trainingDay);
    return m
        .fitScore(t, profile?.stepTarget ?? 8000, restDay: !trainingDay)
        .toDouble();
  }

  static String _dayMonth(String? key) {
    final d = dayFromKey(key);
    return d == null ? '' : '${d.day}/${d.month}';
  }

  static List<(DateTime, DailyMetrics)> _sampleWeek() {
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final metrics = [
      const DailyMetrics(
          caloriesIn: 1800, proteinG: 110, waterMl: 2200, steps: 4200),
      const DailyMetrics(
          caloriesIn: 2050, proteinG: 118, waterMl: 2600, steps: 6500),
      const DailyMetrics(
          caloriesIn: 1950,
          proteinG: 130,
          waterMl: 2800,
          steps: 8200,
          workoutCompleted: true),
      const DailyMetrics(
          caloriesIn: 1700, proteinG: 100, waterMl: 2400, steps: 7800),
      const DailyMetrics(
          caloriesIn: 1880,
          proteinG: 135,
          waterMl: 3000,
          steps: 9000,
          workoutCompleted: true),
      const DailyMetrics(),
      const DailyMetrics(),
    ];
    return List.generate(7, (i) => (monday.add(Duration(days: i)), metrics[i]));
  }

  static List<Map<String, dynamic>> _sampleBody() => const [
        {'weightKg': 72.0, 'date': '20260601'},
        {'weightKg': 71.7, 'date': '20260608'},
        {'weightKg': 71.4, 'date': '20260615'},
        {'weightKg': 71.1, 'date': '20260622'},
      ];

  static List<Map<String, dynamic>> _sampleWorkouts() => const [
        {
          'workoutName': 'Home Workout',
          'status': 'completed',
          'durationMinutes': 35
        },
        {
          'workoutName': 'Easy Run',
          'status': 'completed',
          'durationMinutes': 30
        },
      ];

  static Map<String, dynamic> _sampleReport(AppLocalizations l) => {
        'coachSummary': l.t('fitSampleReport'),
        'recommendations': [
          l.t('fitSampleRecProtein'),
          l.t('fitSampleRecSteps'),
        ],
      };
}

class _Recommendation extends StatelessWidget {
  const _Recommendation({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle_outline,
              size: 18, color: AppColors.healthyGreen),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _WorkoutRow extends StatelessWidget {
  const _WorkoutRow({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final status = data['status'] as String?;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.fitness_center, color: AppColors.primaryRed),
      title: Text(
        // Rekod legasi: ID stabil diutamakan, jatuh balik ke petikan teks.
        resolveSportMoodTitle(
          l,
          moodId: data['sportMood'] as String?,
          legacyName: data['workoutName'] as String?,
        ),
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(switch (status) {
        'completed' => l.t('fitStatusCompleted'),
        'skipped' => l.t('fitStatusSkipped'),
        _ => status ?? '-',
      }),
      trailing: Text(CoachText('fitMinutes', {
        'n': '${data['durationMinutes'] ?? '-'}',
      }).of(l)),
    );
  }
}
