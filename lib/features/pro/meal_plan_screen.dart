import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/entitlement/entitlement.dart';
import '../../core/entitlement/plan_tier.dart';
import '../../core/events/event_types.dart';
import '../../core/providers.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../../core/widgets/app_states.dart';
import '../coach/coach_providers.dart';
import '../coach/coach_text.dart';
import '../coach/dish_advisor.dart';
import '../coach/dish_card.dart';
import '../coach/dish_week.dart';
import '../coach/dishes.dart';
import '../coach/foods.dart';
import '../coach/meal_habits.dart';
import '../fit/fit_log_sheets.dart';
import '../fit/fit_models.dart';
import '../fit/fit_providers.dart';
import '../fit/fit_service.dart';
import '../fit/fit_widgets.dart';
import '../../models/place_summary.dart';
import 'meal_plan_service.dart';

/// 🗓️ Meal Plan (Pro): pelan makan diperibadikan dari konteks + Food Memory
/// + tempat berdekatan sebenar. Free/Plus = preview terkunci (Prompt 11).
class MealPlanScreen extends ConsumerStatefulWidget {
  const MealPlanScreen({super.key});

  @override
  ConsumerState<MealPlanScreen> createState() => _MealPlanScreenState();
}

class _MealPlanScreenState extends ConsumerState<MealPlanScreen> {
  int _seed = 0;
  late PlanPins _pins = _load();
  final _rejected = <String, Set<String>>{};
  bool _viewLogged = false;
  int _generatedSeed = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_viewLogged) return;
      _viewLogged = true;
      final ent = ref.read(entitlementProvider);
      ref.read(eventLoggerProvider).logEvent(
        EventType.mealPlanViewed,
        sourceScreen: 'meal_plan',
        metadata: {
          'userPlan': ent.plan.id,
          'accessLevel':
              ent.canUseFeature(FeatureId.mealPlan) ? 'full' : 'preview',
        },
      );
      if (!ent.canUseFeature(FeatureId.mealPlan)) {
        ref.read(eventLoggerProvider).logEvent(
          EventType.lockedFeaturePreviewed,
          sourceScreen: 'meal_plan',
          metadata: {
            'featureId': FeatureId.mealPlan,
            'requiredPlan': 'pro',
            'userPlan': ent.plan.id,
            'previewType': 'meal_plan',
          },
        );
      }
    });
  }

  void _openPaywall() {
    final ent = ref.read(entitlementProvider);
    context.push(
      RoutePaths.paywall,
      extra: ent.buildPaywallArgs(
        featureId: FeatureId.mealPlan,
        sourceScreen: 'meal_plan',
        requiredPlan: PlanTier.pro,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ent = ref.watch(entitlementProvider);
    final canUse = ent.canUseFeature(FeatureId.mealPlan);
    final nearbyAsync = ref.watch(nearbyPlacesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('proPlanTitle')),
        actions: [
          if (canUse)
            IconButton(
              tooltip: l.t('regeneratePlan'),
              icon: const Icon(Icons.refresh),
              onPressed: () => setState(() {
                _seed++;
                _pins = {};
                _rejected.clear();
              }),
            ),
        ],
      ),
      // Hidangan tidak bergantung pada kedai: lokasi yang gagal hanya
      // menghilangkan cadangan kedai.
      body: nearbyAsync.when(
        loading: () => AppLoadingState(message: l.t('mpLoading')),
        error: (_, __) => _plan(l, const []),
        data: (outcome) => _plan(l, outcome.places),
      ),
    );
  }

  Widget _plan(AppLocalizations l, List<PlaceSummary> places) {
    final canUse =
        ref.watch(entitlementProvider).canUseFeature(FeatureId.mealPlan);
    final now = DateTime.now();
    final ctx = ref.watch(makanManaUserContextProvider);
    final shops = ref.watch(coachShopsProvider).valueOrNull ?? const [];
    final targets = ref.watch(nutritionTargetsProvider);
    final eaten =
        ref.watch(todayMetricsProvider).valueOrNull ?? const DailyMetrics();
    final dishes = planDishWeek(
      now: now,
      seed: _seed,
      limits: ref.watch(fitFoodLimitsProvider),
      pinned: canUse ? _pins : const {},
      rejected: _rejected,
      doneToday: caloriesBySlot(
              ref.watch(todayMealLogsProvider).valueOrNull ?? const [])
          .keys
          .toSet(),
      eatenToday: eaten.caloriesIn,
      proteinToday: eaten.proteinG,
      caloriesTarget: targets?.calories,
      proteinTarget: targets?.proteinG,
      budgetMax:
          ref.watch(fitProfileProvider).valueOrNull?.budgetMax ?? ctx.budgetMax,
      lighter: ref.watch(wantsLighterProvider),
      nearby: shops,
      trainingAt: ref.watch(trainingAtProvider),
    );
    final result = buildMealPlan(
      ctx,
      places,
      seed: _seed,
      now: now,
      dishes: dishes,
      tags: {for (final s in shops) s.place.placeId: s.tags},
    );
    if (!canUse) {
      return _PreviewPlan(
        l: l,
        result: result,
        onUnlock: _openPaywall,
      );
    }
    // Simpan hanya selepas sasaran dan pantang selesai dimuat, supaya
    // pelan tidak dikunci pada nilai lalai.
    if (!ref.watch(fitProfileProvider).isLoading &&
        !ref.watch(loadedUserProfileProvider).isLoading) {
      _keep(pinsOf(dishes, now));
    }
    // Log meal_plan_generated sekali per penjanaan (seed berubah).
    if (_generatedSeed != _seed) {
      _generatedSeed = _seed;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(eventLoggerProvider).logEvent(
          EventType.mealPlanGenerated,
          sourceScreen: 'meal_plan',
          metadata: {
            'planDays': result.days.length,
            'slotsCount': result.slotsCount,
            'confidence': result.confidence,
            'starter': result.starter,
            'usedBrain': result.usedBrain,
            'usedRecentMeals': result.usedRecentMeals,
          },
        );
      });
    }
    return MealWeekView(
      result: result,
      today: now,
      targets: targets,
      eatenToday: eaten.caloriesIn,
      limits: ref.watch(fitFoodLimitsProvider),
      onChange: (day, item) => _change(now, day, item),
      onLog: _log,
    );
  }

  String get _uid => ref.read(currentUidProvider);

  void _keep(PlanPins pins) {
    final json = jsonEncode(pins);
    if (json == jsonEncode(_pins)) return;
    _pins = pins;
    ref.read(appPrefsProvider).setMealPlanFor(_uid, json);
  }

  PlanPins _load() {
    try {
      final saved = ref.read(appPrefsProvider).mealPlanFor(_uid);
      return saved == null
          ? {}
          : {
              for (final e in (jsonDecode(saved) as Map).entries)
                '${e.key}': {
                  for (final d in (e.value as Map).entries)
                    '${d.key}': '${d.value}'
                }
            };
    } catch (_) {
      return {};
    }
  }

  /// Hidangan lain untuk satu waktu makan; yang lain tidak berubah.
  void _change(DateTime now, int day, MealPlanItem item) {
    final date =
        FitService.dateKey(DateTime(now.year, now.month, now.day + day));
    final slot = item.slot;
    setState(() => (_rejected['$date|$slot'] ??= {}).add(item.dish!.id));
  }

  void _log(MealPlanItem item) {
    final service = ref.read(fitServiceProvider);
    showLoggedSnack(
      context,
      service,
      service.logPlate([Portion(foodById(item.dish!.id)!)],
          mealTime: item.slot, source: 'coach'),
    );
  }
}

// Spec ikon: slot waktu guna ikon universal (bukan emoji).
const _slotIcon = {
  'slotBreakfast': Icons.wb_twilight,
  'slotLunch': Icons.wb_sunny_outlined,
  'slotTea': Icons.local_cafe_outlined,
  'slotDinner': Icons.nightlight_outlined,
};

/// Pelan seminggu: ringkasan, kemudian satu kad bagi setiap hari.
@visibleForTesting
class MealWeekView extends StatelessWidget {
  const MealWeekView({
    super.key,
    required this.result,
    required this.today,
    required this.onChange,
    required this.onLog,
    this.targets,
    this.eatenToday = 0,
    this.limits = const FoodLimits(),
  });

  final MealPlanResult result;
  final DateTime today;
  final NutritionTargets? targets;
  final int eatenToday;
  final FoodLimits limits;
  final void Function(int day, MealPlanItem item) onChange;
  final void Function(MealPlanItem item) onLog;

  static int _sum(List<MealPlanItem> day, int Function(Dish d) of) =>
      day.fold(0, (s, i) => s + (i.dish == null ? 0 : of(i.dish!)));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final target = targets?.calories;
    // Hari ini mungkin sudah separuh jalan; purata daripada hari penuh sahaja.
    final full = result.days
        .where((d) => {for (final i in d) i.slot}
            .containsAll(const {'breakfast', 'lunch', 'dinner'}))
        .toList();
    int average(int Function(Dish d) of) => full.isEmpty
        ? 0
        : (full.fold(0, (s, d) => s + _sum(d, of)) / full.length).round();
    final kcal = average((d) => d.calories);
    final cost = average((d) => d.price) * 7;
    final cautions = {
      for (final d in result.days)
        for (final i in d) ...i.cautionKeys.where((c) => c != 'mpCheckHours')
    };
    final muted =
        TextStyle(fontSize: 12.5, height: 1.45, color: mm.onCardMuted);

    if (result.slotsCount == 0) {
      return AppEmptyState(title: l.t('coachNoDish'));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        FitSectionCard(
          title: l.t('mpWeekTitle'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (kcal > 0)
                Text(
                  CoachText(target == null ? 'mpWeekKcalOnly' : 'mpWeekKcal', {
                    'a': coachNumber(kcal),
                    if (target != null) 'b': coachNumber(target),
                  }).of(l),
                  style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                      color: mm.onCard),
                ),
              if (cost > 0) ...[
                const SizedBox(height: 4),
                Text(CoachText('mpWeekCost', {'n': coachNumber(cost)}).of(l),
                    style: TextStyle(
                        fontSize: 13.5, height: 1.4, color: mm.onCard)),
              ],
              const SizedBox(height: 6),
              Text(l.t('mpKept'), style: muted),
            ],
          ),
        ),
        for (final (i, day) in result.days.indexed)
          if (day.isNotEmpty) _day(context, l, i, day),
        if (limits.activeDiets.isNotEmpty) ...[
          DietNotes(limits: limits),
          const SizedBox(height: 8),
        ],
        for (final (icon, text) in [
          (Icons.storefront_outlined, l.t('mpShopNote')),
          for (final c in cautions) (Icons.info_outline, l.t(c)),
          (Icons.health_and_safety_outlined, l.t('mpDisclaimer')),
        ]) ...[
          CoachNote(icon: icon, text: text),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _day(BuildContext context, AppLocalizations l, int index,
      List<MealPlanItem> day) {
    final mm = context.mm;
    final eaten = index == 0 ? eatenToday : 0;
    final total = eaten + _sum(day, (d) => d.calories);
    final target = targets?.calories;
    final rest = target == null ? 0 : target - total;
    final muted = TextStyle(fontSize: 12.5, height: 1.4, color: mm.onCardMuted);
    final date = DateTime(today.year, today.month, today.day + index);
    return FitSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 2,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  switch (index) {
                    0 => l.t('dayToday'),
                    1 => l.t('dayTomorrow'),
                    _ =>
                      MaterialLocalizations.of(context).formatMediumDate(date),
                  },
                  style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: mm.onCard),
                ),
                Text(
                  target == null
                      ? '${coachNumber(total)} kcal'
                      : CoachText('mpDayTotal', {
                          'a': coachNumber(total),
                          'b': coachNumber(target),
                        }).of(l),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: mm.onCard),
                ),
              ],
            ),
          ),
          if (eaten > 0)
            Text(CoachText('mpEatenIn', {'n': coachNumber(eaten)}).of(l),
                style: muted),
          for (final item in day) ...[
            Divider(height: 21, color: mm.border),
            _DishSlot(
              item: item,
              onChange: () => onChange(index, item),
              onLog: index == 0 ? () => onLog(item) : null,
            ),
          ],
          if (rest >= 80) ...[
            Divider(height: 21, color: mm.border),
            Text(
                CoachText(rest > target! * 0.25 ? 'mpDayRestBig' : 'mpDayRest',
                    {'n': coachNumber(rest)}).of(l),
                style: muted),
          ],
        ],
      ),
    );
  }
}

class _DishSlot extends StatelessWidget {
  const _DishSlot({required this.item, required this.onChange, this.onLog});

  final MealPlanItem item;
  final VoidCallback onChange;
  final VoidCallback? onLog;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final d = item.dish!;
    final name = d.nameFor(l.locale.languageCode);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(_slotIcon[item.slotKey],
              size: 22, color: AppColors.primaryRed),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(mealSlotLabel(l, item.slot),
                  style: TextStyle(fontSize: 12, color: mm.onCardMuted)),
              Text(name,
                  style: TextStyle(
                      fontSize: 14.5,
                      height: 1.35,
                      fontWeight: FontWeight.w800,
                      color: mm.onCard)),
              const SizedBox(height: 2),
              Text(
                CoachText('coachDishNumbers',
                    {'cal': d.calories, 'p': d.protein, 'rm': d.price}).of(l),
                style: TextStyle(
                    fontSize: 12.5, height: 1.4, color: mm.onCardMuted),
              ),
              if (item.place case final p?) ...[
                ShopLine(
                    shop: p,
                    textKey: 'mpShopKm',
                    onTap: () => openShop(context, p)),
                if (item.cautionKeys.contains('mpCheckHours'))
                  Text(l.t('mpCheckHours'),
                      style: TextStyle(
                          fontSize: 12, height: 1.35, color: mm.onCardMuted)),
              ],
              if (onLog != null)
                TextButton.icon(
                  onPressed: onLog,
                  style: TextButton.styleFrom(
                      minimumSize: const Size(48, 44),
                      padding: const EdgeInsetsDirectional.only(end: 10)),
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(l.t('coachAteThis')),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: CoachText('mpChangeDish', {'name': name}).of(l),
          onPressed: onChange,
          icon: const Icon(Icons.swap_horiz,
              size: 22, color: AppColors.primaryRed),
        ),
      ],
    );
  }
}

class _PreviewPlan extends StatelessWidget {
  const _PreviewPlan(
      {required this.l, required this.result, required this.onUnlock});
  final AppLocalizations l;
  final MealPlanResult result;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final sample = result.days.expand((d) => d).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Text(l.t('mpPreviewTitle'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        if (sample?.dish case final d?)
          FitSectionCard(
            child: Row(
              children: [
                Icon(_slotIcon[sample!.slotKey],
                    size: 22, color: AppColors.primaryRed),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.nameFor(l.locale.languageCode),
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: context.mm.onCard)),
                      const SizedBox(height: 2),
                      Text(
                        CoachText('coachDishNumbers', {
                          'cal': d.calories,
                          'p': d.protein,
                          'rm': d.price,
                        }).of(l),
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: context.mm.onCardMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        // Slot terkunci (blur konsep — tunjuk nilai, sekat penuh).
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: context.mm.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.mm.border),
          ),
          child: Column(
            children: [
              Icon(Icons.lock_outline, size: 30, color: context.mm.iconMuted),
              const SizedBox(height: 8),
              Text(l.t('mpPreviewLocked'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13.5,
                      color: context.mm.onCardMuted,
                      height: 1.4)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: onUnlock,
            child: Text(l.t('upgradePro')),
          ),
        ),
      ],
    );
  }
}
