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
import '../../core/widgets/mm_icons.dart';
import '../coach/coach_providers.dart';
import '../coach/coach_text.dart';
import '../coach/dish_advisor.dart';
import '../coach/dish_card.dart';
import '../coach/meal_habits.dart';
import '../fit/fit_log_sheets.dart';
import '../fit/fit_models.dart';
import '../fit/fit_providers.dart';
import '../fit/fit_widgets.dart';
import 'food_coach.dart';
import 'pro_providers.dart';

/// Jurulatih makanan (Pro): apa nak makan sekarang, dan pemerhatian minggu ini
/// daripada rekod pengguna sendiri. Free/Plus = preview terkunci.
class CoachScreen extends ConsumerStatefulWidget {
  const CoachScreen({super.key});

  @override
  ConsumerState<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends ConsumerState<CoachScreen> {
  bool _viewLogged = false;
  CoachAsk _ask = CoachAsk.now;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_viewLogged) return;
      _viewLogged = true;
      final ent = ref.read(entitlementProvider);
      final ctx = ref.read(makanManaUserContextProvider);
      ref.read(eventLoggerProvider).logEvent(
        EventType.aiFoodCoachViewed,
        sourceScreen: 'ai_food_coach',
        metadata: {
          'userPlan': ent.plan.id,
          'accessLevel':
              ent.canUseFeature(FeatureId.aiFoodCoach) ? 'full' : 'preview',
          'hasMealHistory': ctx.recentPlaceIds.isNotEmpty,
          'hasUserBrain': ctx.foodMemorySummary != null,
        },
      );
      if (!ent.canUseFeature(FeatureId.aiFoodCoach)) {
        ref.read(eventLoggerProvider).logEvent(
          EventType.lockedFeaturePreviewed,
          sourceScreen: 'ai_food_coach',
          metadata: {
            'featureId': FeatureId.aiFoodCoach,
            'requiredPlan': 'pro',
            'userPlan': ent.plan.id,
            'previewType': 'ai_food_coach',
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
        featureId: FeatureId.aiFoodCoach,
        sourceScreen: 'ai_food_coach',
        requiredPlan: PlanTier.pro,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ent = ref.watch(entitlementProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l.t('proCoachTitle'))),
      body: ent.canUseFeature(FeatureId.aiFoodCoach)
          ? _proBody(l)
          : _previewBody(l),
    );
  }

  Widget _previewBody(AppLocalizations l) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        _CoachBubble(text: l.t('cvPreviewTip'), icon: MmIconType.pick),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: context.mm.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.mm.border),
          ),
          child: Column(
            children: [
              Icon(Icons.lock_outline,
                  size: 30, color: context.mm.iconMuted),
              const SizedBox(height: 8),
              Text(l.t('cvPreviewLocked'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13.5, color: context.mm.onCardMuted, height: 1.4)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _openPaywall,
            child: Text(l.t('upgradePro')),
          ),
        ),
      ],
    );
  }

  void _reload() {
    if (mounted) ref.invalidate(foodHistoryProvider);
  }

  Future<void> _go(String route) async {
    await context.push(route);
    _reload();
  }

  Future<void> _logMeal() async {
    await showMealLogSheet(context, ref, onChanged: _reload);
  }

  void _act(CoachAction action) {
    switch (action) {
      case CoachAction.logMeal:
        _logMeal();
      case CoachAction.addSpend:
        _go(RoutePaths.mealWalletAdd);
      case CoachAction.cheaper:
        _choose(CoachAsk.cheaper);
      case CoachAction.lighter:
        _choose(CoachAsk.lighter);
      case CoachAction.variety:
        _choose(CoachAsk.variety);
    }
  }

  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Tukar soalan dan kembali ke jawapannya di bahagian atas.
  void _choose(CoachAsk ask) {
    setState(() => _ask = ask);
    if (!_scroll.hasClients || _scroll.offset == 0) return;
    MediaQuery.disableAnimationsOf(context)
        ? _scroll.jumpTo(0)
        : _scroll.animateTo(0,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Widget _proBody(AppLocalizations l) {
    final history = ref.watch(foodHistoryProvider);
    final data = history.valueOrNull;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(foodHistoryProvider.future).then((_) {},
          onError: (_) {}),
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _eatCard(l, data),
          if (data != null)
            ..._weekCards(l, data)
          else if (history.hasError)
            FitSectionCard(
              title: l.t('cfWeekTitle'),
              child: AppErrorState(
                compact: true,
                message: l.t('cvError'),
                retryLabel: l.t('retry'),
                onRetry: () {
                  ref.read(eventLoggerProvider).logEvent(
                        EventType.aiFoodCoachRetry,
                        sourceScreen: 'ai_food_coach',
                      );
                  _reload();
                },
              ),
            )
          else
            FitSectionCard(
              title: l.t('cfWeekTitle'),
              child: AppLoadingState(message: l.t('cvReading')),
            ),
          Text(l.t('cvDisclaimer'),
              style: TextStyle(
                  fontSize: 12, color: context.mm.onCardMuted, height: 1.4)),
        ],
      ),
    );
  }

  Widget _eatCard(AppLocalizations l, FoodHistory? data) {
    final targets = ref.watch(nutritionTargetsProvider);
    final today =
        ref.watch(todayMetricsProvider).valueOrNull ?? const DailyMetrics();
    final limits = ref.watch(fitFoodLimitsProvider);
    final advice = adviseDishes(
      now: DateTime.now(),
      limits: limits,
      caloriesTarget: targets?.calories,
      caloriesEaten: today.caloriesIn,
      proteinTarget: targets?.proteinG,
      proteinEaten: today.proteinG,
      budgetMax: ref.watch(fitProfileProvider).valueOrNull?.budgetMax ??
          ref.watch(makanManaUserContextProvider.select((c) => c.budgetMax)),
      cheaper: _ask == CoachAsk.cheaper,
      lighter: _ask == CoachAsk.lighter,
      moreProtein: _ask == CoachAsk.protein,
      avoidRecent: _ask == CoachAsk.variety,
      recentDishIds: data?.now.dishIds ?? const {},
      nearby: ref.watch(coachShopsProvider).valueOrNull ?? const [],
      training: ref.watch(todayTrainingProvider),
    );
    final answer = data == null
        ? null
        : answerAsk(_ask, data.now,
            proteinLeft:
                targets == null ? null : targets.proteinG - today.proteinG);
    final slot = advice.slot;
    return FitSectionCard(
      title: l.t('coachEat${slot[0].toUpperCase()}${slot.substring(1)}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final a in CoachAsk.values)
                ChoiceChip(
                  label: Text(l.t(_askKeys[a]!)),
                  selected: a == _ask,
                  onSelected: (_) => setState(() => _ask = a),
                ),
            ],
          ),
          if (answer != null) ...[
            const SizedBox(height: 8),
            CoachNote(icon: Icons.insights_outlined, text: answer.of(l)),
          ],
          const SizedBox(height: 14),
          DishAdviceList(
            advice: advice,
            limits: limits,
            onAte: (p) {
              final service = ref.read(fitServiceProvider);
              showLoggedSnack(
                context,
                service,
                service.logDish(p, ref.read(fitProfileProvider).valueOrNull),
                onChanged: _reload,
              );
              _reload();
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _weekCards(AppLocalizations l, FoodHistory data) {
    final insights = foodInsights(
      now: data.now,
      before: data.before,
      weeklyBudget: ref.watch(ownWeeklyBudgetProvider),
      caloriesTarget: ref.watch(weekCaloriesTargetProvider),
    );
    final swaps = ref.watch(swapIdeasProvider);
    return [
      FitSectionCard(
        title: l.t('cfWeekTitle'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (data.now.mealCount + data.now.paid > 0) ...[
              FoodWeekNumbers(now: data.now, before: data.before),
              const SizedBox(height: 14),
            ],
            for (final (i, x) in insights.indexed) ...[
              if (i > 0) Divider(height: 21, color: context.mm.border),
              _InsightRow(
                insight: x,
                onAct: x.action == null ? null : () => _act(x.action!),
              ),
            ],
            if (data.partial) ...[
              const SizedBox(height: 14),
              CoachNote(
                  icon: Icons.cloud_off_outlined, text: l.t('cfPartial')),
            ],
          ],
        ),
      ),
      if (swaps.isNotEmpty)
        FitSectionCard(
          title: l.t('cfSwapTitle'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, s) in swaps.indexed) ...[
                if (i > 0) Divider(height: 21, color: context.mm.border),
                _SwapRow(idea: s),
              ],
            ],
          ),
        ),
      Wrap(
        spacing: 10,
        runSpacing: 4,
        children: [
          for (final (icon, label, onTap) in [
            (Icons.add, 'cfLogMeal', _logMeal),
            (Icons.bar_chart, 'proReportTitle', () => _go('/pro/report')),
            (Icons.event_note_outlined, 'proPlanTitle', () => _go('/pro/meal-plan')),
          ])
            OutlinedButton.icon(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 46),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              icon: Icon(icon, size: 18),
              label: Text(l.t(label)),
            ),
        ],
      ),
      const SizedBox(height: 16),
    ];
  }
}

const _askKeys = {
  CoachAsk.now: 'cfAskNow',
  CoachAsk.cheaper: 'cfAskCheap',
  CoachAsk.lighter: 'cfAskLight',
  CoachAsk.protein: 'cfAskProtein',
  CoachAsk.variety: 'cfAskVariety',
};

const _actionKeys = {
  CoachAction.logMeal: 'cfLogMeal',
  CoachAction.addSpend: 'cfAddSpend',
  CoachAction.cheaper: 'cfShowCheap',
  CoachAction.lighter: 'cfShowLight',
  CoachAction.variety: 'cfShowVariety',
};

class _InsightRow extends StatelessWidget {
  const _InsightRow({required this.insight, this.onAct});

  final FoodInsight insight;
  final VoidCallback? onAct;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          insight.good ? Icons.check_circle_outline : Icons.lightbulb_outline,
          size: 20,
          color: insight.good ? AppColors.healthyGreen : mm.iconMuted,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(insight.text.of(l),
                  style: TextStyle(
                      fontSize: 13.5, height: 1.45, color: mm.onCard)),
              if (onAct != null)
                TextButton(
                  onPressed: onAct,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 44),
                    padding: EdgeInsets.zero,
                    alignment: AlignmentDirectional.centerStart,
                  ),
                  child: Text(l.t(_actionKeys[insight.action]!)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SwapRow extends StatelessWidget {
  const _SwapRow({required this.idea});

  final SwapIdea idea;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final code = l.locale.languageCode;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.swap_horiz, size: 20, color: mm.iconMuted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                CoachText('cfSwapFrom', {
                  'from': idea.from.nameFor(code),
                  'to': idea.to.nameFor(code),
                }).of(l),
                style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    fontWeight: FontWeight.w800,
                    color: mm.onCard),
              ),
              const SizedBox(height: 3),
              Text(
                CoachText('cfSwapSaves', {
                  'n': idea.times,
                  'k': coachNumber(idea.perWeek),
                }).of(l),
                style: TextStyle(
                    fontSize: 13, height: 1.45, color: mm.onCardMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Nombor minggu ini bersebelahan minggu lepas. Nombor yang tiada rekod
/// ditunjuk sebagai "belum ada", bukan kosong atau anggaran.
class FoodWeekNumbers extends StatelessWidget {
  const FoodWeekNumbers({super.key, required this.now, required this.before});

  final FoodWeek now, before;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final none = l.t('cfNone');
    String meals(FoodWeek w) => w.mealCount == 0 ? none : '${w.mealCount}';
    String spend(FoodWeek w) => w.paid == 0 ? none : 'RM${money(w.spend)}';
    String calories(FoodWeek w) =>
        w.averageCalories == 0 ? none : coachNumber(w.averageCalories);
    String balanced(FoodWeek w) =>
        w.judged == 0 ? none : '${w.balanced}/${w.judged}';

    TableRow row(String label, String a, String b, {bool head = false}) =>
        TableRow(children: [
          for (final (i, t) in [label, a, b].indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Text(
                t,
                textAlign: i == 0 ? TextAlign.start : TextAlign.end,
                style: TextStyle(
                  fontSize: head ? 12 : 13.5,
                  height: 1.3,
                  fontWeight: i == 1 && !head ? FontWeight.w800 : FontWeight.w600,
                  color: i == 1 && !head ? mm.onCard : mm.onCardMuted,
                ),
              ),
            ),
        ]);
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(1.2),
        1: FlexColumnWidth(),
        2: FlexColumnWidth(),
      },
      border: TableBorder(horizontalInside: BorderSide(color: mm.border)),
      children: [
        row('', l.t('cfThis7'), l.t('cfPrev7'), head: true),
        row(l.t('cfMeals'), meals(now), meals(before)),
        if (now.averageCalories + before.averageCalories > 0)
          row(l.t('cfKcalLabel'), calories(now), calories(before)),
        row(l.t('statSpend'), spend(now), spend(before)),
        row(l.t('cfBalancedLabel'), balanced(now), balanced(before)),
      ],
    );
  }
}

class _CoachBubble extends StatelessWidget {
  const _CoachBubble({required this.text, required this.icon});

  final String text;
  final MmIconType icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 38,
          width: 38,
          decoration: const BoxDecoration(
            color: AppColors.softYellow,
            shape: BoxShape.circle,
          ),
          child: Center(
            // Kuning → ikon gelap (peraturan kontras spec).
            child: MmIcon(icon, size: 20, color: AppColors.darkText),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.mm.card,
              borderRadius: BorderRadius.only(
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
              ),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.4,
                color: context.mm.onCard,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
