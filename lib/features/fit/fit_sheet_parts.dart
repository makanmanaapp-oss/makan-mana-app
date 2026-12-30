import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';

/// Bahagian yang dikongsi oleh semua helaian log Fit.
Future<T?> showFitSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.mm.appBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: SafeArea(top: false, child: child),
      ),
    );

class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      );
}

class SheetSaveButton extends StatelessWidget {
  const SheetSaveButton(
      {super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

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

InputDecoration sheetDecoration(BuildContext context, String label,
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

class SheetNumberField extends StatelessWidget {
  const SheetNumberField({
    super.key,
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
          decoration: sheetDecoration(context, label, error: error),
        ),
      );
}

/// Pilihan ringkas: menunjukkan yang dipilih, ketik untuk menukar.
class SheetChoice extends StatelessWidget {
  const SheetChoice({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.labels,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String tooltip;
  final List<String> labels;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    return PopupMenuButton<int>(
      tooltip: tooltip,
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final (i, t) in labels.indexed)
          PopupMenuItem(value: i, child: Text(t)),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: mm.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: mm.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: mm.iconMuted),
            const SizedBox(width: 8),
            Flexible(
              child: Text(labels[value],
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: mm.onCard)),
            ),
            const SizedBox(width: 2),
            Icon(Icons.arrow_drop_down, size: 20, color: mm.iconMuted),
          ],
        ),
      ),
    );
  }
}
