import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_constants.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../coach/coach_providers.dart';
import '../coach/coach_text.dart';
import '../coach/dish_advisor.dart';
import '../coach/dish_card.dart';
import '../coach/sport_fuel.dart';
import 'fit_providers.dart';
import 'fit_sheet_parts.dart';
import 'fit_widgets.dart';
import 'meal_log_sheet.dart';
import 'sport_moods_data.dart';
import 'sport_picker.dart';

const _timeKeys = {
  FuelTime.before: 'smBefore',
  FuelTime.after: 'smAfter',
  FuelTime.rest: 'smRest',
};

/// Menu sebelum latihan, selepas latihan dan hari rehat bagi satu sukan,
/// selepas pantang dan diet pengguna ditapis.
class SportMenuScreen extends ConsumerStatefulWidget {
  const SportMenuScreen({super.key});

  @override
  ConsumerState<SportMenuScreen> createState() => _SportMenuScreenState();
}

class _SportMenuScreenState extends ConsumerState<SportMenuScreen> {
  static const _firstFew = 4, _more = 20;

  String? _sport;
  FuelTime? _time;

  /// Berapa hidangan yang ditunjuk dalam setiap kumpulan.
  final _shown = <String, int>{};

  Future<void> _pick(String? current) async {
    final id = await pickSport(context, current);
    if (id == null || !mounted) return;
    setState(() {
      _sport = id;
      _shown.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final pro = ref.watch(fitAccessProvider) == FitAccess.full;
    final limits = ref.watch(fitFoodLimitsProvider);
    final contextMood =
        ref.watch(makanManaUserContextProvider.select((c) => c.sportMood));
    final id = _sport ??
        ref.watch(fitProfileProvider).valueOrNull?.selectedSportMood ??
        contextMood;
    final sport = kSportMoods.where((m) => m.id == id).firstOrNull;
    final fuel = kSportFuel[sport?.id];

    final children = <Widget>[
      FitSectionCard(
        title: l.t('smSport'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SportButton(sport: sport, onTap: () => _pick(sport?.id)),
            if (sport != null) ...[
              const SizedBox(height: 10),
              Text(l.t(sport.foodFocusKey),
                  style: TextStyle(
                      fontSize: 13.5, height: 1.45, color: mm.onCard)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () =>
                      context.push(RoutePaths.fitSportPlan, extra: sport.id),
                  style:
                      OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  icon: const Icon(Icons.calendar_month_outlined, size: 20),
                  label: Text(l.t('spOpen'), textAlign: TextAlign.center),
                ),
              ),
            ],
          ],
        ),
      ),
    ];

    if (sport != null && fuel != null) {
      final plan = ref.watch(todayPlanProvider);
      final done =
          ref.watch(todayMetricsProvider).valueOrNull?.workoutCompleted ??
              false;
      final today =
          todayFuelTime(resting: plan?.isRestDay ?? false, done: done);
      final wanted = _time ?? today;
      final time = fuel.times.contains(wanted) ? wanted : fuel.times.first;
      final training = (fuel: fuel, time: time);
      final picks = sportMenu(training, limits,
          nearby: ref.watch(coachShopsProvider).valueOrNull ?? const []);
      children.addAll([
        if (fuel.times.length > 1) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final t in fuel.times)
                ChoiceChip(
                  label: Text(l.t(_timeKeys[t]!)),
                  selected: t == time,
                  onSelected: (_) => setState(() {
                    _time = t;
                    _shown.clear();
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        FitSectionCard(
          title: l.t(_timeKeys[time]!),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(trainingRule(training).of(l),
                  style: TextStyle(
                      fontSize: 13.5, height: 1.45, color: mm.onCard)),
              const SizedBox(height: 12),
              if (limits.activeDiets.isEmpty)
                CoachNote(icon: Icons.restaurant_menu, text: l.t('dietNoneYet'))
              else
                DietNotes(limits: limits),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () => context.push(RoutePaths.pmDietAllergy),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
                  icon: const Icon(Icons.tune, size: 18),
                  label: Text(l.t(
                      limits.activeDiets.isEmpty ? 'dietPick' : 'dietChange')),
                ),
              ),
            ],
          ),
        ),
        if (picks.isEmpty)
          FitSectionCard(
            child: CoachNote(icon: Icons.search_off, text: l.t('smNone')),
          )
        else ...[
          if (time == FuelTime.before) ...[
            ..._group(l, 'smFullMeal', pro, limits, [
              for (final p in picks)
                if (!_snack(p)) p
            ]),
            if (pro)
              ..._group(l, 'smSnack', pro, limits, [
                for (final p in picks)
                  if (_snack(p)) p
              ]),
          ] else
            ..._group(l, null, pro, limits, picks),
          if (!pro && picks.length > 1)
            SheetSaveButton(
              label: CoachText('smLocked', {'n': picks.length - 1}).of(l),
              onPressed: () => context.push(RoutePaths.paywall,
                  extra: fitPaywallArgs('sport_mood', 'sport_menu')),
            ),
        ],
      ]);
    }
    children.add(Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(l.t('smEstimate'),
          style: TextStyle(fontSize: 12, height: 1.4, color: mm.onCardMuted)),
    ));

    return Scaffold(
      appBar: AppBar(title: Text(l.t('smTitle'))),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: children,
        ),
      ),
    );
  }

  static bool _snack(DishPick p) => p.dish.calories < kSnackCalories;

  List<Widget> _group(AppLocalizations l, String? titleKey, bool pro,
      FoodLimits limits, List<DishPick> picks) {
    if (picks.isEmpty) return const [];
    final key = titleKey ?? '';
    final shown = picks.take(pro ? _shown[key] ?? _firstFew : 1);
    final more = pro ? min(_more, picks.length - shown.length) : 0;
    final count = CoachText('smCount', {'n': picks.length}).of(l);
    final mm = context.mm;
    return [
      FitSectionCard(
        title: titleKey == null ? count : l.t(titleKey),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (titleKey != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(count,
                    style: TextStyle(fontSize: 12.5, color: mm.onCardMuted)),
              ),
            for (final (i, p) in shown.indexed) ...[
              if (i > 0) Divider(height: 25, color: mm.border),
              DishTile(
                  pick: p, macros: true, onAte: pro ? () => _ate(p) : null),
            ],
            if (more > 0)
              SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton(
                    onPressed: () =>
                        setState(() => _shown[key] = shown.length + more),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48)),
                    child: Text(CoachText('smShowMore', {'n': more}).of(l),
                        textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }

  void _ate(DishPick p) {
    final service = ref.read(fitServiceProvider);
    showLoggedSnack(context, service,
        service.logDish(p, ref.read(fitProfileProvider).valueOrNull));
  }
}
