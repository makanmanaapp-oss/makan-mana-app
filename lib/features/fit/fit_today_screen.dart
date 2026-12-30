import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/widgets/app_states.dart';
import '../coach/coach_providers.dart';
import '../coach/coach_text.dart';
import '../coach/dish_advisor.dart';
import '../coach/dish_card.dart';
import '../coach/dishes.dart';
import 'fit_advice.dart';
import 'fit_charts.dart';
import 'fit_log_sheets.dart';
import 'fit_models.dart';
import 'fit_profile_validation.dart';
import 'fit_providers.dart';
import 'fit_widgets.dart';
import 'sport_mood_display.dart';

class FitTodayScreen extends ConsumerWidget {
  const FitTodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final access = ref.watch(fitAccessProvider);
    if (access != FitAccess.full) {
      return Scaffold(
        appBar: AppBar(title: Text(l.t('fitCoachTitle'))),
        body: LockedProOverlay(
          locked: true,
          paywallArgs: fitPaywallArgs('fit_coach', 'fit_coach'),
          child: _SampleToday(l: l),
        ),
      );
    }

    // Tiga keadaan berbeza: masih dibaca, gagal dibaca, dan belum ada profil.
    // Profil yang gagal dibaca TIDAK boleh kelihatan seperti belum dibuat:
    // pengguna akan mengisi semula dan menindih profil lama.
    final profileAsync = ref.watch(fitProfileProvider);
    if (!profileAsync.hasValue) {
      return Scaffold(
        appBar: AppBar(title: Text(l.t('fitCoachTitle'))),
        body: profileAsync.hasError
            ? AppErrorState(
                message: l.t('sectionLoadFailed'),
                retryLabel: l.t('retryAction'),
                onRetry: () => ref.invalidate(fitProfileProvider),
              )
            : const Center(child: CircularProgressIndicator()),
      );
    }
    final profile = profileAsync.value;
    if (profile == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l.t('fitCoachTitle'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.monitor_heart_outlined,
                    size: 56, color: AppColors.primaryRed),
                const SizedBox(height: 14),
                Text(
                  l.t('fitSetupPrompt'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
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
        ),
      );
    }

    final targets = ref.watch(nutritionTargetsProvider);
    final metricsAsync = ref.watch(todayMetricsProvider);
    // Metrik hari ini yang GAGAL dibaca bukan "0 langkah, 0 kalori": itu
    // akan mengelirukan pengguna yang sedang menjejak. `.value` pula melontar
    // (kotak kelabu). Laporkan kegagalan.
    if (metricsAsync.hasError && !metricsAsync.hasValue) {
      return Scaffold(
        appBar: AppBar(title: Text(l.t('fitCoachTitle'))),
        body: AppErrorState(
          message: l.t('sectionLoadFailed'),
          retryLabel: l.t('retryAction'),
          onRetry: () => ref.invalidate(todayMetricsProvider),
        ),
      );
    }
    final metrics = metricsAsync.valueOrNull ?? const DailyMetrics();
    final plan = ref.watch(todayPlanProvider);
    final score = ref.watch(dailyFitScoreProvider) ?? 0;
    final logs = ref.watch(todayMealLogsProvider).valueOrNull ?? const [];
    final limits = ref.watch(fitFoodLimitsProvider);
    final now = DateTime.now();
    final nudge = targets == null
        ? null
        : fitNudge(
            profile: profile,
            targets: targets,
            today: metrics,
            now: now,
            score: score,
            plan: plan,
          );
    final advice = targets == null
        ? null
        : adviseDishes(
            now: now,
            limits: limits,
            caloriesTarget: targets.calories,
            caloriesEaten: metrics.caloriesIn,
            proteinTarget: targets.proteinG,
            proteinEaten: metrics.proteinG,
            budgetMax: profile.budgetMax,
            lighter: const {'fatLoss', 'leanBody'}.contains(profile.mainGoal),
            moreProtein: profile.mainGoal == 'muscleGain',
            recentDishIds: {
              for (final m in logs)
                if (dishByName(m['menuName'] as String?) case final d?) d.id
            },
            // Kedai berdekatan ialah tambahan: gagal dibaca = tidak dipapar.
            nearby: ref.watch(coachShopsProvider).valueOrNull ?? const [],
          );

    // Waktu latihan: letak latihan di atas, sebelum sasaran dan log.
    final trainNow = plan != null && nudge?.action == FitAction.workout;

    void act(FitAction action) {
      switch (action) {
        case FitAction.logMeal:
          showMealLogSheet(context, ref);
        case FitAction.logWater:
          _askWater(context, ref, l);
        case FitAction.logSteps:
          _askSteps(context, ref, l, profile);
        case FitAction.workout:
          break; // Kad latihan sudah berada betul-betul di bawah nasihat.
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('fitTodayTitle')),
        actions: [
          IconButton(
            tooltip: l.t('fitMonitorTitle'),
            onPressed: () => context.push('/fit/monitor'),
            icon: const Icon(Icons.insights_outlined),
          ),
          IconButton(
            tooltip: l.t('fitEditProfile'),
            onPressed: () => context.push('/fit/onboarding'),
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: FitScoreRing(score: score, size: 112),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: CoachInsightCard(
                  text: nudge?.text.of(l) ?? l.t('fitSetupPrompt'),
                  actionLabel: switch (nudge?.action) {
                    FitAction.logMeal => l.t('fitLogMealTitle'),
                    FitAction.logWater => l.t('fitLogWater'),
                    FitAction.logSteps => l.t('fitLogSteps'),
                    FitAction.workout || null => null,
                  },
                  onAction: nudge?.action == null || trainNow
                      ? null
                      : () => act(nudge!.action!),
                ),
              ),
            ],
          ),
          if (trainNow) _WorkoutCard(plan: plan, metrics: metrics),
          if (targets != null)
            FitSectionCard(
              title: l.t('fitNutritionTargets'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TargetBar(
                    label: l.t('fitCalories'),
                    value: metrics.caloriesIn,
                    target: targets.calories,
                    unit: 'kcal',
                    color: AppColors.primaryRed,
                  ),
                  TargetBar(
                    label: l.t('fitProtein'),
                    value: metrics.proteinG,
                    target: targets.proteinG,
                    unit: 'g',
                    color: AppColors.healthyGreen,
                  ),
                  TargetBar(
                    label: _pascal(l.t('fitStepsUnit')),
                    value: metrics.steps,
                    target: profile.stepTarget,
                    unit: '',
                    color: const Color(0xFF0EA5E9),
                  ),
                  TargetBar(
                    label: l.t('fitWater'),
                    value: metrics.waterMl,
                    target: targets.waterMl,
                    unit: 'ml',
                    color: const Color(0xFF3B82F6),
                  ),
                  for (final c in targets.cautions) ...[
                    const SizedBox(height: 10),
                    CoachNote(
                        icon: Icons.health_and_safety_outlined,
                        text: c.of(l)),
                  ],
                ],
              ),
            ),
          _LogGrid(cards: [
            MetricCard(
              icon: Icons.restaurant_menu,
              value: '${metrics.mealCount}',
              label: l.t('statMeals'),
              onTap: () => showMealLogSheet(context, ref),
            ),
            MetricCard(
              icon: Icons.water_drop_outlined,
              value: '${coachNumber(metrics.waterMl)} ml',
              label: l.t('fitWater'),
              color: const Color(0xFF3B82F6),
              onTap: () => _askWater(context, ref, l),
            ),
            MetricCard(
              icon: Icons.directions_walk,
              value: coachNumber(metrics.steps),
              label: _pascal(l.t('fitStepsUnit')),
              color: const Color(0xFF0EA5E9),
              onTap: () => _askSteps(context, ref, l, profile),
            ),
            MetricCard(
              icon: Icons.monitor_weight_outlined,
              value: '${profile.weightKg.toStringAsFixed(1)} kg',
              label: l.t('fitWeight'),
              color: AppColors.warningOrange,
              onTap: () => showNumberSheet(
                context,
                title: l.t('fitLogWeight'),
                unit: 'kg',
                min: FitProfileBounds.weightMinKg,
                max: FitProfileBounds.weightMaxKg,
                errorText: l.t('fitInvalidWeight'),
                onSave: (v) => ref
                    .read(fitServiceProvider)
                    .addBodyMeasurement(weightKg: v),
              ),
            ),
          ]),
          const SizedBox(height: 14),
          if (plan != null && !trainNow)
            _WorkoutCard(plan: plan, metrics: metrics),
          if (advice != null)
            FitSectionCard(
              title: l.t('coachEat${_pascal(advice.slot)}'),
              child: DishAdviceList(
                advice: advice,
                limits: limits,
                onAte: (p) {
                  final service = ref.read(fitServiceProvider);
                  showLoggedSnack(
                      context, service, service.logDish(p, profile));
                },
              ),
            ),
          if (logs.isNotEmpty) _TodayLogs(logs: logs),
        ],
      ),
    );
  }

  static String _pascal(String s) => s[0].toUpperCase() + s.substring(1);

  static void _askWater(
          BuildContext context, WidgetRef ref, AppLocalizations l) =>
      showNumberSheet(
        context,
        title: l.t('fitLogWater'),
        unit: 'ml',
        quickValues: const [250, 500, 750],
        min: 1,
        max: 5000,
        errorText: l.t('fitInvalidWater'),
        onSave: (v) => ref.read(fitServiceProvider).logWater(v.round()),
      );

  static void _askSteps(BuildContext context, WidgetRef ref,
          AppLocalizations l, FitnessProfile profile) =>
      showNumberSheet(
        context,
        title: l.t('fitLogSteps'),
        helper: l.t('fitStepsTotalHint'),
        unit: l.t('fitStepsUnit'),
        min: 1,
        max: 100000,
        errorText: l.t('fitInvalidSteps'),
        onSave: (v) => ref
            .read(fitServiceProvider)
            .logSteps(v.round(), profile.stepTarget),
      );
}

/// Empat kad log: dua sebaris, tinggi ikut kandungan supaya teks besar muat.
class _LogGrid extends StatelessWidget {
  const _LogGrid({required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < cards.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[i]),
                  const SizedBox(width: 10),
                  Expanded(child: cards[i + 1]),
                ],
              ),
            ),
          ],
        ],
      );
}

/// Rekod makanan hari ini, setiap satu boleh dibatalkan.
class _TodayLogs extends ConsumerWidget {
  const _TodayLogs({required this.logs});

  final List<Map<String, dynamic>> logs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    return FitSectionCard(
      title: l.t('fitTodayLogs'),
      child: Column(
        children: [
          for (final log in logs)
            Row(
              children: [
                Expanded(
                  child: Text(
                    loggedFoodName(l, log['menuName'] as String?),
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: mm.onCard),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${log['caloriesEstimate'] ?? 0} kcal',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: mm.onCardMuted),
                ),
                IconButton(
                  tooltip: l.t('fitRemoveLog'),
                  onPressed: () {
                    ref.read(fitServiceProvider).removeMeal(log);
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l.t('fitLogRemoved'))));
                  },
                  icon: Icon(Icons.delete_outline,
                      size: 20, color: mm.iconMuted),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Gerakan yang sudah ditanda siap hari ini (kekal semasa app terbuka).
final _ticksProvider = StateProvider<({String key, Set<String> done})>(
    (ref) => (key: '', done: const {}));

class _WorkoutCard extends ConsumerWidget {
  const _WorkoutCard({required this.plan, required this.metrics});

  final DailyPlan plan;
  final DailyMetrics metrics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final done = metrics.workoutCompleted;
    final skipped = metrics.workoutSkipped && !done;
    final day = ref.watch(fitDayProvider);
    final key = '$day ${plan.moodId}';
    final ticks = ref.watch(_ticksProvider);
    final ticked = ticks.key == key ? ticks.done : const <String>{};
    final blocks = [...plan.warmup, ...plan.main, ...plan.cooldown];

    void toggle(String id) {
      ref.read(_ticksProvider.notifier).state = (
        key: key,
        done: ticked.contains(id)
            ? ({...ticked}..remove(id))
            : {...ticked, id},
      );
    }

    return FitSectionCard(
      title: l.t('fitWorkoutToday'),
      trailing: TextButton.icon(
        onPressed: () => context.push('/fit/sport-moods'),
        icon: const Icon(Icons.swap_horiz, size: 18),
        label: Text(l.t('fitChangeMood')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            resolveSportMoodTitle(l,
                moodId: plan.moodId, legacyName: plan.workoutName),
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: mm.onCard),
          ),
          const SizedBox(height: 4),
          Text(
            '${CoachText('fitMinutes', {'n': plan.durationMinutes}).of(l)} · '
            '${resolveIntensityLabel(l, plan.intensity)}',
            style: TextStyle(
              color: mm.onCardMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(l.t(plan.coachNoteKey ?? 'fitCoachNoteDefault'),
              style: TextStyle(
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: mm.onCard)),
          for (final a in plan.adjustments) ...[
            const SizedBox(height: 8),
            CoachNote(icon: Icons.tune, text: a.of(l)),
          ],
          const SizedBox(height: 8),
          for (final (i, b) in blocks.indexed)
            _BlockRow(
              block: b,
              done: done || ticked.contains('$i'),
              onTap: done || plan.isRestDay ? null : () => toggle('$i'),
            ),
          const SizedBox(height: 10),
          if (done)
            _Status(
                icon: Icons.check_circle,
                color: AppColors.healthyGreen,
                text: l.t('fitWorkoutDoneToday'))
          else if (plan.isRestDay)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () =>
                    ref.read(trainAnywayProvider.notifier).state = day,
                style:
                    OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                child: Text(l.t('fitTrainAnyway'),
                    textAlign: TextAlign.center),
              ),
            )
          else ...[
            if (skipped) ...[
              _Status(
                  icon: Icons.schedule,
                  color: mm.iconMuted,
                  text: l.t('fitWorkoutSkippedToday')),
              const SizedBox(height: 10),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => showWorkoutFeedbackSheet(context, ref, plan),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryRed,
                  minimumSize: const Size(0, 48),
                ),
                icon: const Icon(Icons.check_circle_outline),
                label: Text(l.t('fitFinishWorkout'),
                    textAlign: TextAlign.center),
              ),
            ),
          ],
          const SizedBox(height: 10),
          // Prompt 12: penafian keselamatan (bukan nasihat perubatan).
          Text(
            l.t('fitSafetyNote'),
            style: TextStyle(
                fontSize: 12, color: mm.onCardMuted, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: context.mm.onCard)),
          ),
        ],
      );
}

class _BlockRow extends StatelessWidget {
  const _BlockRow({required this.block, required this.done, this.onTap});

  final WorkoutBlock block;
  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    return Semantics(
      checked: done,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Icon(done ? Icons.check_circle : Icons.circle_outlined,
                  size: 21,
                  color: done ? AppColors.healthyGreen : mm.iconMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text.rich(
                    TextSpan(
                      text: resolveWorkoutBlockName(l, block),
                      style: TextStyle(
                          fontWeight: FontWeight.w800, color: mm.onCard),
                      children: [
                        TextSpan(
                          text: '\n${resolveWorkoutBlockDetail(l, block)}',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                            color: mm.onCardMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SampleToday extends StatelessWidget {
  const _SampleToday({required this.l});

  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const FitScoreRing(score: 82),
            const SizedBox(width: 14),
            Expanded(child: CoachInsightCard(text: l.t('fitCoachTeaser'))),
          ],
        ),
        FitSectionCard(
          title: l.t('fitNutritionTargets'),
          child: Column(
            children: [
              TargetBar(
                  label: l.t('fitCalories'),
                  value: 1450,
                  target: 1900,
                  unit: 'kcal'),
              TargetBar(
                  label: l.t('fitProtein'), value: 98, target: 125, unit: 'g'),
            ],
          ),
        ),
      ],
    );
  }
}
