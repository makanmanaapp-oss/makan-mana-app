import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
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
import 'sport_mood_display.dart';
import 'sport_moods_data.dart';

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
  static const _firstFew = 4;

  String? _sport;
  FuelTime? _time;
  final _open = <String>{};

  Future<void> _pick(String? current) async {
    final id = await showFitSheet<String>(context, _SportPicker(current));
    if (id == null || !mounted) return;
    setState(() {
      _sport = id;
      _open.clear();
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
            _SportButton(
              icon: sport?.icon ?? Icons.sports_outlined,
              text: sport == null
                  ? l.t('smPickSport')
                  : resolveSportMoodTitle(l, moodId: sport.id),
              onTap: () => _pick(sport?.id),
            ),
            if (sport != null) ...[
              const SizedBox(height: 10),
              Text(l.t(sport.foodFocusKey),
                  style: TextStyle(
                      fontSize: 13.5, height: 1.45, color: mm.onCard)),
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
                    _open.clear();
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
    final all = !pro || _open.contains(key) || picks.length <= _firstFew + 1;
    final shown = !pro
        ? picks.take(1)
        : all
            ? picks
            : picks.take(_firstFew);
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
            if (!all)
              SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton(
                    onPressed: () => setState(() => _open.add(key)),
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48)),
                    child: Text(
                        CoachText('smShowAll', {'n': picks.length}).of(l),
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

class _SportButton extends StatelessWidget {
  const _SportButton(
      {required this.icon, required this.text, required this.onTap});

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: mm.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 22, color: AppColors.primaryRed),
              const SizedBox(width: 12),
              Expanded(
                child: Text(text,
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: mm.onCard)),
              ),
              Icon(Icons.expand_more, color: mm.iconMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _SportPicker extends StatelessWidget {
  const _SportPicker(this.selected);

  final String? selected;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          SheetTitle(l.t('smPickSport')),
          const SizedBox(height: 6),
          Text(l.t('smPickNote'),
              style:
                  TextStyle(fontSize: 13, height: 1.4, color: mm.onCardMuted)),
          for (final MapEntry(key: category, value: sports)
              in sportMoodsByCategory().entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 4),
              child: Semantics(
                header: true,
                child: Text(resolveSportMoodCategoryLabel(l, category),
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: mm.onCardMuted)),
              ),
            ),
            for (final m in sports)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 48,
                  selected: m.id == selected,
                  selectedColor: AppColors.primaryRed,
                  leading: Icon(m.icon, size: 22),
                  title: Text(resolveSportMoodTitle(l, moodId: m.id),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  trailing: m.id == selected
                      ? const Icon(Icons.check, size: 20)
                      : null,
                  onTap: () => Navigator.of(context).pop(m.id),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
