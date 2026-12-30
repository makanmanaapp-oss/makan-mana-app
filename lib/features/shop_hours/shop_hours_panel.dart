import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../app/localization/app_localizations.dart';
import '../../core/own_data/shop_hours.dart';
import '../../core/own_data/shop_hours_repository.dart';
import '../../core/providers.dart';
import '../explore/own_data/own_data_map_providers.dart'
    show ownDataIdTokenProvider, ownDataSettingsProvider;
import 'shop_hours_form.dart';

final shopHoursRepositoryProvider =
    Provider.autoDispose<ShopHoursRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return ShopHoursRepository(
    ref.watch(ownDataSettingsProvider),
    client,
    ref.watch(ownDataIdTokenProvider),
  );
});

final shopHoursProvider = FutureProvider.autoDispose.family<ShopHours?, String>(
    (ref, placeId) => ref.watch(shopHoursRepositoryProvider).read(placeId));

final shopHoursClockProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

String shopTimeText(BuildContext context, int minutes) =>
    MaterialLocalizations.of(context)
        .formatTimeOfDay(
          TimeOfDay(
              hour: minutes % dayMinutes ~/ 60,
              minute: minutes % dayMinutes % 60),
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
        )
        // Flutter menulis petang sebagai "P/M" dalam bahasa Melayu.
        .replaceFirst('P/M', 'PTG');

String shopDayText(BuildContext context, List<OpenSpan>? day) {
  final l = AppLocalizations.of(context);
  if (day == null) return l.t('hoursDayUnknown');
  if (day.isEmpty) return l.t('hoursDayClosed');
  return [
    for (final s in day)
      s.close - s.open == dayMinutes
          ? l.t('hoursDayAll')
          : '${shopTimeText(context, s.open)} – ${shopTimeText(context, s.close)}',
  ].join(', ');
}

/// Waktu operasi satu kedai: yang sudah dipersetujui, dan butang untuk mengisi.
class ShopHoursPanel extends ConsumerStatefulWidget {
  const ShopHoursPanel({
    super.key,
    required this.placeId,
    required this.placeName,
    this.closedForNow = false,
  });
  final String placeId, placeName;

  /// Ditutup sementara: waktu mingguan masih dipaparkan, tetapi tidak pernah
  /// dikatakan buka sekarang.
  final bool closedForNow;

  @override
  ConsumerState<ShopHoursPanel> createState() => _ShopHoursPanelState();
}

class _ShopHoursPanelState extends ConsumerState<ShopHoursPanel> {
  bool _thanks = false;

  Future<void> _fill(ShopHours? current) async {
    final l = AppLocalizations.of(context);
    if (ref.read(currentUidProvider).isEmpty) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(l.t('hoursErrSignIn'))));
      return;
    }
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ShopHoursForm(
        placeId: widget.placeId,
        placeName: widget.placeName,
        current: current,
      ),
    );
    if (sent != true || !mounted) return;
    ref.invalidate(shopHoursProvider(widget.placeId));
    setState(() => _thanks = true);
  }

  String _now(AppLocalizations l, ShopHours hours) {
    if (widget.closedForNow) return l.t('ownMapClosed');
    final now = hours.at(ref.watch(shopHoursClockProvider)());
    final time = now.time == null ? '' : shopTimeText(context, now.time!);
    return switch (now.state) {
      ShopState.unknown => l.t('hoursTodayUnknown'),
      ShopState.open when now.time == null => l.t('hoursOpenAllDay'),
      ShopState.open => l.t('hoursOpenUntil').replaceAll('{time}', time),
      ShopState.closed when now.time == null => l.t('hoursClosed'),
      ShopState.closed => l
          .t('hoursOpensAt')
          .replaceAll('{day}', _dayName(l, now.day!))
          .replaceAll('{time}', time),
    };
  }

  String _dayName(AppLocalizations l, int day) {
    final today = ref
        .read(shopHoursClockProvider)()
        .toUtc()
        .add(const Duration(hours: 8))
        .weekday;
    return l.t(day == today - 1 ? 'hoursToday' : 'hoursDay$day');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final read = ref.watch(shopHoursProvider(widget.placeId));
    final hours = read.valueOrNull;
    final known = hours != null && hours.known;
    final small = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Column(
      key: const Key('shop-hours-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.schedule, size: 20, color: theme.colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                !read.hasValue
                    ? l.t(read.hasError ? 'hoursLoadFailed' : 'hoursLoading')
                    : known
                        ? _now(l, hours)
                        : l.t('hoursNone'),
                key: const Key('shop-hours-now'),
                style: known
                    ? theme.textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w600)
                    : null,
              ),
            ),
          ],
        ),
        if (known) ...[
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const Key('shop-hours-week'),
              title: Text(l.t('hoursAllDays')),
              tilePadding: const EdgeInsets.only(left: 30),
              childrenPadding: const EdgeInsets.only(left: 30, bottom: 8),
              children: [
                for (final (i, day) in hours.days.indexed)
                  ShopHoursDayRow(day: i, value: day),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 30),
            child: Text(
              l.t(switch (hours.origin) {
                HoursOrigin.community => 'hoursFromPeople',
                HoursOrigin.website => 'hoursFromSite',
                HoursOrigin.openstreetmap => 'hoursFromOsm',
                HoursOrigin.makanmana => 'hoursFromTeam',
              }),
              style: small,
            ),
          ),
        ] else if (hours != null && hours.answers > 0)
          Padding(
            padding: const EdgeInsets.only(left: 30, top: 4),
            child: Text(
              l.t('hoursWaiting').replaceAll('{n}', '${hours.answers}'),
              key: const Key('shop-hours-waiting'),
              style: small,
            ),
          ),
        if (_thanks)
          Padding(
            padding: const EdgeInsets.only(left: 30, top: 4),
            child: Semantics(
              liveRegion: true,
              child:
                  Text(l.t('hoursThanks'), key: const Key('shop-hours-thanks')),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: read.hasError && !read.hasValue
              ? TextButton.icon(
                  key: const Key('shop-hours-retry'),
                  // Ikon sebaris dengan ikon jam di atasnya.
                  style: TextButton.styleFrom(
                      padding: const EdgeInsetsDirectional.only(end: 12)),
                  onPressed: () =>
                      ref.invalidate(shopHoursProvider(widget.placeId)),
                  icon: const Icon(Icons.refresh),
                  label: Text(l.t('retry')),
                )
              : TextButton.icon(
                  key: const Key('shop-hours-fill'),
                  // Ikon sebaris dengan ikon jam di atasnya.
                  style: TextButton.styleFrom(
                      padding: const EdgeInsetsDirectional.only(end: 12)),
                  onPressed: read.hasValue ? () => _fill(hours) : null,
                  icon: Icon(known ? Icons.edit_outlined : Icons.add),
                  label: Text(l.t(known ? 'hoursFix' : 'hoursAdd')),
                ),
        ),
      ],
    );
  }
}

class ShopHoursDayRow extends StatelessWidget {
  const ShopHoursDayRow({super.key, required this.day, required this.value});
  final int day;
  final List<OpenSpan>? value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Text(AppLocalizations.of(context).t('hoursDay$day')),
            ),
            Expanded(
              flex: 3,
              child: Text(
                shopDayText(context, value),
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ),
      );
}
