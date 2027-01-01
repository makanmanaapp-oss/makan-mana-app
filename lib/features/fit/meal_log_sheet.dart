import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/time_slot_utils.dart';
import '../coach/coach_text.dart';
import '../coach/foods.dart';
import '../coach/meal_habits.dart';
import 'fit_models.dart';
import 'fit_providers.dart';
import 'fit_service.dart';
import 'fit_sheet_parts.dart';

String _cap(String s) => s[0].toUpperCase() + s.substring(1);

/// Nama waktu makan.
String mealSlotLabel(AppLocalizations l, String slot) => switch (slot) {
      'tea' => l.t('mealTea'),
      'supper' => l.t('mealSupper'),
      _ => l.t('slot${_cap(slot)}'),
    };

/// 0.5 -> ½, 1.5 -> 1½, 2.25 -> 2.3.
String portionText(double n) {
  final whole = n.floor(), part = n - whole;
  if (part == 0) return '$whole';
  if (part == 0.5) return whole == 0 ? '½' : '$whole½';
  return n.toStringAsFixed(1);
}

/// "1½ pinggan", "10 cucuk".
String servingText(AppLocalizations l, Food f, [double amount = 1]) {
  final n = f.count * amount;
  var unit = l.t('foodUnit${_cap(f.unit.name)}');
  if (l.locale.languageCode == 'en' && n > 1 && f.unit != FoodUnit.tbsp) {
    unit = unit.endsWith('s') ? '${unit}es' : '${unit}s';
  }
  return CoachText('foodServing', {'n': portionText(n), 'unit': unit}).of(l);
}

/// Nama rekod dalam bahasa pengguna; nama yang ditaip sendiri dikekalkan.
String loggedFoodName(AppLocalizations l, Map<String, dynamic> log) {
  final parts = portionsOf(log);
  if (parts.isEmpty) return log['menuName'] as String? ?? '-';
  final code = l.locale.languageCode;
  return [
    for (final p in parts)
      p.amount == 1
          ? p.food.nameFor(code)
          : '${p.food.nameFor(code)} ×${portionText(p.amount)}'
  ].join(' + ');
}

/// Beritahu hasil log, dengan butang batal. [logs] null = tidak disimpan.
void showLoggedSnack(
    BuildContext context, FitService service, List<Map<String, dynamic>>? logs,
    {VoidCallback? onChanged}) {
  final l = AppLocalizations.of(context);
  final total = (logs ?? const []).fold<int>(
      0, (s, m) => s + ((m['caloriesEstimate'] as num?) ?? 0).round());
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      content: Text(
        logs == null
            ? l.t('fitLogFailed')
            : CoachText('fitLoggedItem', {
                'name': [for (final m in logs) loggedFoodName(l, m)].join(', '),
                'n': coachNumber(total),
              }).of(l),
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
      ),
      action: logs == null
          ? null
          : SnackBarAction(
              label: l.t('fitUndo'),
              onPressed: () {
                service.removeMeals(logs);
                onChanged?.call();
              },
            ),
    ));
}

/// Helaian log makanan: susun satu pinggan daripada senarai, atau isi sendiri.
/// [start] ialah makanan yang sudah dipilih. Benar jika ada yang direkod.
Future<bool> showMealLogSheet(BuildContext context, WidgetRef ref,
    {VoidCallback? onChanged,
    Iterable<Portion> start = const [],
    String? slot}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final log = await showFitSheet<_Log>(
      context, _MealLogSheet(start: start.toList(), slot: slot));
  if (log == null || !context.mounted) return false;
  final service = container.read(fitServiceProvider);
  final day = log.yesterday ? _yesterday(container.read(fitDayProvider)) : null;
  // Jumlah semalam disimpan dalam ingatan: baca semula selepas ia berubah.
  void changed() {
    if (log.yesterday) container.invalidate(recentMetricsProvider);
    onChanged?.call();
  }

  final logs = log.write(service, day);
  showLoggedSnack(context, service, logs, onChanged: changed);
  changed();
  return logs != null;
}

DateTime _yesterday(DateTime today) =>
    DateTime(today.year, today.month, today.day - 1, 12);

class _Log {
  const _Log(this.write, {required this.yesterday});

  final List<Map<String, dynamic>>? Function(FitService service, DateTime? day)
      write;
  final bool yesterday;
}

class _MealLogSheet extends ConsumerStatefulWidget {
  const _MealLogSheet({this.start = const [], this.slot});

  final List<Portion> start;
  final String? slot;

  @override
  ConsumerState<_MealLogSheet> createState() => _MealLogSheetState();
}

class _MealLogSheetState extends ConsumerState<_MealLogSheet> {
  bool _manual = false, _tried = false, _sweetDrink = false, _yesterday = false;
  bool? _balanced;
  late String _slot = widget.slot ?? TimeSlotUtils.now();
  String _query = '';

  /// null = "Kerap dimakan".
  FoodGroup? _group;
  bool _picked = false;
  late final _plate = {for (final p in widget.start) p.food.id: p};
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _cal = TextEditingController();
  final _protein = TextEditingController();
  final _carbs = TextEditingController();
  final _fat = TextEditingController();

  @override
  void dispose() {
    for (final c in [_search, _name, _cal, _protein, _carbs, _fat]) {
      c.dispose();
    }
    super.dispose();
  }

  void _change(Food f, double by) => setState(() {
        final now = _plate[f.id]?.amount ?? 0;
        final next = now == 0 ? by : now + by;
        if (next <= 0) {
          _plate.remove(f.id);
        } else {
          _plate[f.id] = Portion(f, next.clamp(0.5, 6));
        }
      });

  void _swap(Food from, Food to) => setState(() {
        final amount = _plate.remove(from.id)?.amount ?? 1;
        final now = _plate[to.id]?.amount ?? 0;
        _plate[to.id] = Portion(to, (now + amount).clamp(0.5, 6));
      });

  void _savePlate() {
    final items = _plate.values.toList(), slot = _slot;
    Navigator.pop(
        context,
        _Log((s, day) => s.logPlate(items, mealTime: slot, day: day),
            yesterday: _yesterday));
  }

  /// null = tidak sah. Kotak kosong dikira 0.
  int? _number(TextEditingController c, int max) {
    final text = c.text.trim();
    if (text.isEmpty) return 0;
    final v = double.tryParse(text.replaceAll(',', '.'));
    return v == null || !v.isFinite || v < 0 || v > max ? null : v.round();
  }

  int? get _calories {
    final v = _number(_cal, 5000);
    return v == null || v == 0 ? null : v;
  }

  bool get _isBalanced =>
      !_sweetDrink &&
      (_balanced ??
          looksBalanced(
            calories: _calories ?? 0,
            protein: _number(_protein, 500) ?? 0,
            fat: _number(_fat, 500) ?? 0,
          ) ??
          false);

  void _saveManual() {
    setState(() => _tried = true);
    final name = _name.text.trim();
    final calories = _calories;
    final protein = _number(_protein, 500);
    final carbs = _number(_carbs, 1000);
    final fat = _number(_fat, 500);
    if (name.isEmpty ||
        calories == null ||
        protein == null ||
        carbs == null ||
        fat == null) {
      return;
    }
    final balanced = _isBalanced, sweet = _sweetDrink, slot = _slot;
    Navigator.pop(
        context,
        _Log(
            (s, day) => s.logMeal(
                  menuName: name,
                  calories: calories,
                  proteinG: protein,
                  carbsG: carbs,
                  fatG: fat,
                  source: 'manual',
                  isHealthy: balanced,
                  isDrink: sweet,
                  sugaryDrink: sweet,
                  mealTime: slot,
                  day: day,
                ),
            yesterday: _yesterday));
  }

  void _openManual([String? name]) => setState(() {
        _manual = true;
        if (name != null && _name.text.trim().isEmpty) _name.text = name;
      });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FractionallySizedBox(
      heightFactor: 0.94,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _manual ? _form(l) : _list(l)),
          if (!_manual && _plate.isNotEmpty)
            PlatePanel(
              items: _plate.values.toList(),
              today: !_yesterday,
              onRemove: (f) => setState(() => _plate.remove(f.id)),
              onSwap: _swap,
              onSave: _savePlate,
            ),
        ],
      ),
    );
  }

  List<Widget> _header(AppLocalizations l) => [
        Row(
          children: [
            Expanded(child: SheetTitle(l.t('fitLogMealTitle'))),
            const SizedBox(width: 8),
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () => setState(() => _manual = !_manual),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
                  icon: Icon(_manual ? Icons.list : Icons.edit_outlined,
                      size: 18),
                  label: Text(l.t(_manual ? 'logBackToList' : 'fitTypeFood')),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            SheetChoice(
              icon: Icons.today_outlined,
              tooltip: l.t('logDayPick'),
              labels: [l.t('dayToday'), l.t('logYesterday')],
              value: _yesterday ? 1 : 0,
              onChanged: (i) => setState(() => _yesterday = i == 1),
            ),
            SheetChoice(
              icon: Icons.schedule,
              tooltip: l.t('logSlotPick'),
              labels: [for (final s in kMealSlots) mealSlotLabel(l, s)],
              value: kMealSlots.indexOf(_slot),
              onChanged: (i) => setState(() => _slot = kMealSlots[i]),
            ),
          ],
        ),
        const SizedBox(height: 10),
      ];

  Widget _list(AppLocalizations l) {
    final code = l.locale.languageCode;
    final habits = ref.watch(foodHabitsProvider);
    final usual = {for (final h in habits) h.food.id: h};
    final group = _picked || habits.isNotEmpty ? _group : FoodGroup.meal;
    final query = _query.trim();
    final List<Food> foods;
    if (query.isNotEmpty) {
      // Makanan sendiri yang pernah ditaip turut dicari.
      final key = foodSearchKey(query);
      foods = [
        for (final h in habits)
          if (h.food.id.startsWith('own:') &&
              foodSearchKey(h.food.canonicalName).contains(key))
            h.food,
        ...searchFoods(query),
      ];
    } else if (group == null) {
      foods = [for (final h in habits.take(30)) h.food];
    } else {
      final all = kFoods.where((f) => f.group == group).toList();
      // Hidangan untuk waktu makan ini dahulu.
      foods = [
        ...all.where((f) => f.dish?.slots.contains(_slot) ?? true),
        ...all.where((f) => !(f.dish?.slots.contains(_slot) ?? true)),
      ];
    }
    final head = <Widget>[
      ..._header(l),
      TextField(
        controller: _search,
        onChanged: (v) => setState(() => _query = v),
        textInputAction: TextInputAction.search,
        decoration:
            sheetDecoration(context, l.t('fitSearchFood'), icon: Icons.search)
                .copyWith(
          suffixIcon: query.isEmpty
              ? null
              : IconButton(
                  tooltip:
                      MaterialLocalizations.of(context).deleteButtonTooltip,
                  onPressed: () => setState(() {
                    _search.clear();
                    _query = '';
                  }),
                  icon: const Icon(Icons.close, size: 20),
                ),
        ),
      ),
      if (query.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final g in [
                  if (habits.isNotEmpty) null,
                  ...FoodGroup.values
                ])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(g == null
                          ? l.t('logUsual')
                          : l.t('foodGroup${_cap(g.name)}')),
                      selected: g == group,
                      onSelected: (_) => setState(() {
                        _group = g;
                        _picked = true;
                      }),
                    ),
                  ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 4),
    ];
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      itemCount: head.length + foods.length + 1,
      itemBuilder: (context, i) {
        if (i < head.length) return head[i];
        if (i == head.length + foods.length) {
          return foods.isEmpty
              ? _NoMatch(name: query, onType: () => _openManual(query))
              : Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(l.t('logListNote'),
                      style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: context.mm.onCardMuted)),
                );
        }
        final f = foods[i - head.length];
        return FoodRow(
          key: ValueKey(f.id),
          name: f.nameFor(code),
          food: f,
          amount: _plate[f.id]?.amount ?? 0,
          // Tekan sekali terus dapat bahagian yang biasa diambil.
          onAdd: () => _change(
              f, _plate.containsKey(f.id) ? 0.5 : usual[f.id]?.amount ?? 1),
          onLess: () => _change(f, -0.5),
        );
      },
    );
  }

  Widget _form(AppLocalizations l) {
    String? wrong(bool bad, String key) => _tried && bad ? l.t(key) : null;
    void changed(String _) => setState(() {});
    Widget number(TextEditingController c, String label, String? error) =>
        SheetNumberField(
            controller: c, label: label, error: error, onChanged: changed);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      children: [
        ..._header(l),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 80,
          onChanged: changed,
          decoration: sheetDecoration(
            context,
            l.t('fitMealName'),
            error: wrong(_name.text.trim().isEmpty, 'fitNeedMealName'),
          ).copyWith(counterText: ''),
        ),
        const SizedBox(height: 10),
        number(_cal, '${l.t('fitCalories')} (kcal)',
            wrong(_calories == null, 'fitInvalidCalories')),
        number(_protein, '${l.t('fitProtein')} (g)',
            wrong(_number(_protein, 500) == null, 'fitInvalidMacro')),
        number(_carbs, '${l.t('fitCarbs')} (g)',
            wrong(_number(_carbs, 1000) == null, 'fitInvalidMacro')),
        number(_fat, '${l.t('fitFat')} (g)',
            wrong(_number(_fat, 500) == null, 'fitInvalidMacro')),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _sweetDrink,
          onChanged: (v) => setState(() => _sweetDrink = v),
          title: Text(l.t('fitIsSweetDrink')),
        ),
        if (!_sweetDrink)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _isBalanced,
            onChanged: (v) => setState(() => _balanced = v),
            title: Text(l.t('fitIsBalanced')),
            subtitle: Text(l.t('fitIsBalancedHint')),
          ),
        const SizedBox(height: 8),
        SheetSaveButton(label: l.t('fitSaveLog'), onPressed: _saveManual),
      ],
    );
  }
}

class _NoMatch extends StatelessWidget {
  const _NoMatch({required this.name, required this.onType});

  final String name;
  final VoidCallback onType;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Text(CoachText('logNoMatch', {'name': name}).of(l),
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.4, color: context.mm.onCardMuted)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onType,
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 46)),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(l.t('logTypeThis')),
          ),
        ],
      ),
    );
  }
}

/// Satu makanan dengan hidangan, kalori dan butang tambah atau kurang.
class FoodRow extends StatelessWidget {
  const FoodRow({
    super.key,
    required this.name,
    required this.food,
    required this.amount,
    required this.onAdd,
    required this.onLess,
  });

  final String name;
  final Food food;
  final double amount;
  final VoidCallback onAdd, onLess;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final on = amount > 0;
    final p = Portion(food, on ? amount : 1);
    final size = food.grams == 0
        ? ''
        : ' (${(food.grams * p.amount).round()} ${food.isDrink ? 'ml' : 'g'})';
    return Column(
      children: [
        InkWell(
          onTap: onAdd,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: TextStyle(
                              fontSize: 14.5,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                              color: mm.onCard)),
                      const SizedBox(height: 2),
                      Text(
                        '${servingText(l, food, p.amount)}$size · '
                        '${CoachText('foodRowNumbers', {
                              'cal': p.calories,
                              'p': p.protein,
                            }).of(l)}',
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: on ? mm.onCard : mm.onCardMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                if (on)
                  IconButton(
                    tooltip: CoachText('logLess', {'name': name}).of(l),
                    onPressed: onLess,
                    icon:
                        Icon(Icons.remove_circle_outline, color: mm.iconMuted),
                  ),
                IconButton(
                  tooltip: CoachText(on ? 'logMore' : 'logAdd', {'name': name})
                      .of(l),
                  onPressed: onAdd,
                  icon: Icon(on ? Icons.add_circle : Icons.add_circle_outline,
                      color: AppColors.primaryRed),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: mm.border),
      ],
    );
  }
}

/// Pinggan yang sedang disusun: isi, jumlah, baki hari ini dan butang rekod.
class PlatePanel extends ConsumerWidget {
  const PlatePanel({
    super.key,
    required this.items,
    required this.today,
    required this.onRemove,
    required this.onSwap,
    required this.onSave,
  });

  final List<Portion> items;
  final bool today;
  final ValueChanged<Food> onRemove;
  final void Function(Food from, Food to) onSwap;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final code = l.locale.languageCode;
    final t = plateTotals(items);
    final targets = today ? ref.watch(nutritionTargetsProvider) : null;
    final eaten =
        (ref.watch(todayMetricsProvider).valueOrNull ?? const DailyMetrics())
            .caloriesIn;
    final left = targets == null ? null : targets.calories - eaten - t.calories;

    // Satu cadangan sahaja: yang paling banyak menjimatkan.
    (Food, Food, int)? swap;
    if (ref.watch(wantsLighterProvider)) {
      final limits = ref.watch(fitFoodLimitsProvider);
      for (final i in items) {
        final to = swapFor(i.food, limits);
        if (to == null) continue;
        final saves = i.calories - Portion(to, i.amount).calories;
        if (saves >= 50 && saves > (swap?.$3 ?? 0)) swap = (i.food, to, saves);
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      decoration: BoxDecoration(
        color: mm.card,
        border: Border(top: BorderSide(color: mm.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final i in items)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: InputChip(
                      label: Text(i.amount == 1
                          ? i.food.nameFor(code)
                          : '${i.food.nameFor(code)} ×${portionText(i.amount)}'),
                      onDeleted: () => onRemove(i.food),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                    ),
                  ),
              ],
            ),
          ),
          if (swap case (final from, final to, final saves)?)
            TextButton.icon(
              onPressed: () => onSwap(from, to),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                padding: EdgeInsets.zero,
                alignment: AlignmentDirectional.centerStart,
              ),
              icon: const Icon(Icons.swap_horiz, size: 20),
              label: Text(CoachText('logSwap', {
                'name': to.nameFor(code),
                'n': coachNumber(saves),
              }).of(l)),
            ),
          if (left != null)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 8),
              child: Text(
                CoachText(left >= 0 ? 'logLeftAfter' : 'logOverAfter',
                    {'n': coachNumber(left.abs())}).of(l),
                style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: mm.onCardMuted),
              ),
            )
          else
            const SizedBox(height: 6),
          SheetSaveButton(
            label: CoachText('logSave', {'n': coachNumber(t.calories)}).of(l),
            onPressed: onSave,
          ),
        ],
      ),
    );
  }
}
