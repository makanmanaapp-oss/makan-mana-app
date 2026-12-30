import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import 'fit_models.dart';
import 'fit_providers.dart';
import 'fit_sheet_parts.dart';

export 'meal_log_sheet.dart';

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
    showFitSheet(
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
          SheetTitle(widget.title),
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
            decoration: sheetDecoration(
              context,
              widget.title,
              suffix: widget.unit,
              helper: widget.helper,
              error: _bad ? widget.errorText ?? l.t('fitInvalidNumber') : null,
            ),
          ),
          const SizedBox(height: 14),
          SheetSaveButton(label: l.t('fitSaveLog'), onPressed: _submit),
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
