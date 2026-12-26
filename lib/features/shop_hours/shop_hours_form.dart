import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/own_data/shop_hours.dart';
import '../../core/own_data/shop_hours_repository.dart';
import 'shop_hours_panel.dart';

enum _Kind { open, allDay, closed }

/// Borang waktu kedai. Tiada nilai lalai: dua orang yang hanya menekan "Hantar"
/// tidak boleh menghasilkan waktu yang tiada siapa pun semak.
class ShopHoursForm extends ConsumerStatefulWidget {
  const ShopHoursForm({
    super.key,
    required this.placeId,
    required this.placeName,
    this.current,
  });

  /// Null untuk kedai yang belum ada: tiada apa dihantar, jawapan dipulangkan
  /// kepada pemanggil.
  final String? placeId;
  final String placeName;
  final ShopHours? current;

  @override
  ConsumerState<ShopHoursForm> createState() => _ShopHoursFormState();
}

class _ShopHoursFormState extends ConsumerState<ShopHoursForm> {
  // Setengah jam, supaya jawapan orang yang berbeza mudah sepadan.
  static const _step = 30;

  late final List<List<OpenSpan>?> _days =
      widget.current?.days.toList() ?? List.filled(7, null);
  final _selected = <int>{};
  _Kind _kind = _Kind.open;
  int? _open, _close;
  bool _busy = false;
  ShopHoursProblem? _problem;

  List<OpenSpan>? get _value => switch (_kind) {
        _Kind.closed => const [],
        _Kind.allDay => const [(open: 0, close: dayMinutes)],
        _Kind.open => _open == null || _close == null
            ? null
            : [(open: _open!, close: _close!)],
      };

  void _apply() {
    for (final day in _selected) {
      _days[day] = _value;
    }
    _selected.clear();
  }

  Future<void> _send() async {
    final placeId = widget.placeId;
    if (placeId == null) {
      _apply();
      return Navigator.of(context).pop(_days);
    }
    setState(() {
      _apply();
      _busy = true;
      _problem = null;
    });
    try {
      await ref.read(shopHoursRepositoryProvider).submit(placeId, _days);
      if (mounted) Navigator.of(context).pop(true);
    } on ShopHoursException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Kekalkan klien sepanjang borang terbuka.
    ref.watch(shopHoursRepositoryProvider);
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final heading = theme.textTheme.titleSmall;

    Widget time(String key, String label, int? value, Iterable<int> options,
            ValueChanged<int?> onChanged) =>
        Expanded(
          child: DropdownButtonFormField<int>(
            // Kunci berubah bersama pilihan supaya medan tidak menyimpan nilai lama.
            key: ValueKey('$key-$value-${options.firstOrNull}'),
            initialValue: value,
            isExpanded: true,
            menuMaxHeight: 320,
            decoration: InputDecoration(labelText: label),
            items: [
              for (final m in options)
                DropdownMenuItem(
                  value: m,
                  child: Text(
                    m >= dayMinutes
                        ? l
                            .t('hoursNextDay')
                            .replaceAll('{time}', shopTimeText(context, m))
                        : shopTimeText(context, m),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _busy ? null : onChanged,
          ),
        );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.t('hoursPanelTitle'), style: theme.textTheme.titleLarge),
          if (widget.placeName.isNotEmpty)
            Text(widget.placeName, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(l.t('hoursFormHint'), style: theme.textTheme.bodySmall),
          const SizedBox(height: 16),
          Text(l.t('hoursPickDays'), style: heading),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                key: const Key('hours-every-day'),
                label: Text(l.t('hoursEveryDay')),
                selected: _selected.length == 7,
                onSelected: (on) => setState(() => on
                    ? _selected.addAll([0, 1, 2, 3, 4, 5, 6])
                    : _selected.clear()),
              ),
              for (var i = 0; i < 7; i++)
                FilterChip(
                  key: Key('hours-day-$i'),
                  label: Text(l.t('hoursDay$i')),
                  selected: _selected.contains(i),
                  onSelected: (on) => setState(
                      () => on ? _selected.add(i) : _selected.remove(i)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(l.t('hoursPickTime'), style: heading),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final (kind, key) in const [
                (_Kind.open, 'hoursKindOpen'),
                (_Kind.allDay, 'hoursDayAll'),
                (_Kind.closed, 'hoursDayClosed'),
              ])
                ChoiceChip(
                  key: Key('hours-kind-${kind.name}'),
                  label: Text(l.t(key)),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
          if (_kind == _Kind.open) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                time(
                  'hours-open',
                  l.t('hoursOpenTime'),
                  _open,
                  [for (var m = 0; m < dayMinutes; m += _step) m],
                  (m) => setState(() {
                    // Kekalkan jam tutup yang sama walaupun waktu buka berubah.
                    if (_close case final close?) {
                      final at = close % dayMinutes;
                      _close = at > m! ? at : at + dayMinutes;
                    }
                    _open = m;
                  }),
                ),
                const SizedBox(width: 12),
                time(
                  'hours-close',
                  l.t('hoursCloseTime'),
                  _close,
                  [
                    if (_open case final open?)
                      for (var m = open + _step;
                          m < open + dayMinutes;
                          m += _step)
                        m,
                  ],
                  (m) => setState(() => _close = m),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.tonal(
            key: const Key('hours-apply'),
            onPressed: _busy || _selected.isEmpty || _value == null
                ? null
                : () => setState(_apply),
            child: Text(l.t('hoursApply')),
          ),
          const SizedBox(height: 16),
          Text(l.t('hoursSummary'), style: heading),
          for (final (i, day) in _days.indexed)
            ShopHoursDayRow(day: i, value: day),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l.t(switch (problem) {
                    ShopHoursProblem.signIn => 'hoursErrSignIn',
                    ShopHoursProblem.blocked => 'hoursErrBlocked',
                    ShopHoursProblem.unavailable => 'hoursErrUnavailable',
                    ShopHoursProblem.limit => 'hoursErrLimit',
                    ShopHoursProblem.tryAgain => 'hoursErrTryAgain',
                  }),
                  key: const Key('hours-problem'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('hours-send'),
            onPressed:
                // Hari yang dipilih tetapi belum "digunakan" turut dihantar.
                _busy ||
                        (_selected.isEmpty
                            ? _days.every((d) => d == null)
                            : _value == null)
                    ? null
                    : _send,
            child: _busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l.t(
                    widget.placeId == null ? 'addShopUseHours' : 'hoursSend')),
          ),
        ],
      ),
    );
  }
}
