import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/time_slot_utils.dart';
import '../coach/coach_text.dart';
import '../coach/dishes.dart';
import 'fit_advice.dart';
import 'fit_models.dart';
import 'fit_providers.dart';
import 'fit_service.dart';

/// Nama rekod dalam bahasa pengguna; nama yang ditaip sendiri dikekalkan.
String loggedFoodName(AppLocalizations l, String? stored) =>
    dishByName(stored)?.nameFor(l.locale.languageCode) ?? stored ?? '-';

/// Beritahu hasil log, dengan butang batal. [log] null = tidak disimpan.
void showLoggedSnack(
    BuildContext context, FitService service, Map<String, dynamic>? log,
    {VoidCallback? onChanged}) {
  final l = AppLocalizations.of(context);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      content: Text(log == null
          ? l.t('fitLogFailed')
          : CoachText('fitLoggedItem', {
              'name': loggedFoodName(l, log['menuName'] as String?),
              'n': '${log['caloriesEstimate']}',
            }).of(l)),
      action: log == null
          ? null
          : SnackBarAction(
              label: l.t('fitUndo'),
              onPressed: () {
                service.removeMeal(log);
                onChanged?.call();
              },
            ),
    ));
}

Future<void> _showSheet(BuildContext context, Widget child) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.mm.appBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: SafeArea(top: false, child: child),
      ),
    );

/// Sheet log makanan: senarai pantas, atau isi sendiri.
Future<void> showMealLogSheet(BuildContext context, WidgetRef ref,
        {VoidCallback? onChanged}) =>
    _showSheet(
      context,
      _MealLogSheet(
        onLog: (food) {
          final service = ref.read(fitServiceProvider);
          showLoggedSnack(context, service, food(service),
              onChanged: onChanged);
          onChanged?.call();
        },
      ),
    );

typedef _Log = Map<String, dynamic>? Function(FitService service);

class _MealLogSheet extends StatefulWidget {
  const _MealLogSheet({required this.onLog});

  final void Function(_Log log) onLog;

  @override
  State<_MealLogSheet> createState() => _MealLogSheetState();
}

class _MealLogSheetState extends State<_MealLogSheet> {
  bool _manual = false, _tried = false, _sweetDrink = false;
  bool? _balanced;
  String _query = '';
  final _name = TextEditingController();
  final _cal = TextEditingController();
  final _protein = TextEditingController();
  final _carbs = TextEditingController();
  final _fat = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _cal, _protein, _carbs, _fat]) {
      c.dispose();
    }
    super.dispose();
  }

  void _finish(_Log log) {
    Navigator.pop(context);
    widget.onLog(log);
  }

  void _logQuick(Dish d, {bool drink = false, bool sugary = false}) =>
      _finish((service) => service.logMeal(
            menuName: d.canonicalName,
            calories: d.calories,
            proteinG: d.protein,
            carbsG: d.carbs,
            fatG: d.fat,
            source: 'quick_log',
            isHealthy: !drink && d.balanced,
            isDrink: drink,
            sugaryDrink: sugary,
            mealTime: TimeSlotUtils.now(),
          ));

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

  void _logManual() {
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
    final balanced = _isBalanced, sweet = _sweetDrink;
    _finish((service) => service.logMeal(
          menuName: name,
          calories: calories,
          proteinG: protein,
          carbsG: carbs,
          fatG: fat,
          source: 'manual',
          isHealthy: balanced,
          isDrink: sweet,
          sugaryDrink: sweet,
          mealTime: TimeSlotUtils.now(),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SheetTitle(l.t('fitLogMealTitle')),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: false, label: Text(l.t('fitPickFood'))),
                ButtonSegment(value: true, label: Text(l.t('fitTypeFood'))),
              ],
              selected: {_manual},
              onSelectionChanged: (v) => setState(() => _manual = v.first),
            ),
          ),
          const SizedBox(height: 12),
          Flexible(child: _manual ? _form(l) : _list(l)),
        ],
      ),
    );
  }

  Widget _list(AppLocalizations l) {
    final code = l.locale.languageCode;
    final slot = TimeSlotUtils.now();
    final query = _query.trim().toLowerCase();
    bool match(Dish d) =>
        query.isEmpty || d.names.any((n) => n.toLowerCase().contains(query));
    // Hidangan untuk waktu makan sekarang dahulu.
    final foods = [
      for (final d in kDishes)
        if (d.slots.contains(slot) && match(d)) d,
      for (final d in kDishes)
        if (!d.slots.contains(slot) && match(d)) d,
    ];
    final drinks = [for (final d in kDrinks) if (match(d.drink)) d];
    final rows = <Widget>[
      for (final d in foods)
        _FoodRow(
            name: d.nameFor(code), dish: d, onTap: () => _logQuick(d)),
      for (final d in drinks)
        _FoodRow(
          name: d.drink.nameFor(code),
          dish: d.drink,
          drink: true,
          onTap: () => _logQuick(d.drink, drink: true, sugary: d.sugary),
        ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          onChanged: (v) => setState(() => _query = v),
          textInputAction: TextInputAction.search,
          decoration: _decoration(context, l.t('fitSearchFood'),
              icon: Icons.search),
        ),
        const SizedBox(height: 6),
        Flexible(
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(l.t('fitNoFoodMatch'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.mm.onCardMuted)),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: rows.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: context.mm.border),
                  itemBuilder: (_, i) => rows[i],
                ),
        ),
      ],
    );
  }

  Widget _form(AppLocalizations l) {
    String? wrong(bool bad, String key) => _tried && bad ? l.t(key) : null;
    void changed(String _) => setState(() {});
    Widget number(TextEditingController c, String label, String? error) =>
        _NumberField(
            controller: c, label: label, error: error, onChanged: changed);
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 6),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 80,
            onChanged: changed,
            decoration: _decoration(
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
          _SaveButton(label: l.t('fitSaveLog'), onPressed: _logManual),
        ],
      ),
    );
  }
}

class _FoodRow extends StatelessWidget {
  const _FoodRow({
    required this.name,
    required this.dish,
    required this.onTap,
    this.drink = false,
  });

  final String name;
  final Dish dish;
  final bool drink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(drink ? Icons.local_cafe_outlined : Icons.restaurant,
          size: 20, color: mm.iconMuted),
      minLeadingWidth: 24,
      title: Text(name,
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
      subtitle: Text(
        CoachText('fitFoodNumbers', {
          'cal': dish.calories,
          'p': dish.protein,
        }).of(l),
        style: TextStyle(fontSize: 12.5, color: mm.onCardMuted),
      ),
      trailing: const Icon(Icons.add_circle_outline,
          color: AppColors.primaryRed),
    );
  }
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800));
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryRed,
            minimumSize: const Size(0, 50),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      );
}

InputDecoration _decoration(BuildContext context, String label,
    {String? error, String? suffix, String? helper, IconData? icon}) {
  final side = BorderSide(color: context.mm.border);
  return InputDecoration(
    labelText: label,
    errorText: error,
    errorMaxLines: 3,
    helperText: helper,
    helperMaxLines: 3,
    suffixText: suffix,
    prefixIcon: icon == null ? null : Icon(icon, size: 20),
    isDense: true,
    filled: true,
    fillColor: context.mm.card,
    border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12), borderSide: side),
    enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12), borderSide: side),
  );
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.controller,
    required this.label,
    this.error,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String? error;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: onChanged,
          decoration: _decoration(context, label, error: error),
        ),
      );
}

/// Sheet nombor generik (langkah / air / berat).
Future<void> showNumberSheet(
  BuildContext context, {
  required String title,
  required String unit,
  required void Function(double value) onSave,
  List<int> quickValues = const [],
  String? helper,
  String? errorText,
  double min = 0,
  double max = double.infinity,
}) =>
    _showSheet(
      context,
      _NumberSheet(
        title: title,
        unit: unit,
        onSave: onSave,
        quickValues: quickValues,
        helper: helper,
        errorText: errorText,
        min: min,
        max: max,
      ),
    );

class _NumberSheet extends StatefulWidget {
  const _NumberSheet({
    required this.title,
    required this.unit,
    required this.onSave,
    required this.quickValues,
    required this.min,
    required this.max,
    this.helper,
    this.errorText,
  });

  final String title, unit;
  final void Function(double value) onSave;
  final List<int> quickValues;
  final double min, max;
  final String? helper, errorText;

  @override
  State<_NumberSheet> createState() => _NumberSheetState();
}

class _NumberSheetState extends State<_NumberSheet> {
  final _controller = TextEditingController();
  bool _bad = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save(double value) {
    Navigator.pop(context);
    widget.onSave(value);
  }

  void _submit() {
    final v = double.tryParse(_controller.text.trim().replaceAll(',', '.'));
    if (v == null ||
        !v.isFinite ||
        v <= 0 ||
        v < widget.min ||
        v > widget.max) {
      setState(() => _bad = true);
      return;
    }
    _save(v);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SheetTitle(widget.title),
          const SizedBox(height: 14),
          if (widget.quickValues.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final v in widget.quickValues)
                  ActionChip(
                    onPressed: () => _save(v.toDouble()),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    backgroundColor: context.mm.card,
                    side: BorderSide(color: context.mm.border),
                    label: Text('+$v ${widget.unit}',
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _controller,
            autofocus: widget.quickValues.isEmpty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) {
              if (_bad) setState(() => _bad = false);
            },
            onSubmitted: (_) => _submit(),
            decoration: _decoration(
              context,
              widget.title,
              suffix: widget.unit,
              helper: widget.helper,
              error: _bad ? widget.errorText ?? l.t('fitInvalidNumber') : null,
            ),
          ),
          const SizedBox(height: 14),
          _SaveButton(label: l.t('fitSaveLog'), onPressed: _submit),
        ],
      ),
    );
  }
}

/// Sheet maklum balas selepas workout.
Future<void> showWorkoutFeedbackSheet(
  BuildContext context,
  WidgetRef ref,
  DailyPlan plan,
) {
  final l = AppLocalizations.of(context);
  // (kod, label, ikon, warna, status, jawapan jurulatih)
  final options = [
    (
      'done',
      l.t('fitFbDone'),
      Icons.check_circle_outline,
      AppColors.healthyGreen,
      'completed',
      'fitFbNextDone'
    ),
    (
      'tooEasy',
      l.t('fitFbEasy'),
      Icons.trending_up,
      AppColors.warmYellow,
      'completed',
      'fitFbNextHarder'
    ),
    (
      'tooHard',
      l.t('fitFbHard'),
      Icons.trending_down,
      AppColors.warningOrange,
      'completed',
      'fitFbNextEasier'
    ),
    (
      'noTime',
      l.t('fitFbNoTime'),
      Icons.schedule,
      context.mm.onCardMuted,
      'skipped',
      'fitFbNextShort'
    ),
    (
      'pain',
      l.t('fitFbPain'),
      Icons.healing,
      AppColors.primaryRed,
      'skipped',
      'fitFbNextPain'
    ),
  ];
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.mm.appBackground,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.t('fitFbTitle'),
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            ...options.map((o) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    onTap: () {
                      ref.read(fitServiceProvider).logWorkout(
                            plan_: plan,
                            status: o.$5,
                            feedback: o.$1,
                          );
                      Navigator.pop(sheetContext);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        duration: Duration(seconds: o.$1 == 'pain' ? 7 : 4),
                        content: Text(l.t(o.$6)),
                      ));
                    },
                    tileColor: context.mm.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: context.mm.border),
                    ),
                    leading: Icon(o.$3, color: o.$4),
                    title: Text(o.$2,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14)),
                  ),
                )),
          ],
        ),
      ),
    ),
  );
}
