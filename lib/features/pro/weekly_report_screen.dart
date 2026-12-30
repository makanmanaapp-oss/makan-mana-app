import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/widgets/mm_icons.dart';
import '../../core/constants/app_constants.dart';
import '../../core/entitlement/entitlement.dart';
import '../../core/entitlement/plan_tier.dart';
import '../../core/providers.dart';
import '../../core/widgets/app_states.dart';
import '../coach/coach_text.dart';
import '../coach/dish_card.dart';
import '../coach/foods.dart';
import '../fit/fit_charts.dart';
import '../fit/fit_providers.dart';
import '../fit/fit_widgets.dart';
import 'coach_screen.dart';
import 'food_coach.dart';
import 'pro_providers.dart';

/// Laporan Makan Mingguan (Pro): tujuh hari daripada rekod pengguna sendiri,
/// bersebelahan tujuh hari sebelumnya. Nombor sama dengan skrin jurulatih.
class WeeklyReportScreen extends ConsumerWidget {
  const WeeklyReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final ent = ref.watch(entitlementProvider);

    // Free/Plus: preview terkunci + paywall (tidak panggil backend).
    if (!ent.canUseFeature(FeatureId.weeklyFoodReport)) {
      return Scaffold(
        appBar: AppBar(title: Text(l.t('proReportTitle'))),
        body: AppLockedPreviewState(
          title: l.t('proReportTitle'),
          message: l.t('wrLockedBody'),
          ctaLabel: l.t('upgradePro'),
          onUnlock: () => context.push(
            RoutePaths.paywall,
            extra: ent.buildPaywallArgs(
              featureId: FeatureId.weeklyFoodReport,
              sourceScreen: 'weekly_report',
              requiredPlan: PlanTier.pro,
            ),
          ),
        ),
      );
    }

    final history = ref.watch(foodHistoryProvider);
    final data = history.valueOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(l.t('proReportTitle'))),
      body: data == null
          ? history.hasError
              ? AppErrorState(
                  message: l.t('wrError'),
                  retryLabel: l.t('retry'),
                  onRetry: () => ref.invalidate(foodHistoryProvider),
                )
              : AppLoadingState(message: l.t('wrLoading'))
          : data.now.mealCount == 0
              ? AppEmptyState(
                  icon: MmIconType.foodMatch,
                  title: l.t('wrEmpty'),
                  message: data.partial ? l.t('cfPartial') : null,
                  ctaLabel: l.t('spinNow'),
                  onCta: () => context.go(RoutePaths.home),
                )
              : _Report(data: data),
    );
  }
}

class _Report extends ConsumerWidget {
  const _Report({required this.data});

  final FoodHistory data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(fitDayProvider);
    final target = ref.watch(weekCaloriesTargetProvider);
    final days = [
      for (var i = 6; i >= 0; i--)
        DateTime(today.year, today.month, today.day - i)
    ];
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final week = data.now;
    final rating = week.rating;
    final names = MaterialLocalizations.of(context).narrowWeekdays;

    Widget facts() => Column(
          children: [
            for (final (label, value) in [
              (l.t('varietyLabel'), '${week.variety}'),
              if (week.paid > 0) (l.t('cfEach'), 'RM${money(week.spendEach)}'),
              if (week.sweetDrinks > 0)
                (l.t('cfSweetLabel'), '${week.sweetDrinks}'),
              if (week.late_ > 0) (l.t('cfLateLabel'), '${week.late_}'),
              if (rating != null)
                (l.t('satisfactionLabel'), '${rating.toStringAsFixed(1)}/5'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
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
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        FitSectionCard(
          title: l.t('cfWeekTitle'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FoodWeekNumbers(now: week, before: data.before),
              if (data.partial) ...[
                const SizedBox(height: 14),
                CoachNote(
                    icon: Icons.cloud_off_outlined, text: l.t('cfPartial')),
              ],
            ],
          ),
        ),
        if (week.topCalories.isNotEmpty) ...[
          FitSectionCard(
            title: l.t('cfKcalChart'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: [
                    for (final d in days)
                      '${names[d.weekday % 7]} ${week.caloriesOn(d)} kcal'
                  ].join(', '),
                  child: WeeklyBarChart(
                    values: [
                      for (final d in days) week.caloriesOn(d).toDouble()
                    ],
                    dayLabels: [for (final d in days) names[d.weekday % 7]],
                    target: target?.toDouble(),
                    todayIndex: 6,
                  ),
                ),
                if (target != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    CoachText('cfKcalLine', {'n': coachNumber(target)}).of(l),
                    style: TextStyle(
                        fontSize: 12.5, height: 1.4, color: mm.onCardMuted),
                  ),
                ],
              ],
            ),
          ),
          FitSectionCard(
            title: l.t('cfTopKcal'),
            child: _Counts(
              unit: ' kcal',
              rows: [
                for (final e in week.topCalories.take(5))
                  MapEntry(
                      foodByName(e.key)?.nameFor(l.locale.languageCode) ??
                          e.key,
                      e.value)
              ],
            ),
          ),
        ],
        FitSectionCard(title: l.t('cfMoreFacts'), child: facts()),
        if (week.places.isNotEmpty)
          FitSectionCard(
            title: l.t('favoritePlaceLabel'),
            child: _Counts(
              rows: week.places.take(5).toList(),
              onTap: (name) {
                final id = week.placeIdOf(name);
                return id.isEmpty ? null : () => context.push('/restaurant/$id');
              },
            ),
          ),
        if (week.cuisines.isNotEmpty)
          FitSectionCard(
            title: l.t('topCuisinesLabel'),
            child: _Counts(rows: week.cuisines.take(5).toList()),
          ),
      ],
    );
  }
}

/// Senarai kiraan dengan jalur; nama panjang turun baris, tidak dipotong.
class _Counts extends StatelessWidget {
  const _Counts({required this.rows, this.onTap, this.unit = ''});

  final String unit;
  final List<MapEntry<String, int>> rows;
  final VoidCallback? Function(String name)? onTap;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final most = rows.first.value;
    return Column(
      children: [
        for (final r in rows)
          InkWell(
            onTap: onTap?.call(r.key),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(r.key,
                            style: TextStyle(
                                fontSize: 13.5,
                                height: 1.35,
                                fontWeight: FontWeight.w600,
                                color: mm.onCard)),
                      ),
                      const SizedBox(width: 12),
                      Text('${coachNumber(r.value)}$unit',
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: mm.onCard)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: r.value / most,
                        minHeight: 8,
                        backgroundColor: mm.border,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.warmYellow),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
