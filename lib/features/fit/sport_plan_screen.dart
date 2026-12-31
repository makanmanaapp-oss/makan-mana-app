import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../coach/coach_text.dart';
import '../coach/dish_card.dart';
import '../coach/dishes.dart';
import '../coach/foods.dart';
import '../coach/meal_habits.dart';
import '../coach/sport_fuel.dart';
import '../coach/sport_plan.dart';
import 'fit_providers.dart';
import 'fit_sheet_parts.dart';
import 'fit_widgets.dart';
import 'meal_log_sheet.dart';
import 'sport_moods_data.dart';
import 'sport_picker.dart';
import 'sport_plan_providers.dart';

const _slotIcons = {
  'breakfast': Icons.wb_twilight,
  'lunch': Icons.wb_sunny_outlined,
  'tea': Icons.local_cafe_outlined,
  'dinner': Icons.nightlight_outlined,
  'supper': Icons.bedtime_outlined,
};

/// Menu 90 hari bagi satu sukan: pratonton, kemudian hari demi hari.
class SportPlanScreen extends ConsumerStatefulWidget {
  const SportPlanScreen({super.key, this.sport});

  /// Sukan yang sedang dilihat; null = sukan pengguna.
  final String? sport;

  @override
  ConsumerState<SportPlanScreen> createState() => _SportPlanScreenState();
}

class _SportPlanScreenState extends ConsumerState<SportPlanScreen> {
  late String? _sport = widget.sport;

  /// Hari yang dibuka; null = hari ini.
  int? _day;
  final _rejected = <String, Set<String>>{};

  Future<void> _pick(String? current) async {
    final id = await pickSport(context, current);
    if (id == null || !mounted) return;
    setState(() {
      _sport = id;
      _day = null;
      _rejected.clear();
    });
  }

  void _start(String sport) {
    ref
        .read(sportPlanStoreProvider(sport).notifier)
        .save(ref.read(sportPlanDraftProvider(sport)));
    setState(() {
      _day = null;
      _rejected.clear();
    });
  }

  Future<void> _restart(String sport) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.t('spRestart')),
        content: Text(l.t('spRestartAsk')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l.t('spRestart')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) _start(sport);
  }

  void _swap(SportPlan plan, int day, String slot) {
    final no = _rejected['$day/$slot'] ??= {};
    final dish = sportPlanSwap(plan, day, slot, ref.read(fitFoodLimitsProvider),
        rejected: no);
    if (dish == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(AppLocalizations.of(context).t('spNoSwap'))));
      return;
    }
    no.add(plan.days[day][slot]!.id);
    ref
        .read(sportPlanStoreProvider(plan.sportId).notifier)
        .save(plan.replace(day, slot, dish));
  }

  void _ate(String slot, Dish dish, double amount) {
    final service = ref.read(fitServiceProvider);
    showLoggedSnack(
      context,
      service,
      service.logPlate([Portion(foodById(dish.id)!, amount)],
          mealTime: slot, source: 'coach'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final pro = ref.watch(fitAccessProvider) == FitAccess.full;
    final contextMood =
        ref.watch(makanManaUserContextProvider.select((c) => c.sportMood));
    final id = _sport ??
        ref.watch(fitProfileProvider).valueOrNull?.selectedSportMood ??
        contextMood;
    final sport = kSportMoods.where((m) => m.id == id).firstOrNull;
    final muted =
        TextStyle(fontSize: 12.5, height: 1.45, color: mm.onCardMuted);

    final children = <Widget>[
      SportButton(sport: sport, onTap: () => _pick(sport?.id)),
      const SizedBox(height: 14),
      if (sport != null && kSportFuel.containsKey(sport.id))
        if (pro ? ref.watch(sportPlanProvider(sport.id)) : null
            case final plan?)
          ..._running(l, plan)
        else
          ..._preview(l, sport.id, pro),
      if (ref.watch(fitFoodLimitsProvider) case final limits
          when limits.strict || limits.activeDiets.isNotEmpty) ...[
        DietNotes(limits: limits),
        const SizedBox(height: 10),
      ],
      Text(l.t('smEstimate'), style: muted.copyWith(fontSize: 12)),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l.t('spTitle'))),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: children,
        ),
      ),
    );
  }

  /// Berapa hidangan, hari latihan dan kalori bagi pelan ini.
  List<Widget> _facts(AppLocalizations l, SportPlan plan) {
    final basis = ref.watch(sportPlanBasisProvider);
    final gap = plan.repeatGap;
    final resting = kSportFuel[plan.sportId] == SportFuel.recovery;
    return [
      for (final (i, (icon, text)) in [
        (
          Icons.restaurant_menu,
          CoachText(gap == null ? 'spDistinct' : 'spRepeat', {
            'n': plan.dishIds.length,
            if (gap != null) 'd': gap,
          }).of(l),
        ),
        if (!resting)
          (
            Icons.fitness_center,
            CoachText('spTrainOn', {
              'days': [
                for (final d in plan.trainingDays.toList()..sort())
                  DateFormat.EEEE(l.locale.languageCode)
                      .format(DateTime(2026, 1, 4 + d))
              ].join(', '),
            }).of(l),
          ),
        (
          Icons.local_fire_department_outlined,
          (resting || basis.training == basis.rest
                  ? CoachText('spKcalSame',
                      {'a': coachNumber(resting ? basis.rest : basis.training)})
                  : CoachText('spKcal', {
                      'a': coachNumber(basis.training),
                      'b': coachNumber(basis.rest),
                    }))
              .of(l),
        ),
      ].indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        CoachNote(icon: icon, text: text),
      ],
    ];
  }

  List<Widget> _profileHint(AppLocalizations l) => [
        if (!ref.watch(sportPlanBasisProvider).known) ...[
          const SizedBox(height: 12),
          CoachNote(icon: Icons.info_outline, text: l.t('spNoProfile')),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: () => context.push(RoutePaths.fitOnboarding),
              style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
              child: Text(l.t('spFillProfile')),
            ),
          ),
        ],
      ];

  List<Widget> _preview(AppLocalizations l, String sport, bool pro) {
    final mm = context.mm;
    final plan = ref.watch(sportPlanDraftProvider(sport));
    return [
      FitSectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.t('spIntro'),
                style:
                    TextStyle(fontSize: 13.5, height: 1.45, color: mm.onCard)),
            const SizedBox(height: 12),
            ..._facts(l, plan),
            ..._profileHint(l),
            const SizedBox(height: 16),
            SheetSaveButton(
              label: l.t(pro ? 'spStart' : 'spUnlock'),
              onPressed: pro
                  ? () => _start(sport)
                  : () => context.push(RoutePaths.paywall,
                      extra: fitPaywallArgs('sport_mood', 'sport_plan')),
            ),
          ],
        ),
      ),
      _DayCard(
          title: l.t('spSample'), plan: plan, day: 0, target: _target(plan, 0)),
    ];
  }

  int _target(SportPlan plan, int day) {
    final basis = ref.watch(sportPlanBasisProvider);
    return plan.trains(day) ? basis.training : basis.rest;
  }

  List<Widget> _running(AppLocalizations l, SportPlan plan) {
    final mm = context.mm;
    final today = plan.indexOf(ref.watch(fitDayProvider));
    final done = today >= kSportPlanDays;
    final day = _day ?? today.clamp(0, kSportPlanDays - 1);
    final basis = ref.watch(sportPlanBasisProvider);
    final moved = basis.known &&
        kSportFuel[plan.sportId] != SportFuel.recovery &&
        !(basis.days.length == plan.trainingDays.length &&
            basis.days.containsAll(plan.trainingDays));
    final logged = day != today
        ? const <String>{}
        : {
            for (final log in ref.watch(todayMealLogsProvider).valueOrNull ??
                const <Map<String, dynamic>>[])
              for (final p in portionsOf(log)) p.food.id
          };
    return [
      if (done)
        FitSectionCard(
          title: l.t('spDone'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.t('spDoneNote'),
                  style: TextStyle(
                      fontSize: 13.5, height: 1.45, color: mm.onCard)),
              const SizedBox(height: 14),
              SheetSaveButton(
                label: l.t('spNextRound'),
                onPressed: () => _start(plan.sportId),
              ),
            ],
          ),
        ),
      _DayStrip(
        // Pelan baharu bermula semula pada hari pertama.
        key: ValueKey('${plan.sportId}/${plan.round}/${plan.start}'),
        plan: plan,
        today: today,
        selected: day,
        onSelect: (d) => setState(() => _day = d),
      ),
      const SizedBox(height: 14),
      _DayCard(
        title: CoachText('spDayOf', {'n': day + 1}).of(l),
        plan: plan,
        day: day,
        target: _target(plan, day),
        logged: logged,
        onPrevious: day == 0 ? null : () => setState(() => _day = day - 1),
        onNext: day == kSportPlanDays - 1
            ? null
            : () => setState(() => _day = day + 1),
        onToday: day == today || today < 0 || done
            ? null
            : () => setState(() => _day = null),
        onSwap: (slot) => _swap(plan, day, slot),
        onAte: day == today ? _ate : null,
      ),
      FitSectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ..._facts(l, plan),
            const SizedBox(height: 8),
            CoachNote(icon: Icons.smartphone, text: l.t('spKept')),
            if (moved) ...[
              const SizedBox(height: 8),
              CoachNote(icon: Icons.event_repeat, text: l.t('spDaysChanged')),
            ],
            ..._profileHint(l),
            if (!done)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () => _restart(plan.sportId),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: Text(l.t('spRestart')),
                ),
              ),
          ],
        ),
      ),
    ];
  }
}

/// Jalur 90 hari: ketik untuk membuka satu hari.
class _DayStrip extends StatefulWidget {
  const _DayStrip({
    super.key,
    required this.plan,
    required this.today,
    required this.selected,
    required this.onSelect,
  });

  final SportPlan plan;
  final int today;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  State<_DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<_DayStrip> {
  static const _extent = 60.0;

  late final _scroll = ScrollController(
      initialScrollOffset: (widget.selected - 2).clamp(0, 90) * _extent);

  @override
  void didUpdateWidget(_DayStrip old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected || !_scroll.hasClients) return;
    final to = ((widget.selected - 2) * _extent)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(to,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final code = l.locale.languageCode;
    final weekday = DateFormat.E(code), full = DateFormat.MMMEd(code);
    return SizedBox(
      height: 44 + MediaQuery.textScalerOf(context).scale(36),
      child: ListView.builder(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        itemExtent: _extent,
        itemCount: kSportPlanDays,
        itemBuilder: (context, i) {
          final on = i == widget.selected;
          final trains = widget.plan.trains(i);
          final date = widget.plan.dateOf(i);
          final color = on ? Colors.white : mm.onCard;
          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Semantics(
              button: true,
              selected: on,
              label: '${CoachText('spDayOf', {'n': i + 1}).of(l)}, '
                  '${full.format(date)}, '
                  '${l.t(trains ? 'spTrainDay' : 'smRest')}',
              excludeSemantics: true,
              child: Material(
                color: on ? AppColors.primaryRed : mm.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: on || i == widget.today
                        ? AppColors.primaryRed
                        : mm.border,
                    width: i == widget.today ? 1.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => widget.onSelect(i),
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(weekday.format(date),
                              style: TextStyle(fontSize: 12, color: color)),
                          Text('${i + 1}',
                              style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: color)),
                          Icon(
                              trains
                                  ? Icons.fitness_center
                                  : Icons.spa_outlined,
                              size: 14,
                              color: on
                                  ? Colors.white
                                  : trains
                                      ? AppColors.primaryRed
                                      : mm.iconMuted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Satu hari dalam pelan. Tanpa [onSwap], ia contoh sahaja.
class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.title,
    required this.plan,
    required this.day,
    required this.target,
    this.logged = const {},
    this.onPrevious,
    this.onNext,
    this.onToday,
    this.onSwap,
    this.onAte,
  });

  final String title;
  final SportPlan plan;
  final int day;
  final int target;
  final Set<String> logged;
  final VoidCallback? onPrevious, onNext, onToday;
  final void Function(String slot)? onSwap;
  final void Function(String slot, Dish dish, double amount)? onAte;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final meals = plan.days[day];
    final amounts = sportPlanPortions(meals, target);
    int sum(int Function(Dish d) of) => meals.entries
        .fold(0, (s, e) => s + (of(e.value) * amounts[e.key]!).round());
    final kcal = sum((d) => d.calories);
    final muted =
        TextStyle(fontSize: 12.5, height: 1.45, color: mm.onCardMuted);
    final date =
        DateFormat.MMMEd(l.locale.languageCode).format(plan.dateOf(day));
    final rest = target - kcal;
    return FitSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: mm.onCard)),
                    const SizedBox(height: 2),
                    Text(
                        '$date · '
                        '${l.t(plan.trains(day) ? 'spTrainDay' : 'smRest')}',
                        style: TextStyle(
                            fontSize: 13, height: 1.4, color: mm.onCard)),
                  ],
                ),
              ),
              if (onSwap != null) ...[
                IconButton(
                  onPressed: onPrevious,
                  tooltip: l.t('spPrevDay'),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  onPressed: onNext,
                  tooltip: l.t('spNextDay'),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
              CoachText('spDayTotal', {
                'a': coachNumber(kcal),
                'p': sum((d) => d.protein),
                'rm': sum((d) => d.price),
              }).of(l),
              style: muted),
          if (onToday != null)
            TextButton.icon(
              onPressed: onToday,
              style: TextButton.styleFrom(
                  minimumSize: const Size(48, 44),
                  padding: const EdgeInsetsDirectional.only(end: 10)),
              icon: const Icon(Icons.today, size: 18),
              label: Text(l.t('spGoToday')),
            ),
          if (meals.isEmpty) ...[
            const SizedBox(height: 12),
            CoachNote(icon: Icons.search_off, text: l.t('coachNoDish')),
          ],
          for (final MapEntry(key: slot, value: dish) in meals.entries) ...[
            Divider(height: 21, color: mm.border),
            _meal(context, l, slot, dish, amounts[slot]!),
          ],
          if (meals.isNotEmpty && rest >= 80) ...[
            Divider(height: 21, color: mm.border),
            Text(
                CoachText(rest > target * 0.25 ? 'mpDayRestBig' : 'mpDayRest',
                    {'n': coachNumber(rest)}).of(l),
                style: muted),
          ],
        ],
      ),
    );
  }

  Widget _meal(BuildContext context, AppLocalizations l, String slot, Dish dish,
      double amount) {
    final mm = context.mm;
    final name = dish.nameFor(l.locale.languageCode);
    int scaled(int n) => (n * amount).round();
    final style = TextStyle(fontSize: 12.5, height: 1.4, color: mm.onCardMuted);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(_slotIcons[slot], size: 22, color: AppColors.primaryRed),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(mealSlotLabel(l, slot),
                  style: TextStyle(fontSize: 12, color: mm.onCardMuted)),
              Text(name,
                  style: TextStyle(
                      fontSize: 14.5,
                      height: 1.35,
                      fontWeight: FontWeight.w800,
                      color: mm.onCard)),
              const SizedBox(height: 2),
              if (amount != 1)
                Text(CoachText('spPortion', {'n': portionText(amount)}).of(l),
                    style: style.copyWith(
                        fontWeight: FontWeight.w700, color: mm.onCard)),
              Text(
                  CoachText('coachDishNumbers', {
                    'cal': scaled(dish.calories),
                    'p': scaled(dish.protein),
                    'rm': scaled(dish.price),
                  }).of(l),
                  style: style),
              if (logged.contains(dish.id))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle,
                          size: 18, color: AppColors.healthyGreen),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(l.t('spLogged'),
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: mm.onCard)),
                      ),
                    ],
                  ),
                )
              else if (onAte != null)
                TextButton.icon(
                  onPressed: () => onAte!(slot, dish, amount),
                  style: TextButton.styleFrom(
                      minimumSize: const Size(48, 44),
                      padding: const EdgeInsetsDirectional.only(end: 10)),
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(l.t('coachAteThis')),
                ),
            ],
          ),
        ),
        if (onSwap != null)
          IconButton(
            tooltip: CoachText('mpChangeDish', {'name': name}).of(l),
            onPressed: () => onSwap!(slot),
            icon: const Icon(Icons.swap_horiz,
                size: 22, color: AppColors.primaryRed),
          ),
      ],
    );
  }
}
