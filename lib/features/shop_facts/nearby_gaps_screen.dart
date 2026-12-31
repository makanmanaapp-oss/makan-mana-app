import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/utils/place_display_format.dart';
import '../../core/utils/shop_labels.dart';
import '../../core/widgets/app_states.dart';
import '../shop_hours/shop_hours_form.dart';
import '../shop_hours/shop_hours_panel.dart' show shopHoursProvider;
import 'shop_facts.dart';
import 'shop_halal_panel.dart';

/// Kedai di sekitar pengguna yang belum ada status halal atau waktu, supaya
/// beberapa kedai boleh dilengkapkan dalam seminit dua.
class NearbyGapsScreen extends ConsumerStatefulWidget {
  const NearbyGapsScreen({super.key});

  @override
  ConsumerState<NearbyGapsScreen> createState() => _NearbyGapsScreenState();
}

class _NearbyGapsScreenState extends ConsumerState<NearbyGapsScreen> {
  List<ShopGap>? _shops;
  String? _problem;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      final shops = await ref.read(shopFactsProvider).near();
      if (!mounted) return;
      setState(() {
        _shops = shops;
        _problem = shops == null ? 'gapsNoLocation' : null;
      });
    } catch (_) {
      if (mounted) setState(() => _problem = 'gapsFailed');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Yang sudah dijawab hilang daripada senarai tanpa memuatkannya semula.
  void _done(ShopGap shop, {bool halal = false, bool hours = false}) =>
      setState(() {
        _shops = [
          for (final s in _shops ?? const <ShopGap>[])
            if (s.id != shop.id)
              s
            else if (s.without(halal: halal, hours: hours) case final left
                when left.halal || left.hours)
              left,
        ];
      });

  Future<void> _halal(ShopGap shop) async {
    final told = await tellHalal(context, ref, shop.id, shop.name);
    if (told?.mine != null && mounted) _done(shop, halal: true);
  }

  Future<void> _hours(ShopGap shop) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ShopHoursForm(placeId: shop.id, placeName: shop.name),
    );
    if (sent != true || !mounted) return;
    ref.invalidate(shopHoursProvider(shop.id));
    _done(shop, hours: true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final shops = _shops ?? const <ShopGap>[];
    final muted =
        theme.textTheme.bodySmall?.copyWith(color: context.mm.onCardMuted);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('gapsTitle'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _problem != null
              ? AppErrorState(
                  message: l.t(_problem!),
                  retryLabel: l.t('retry'),
                  retryKey: const Key('gaps-retry'),
                  onRetry: () => unawaited(_load()),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Text(l.t(shops.isEmpty ? 'gapsDone' : 'gapsIntro'),
                        key: const Key('gaps-note')),
                    const SizedBox(height: 12),
                    for (final shop in shops)
                      Card(
                        key: ValueKey('gap-${shop.id}'),
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: context.mm.border),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                shop.name,
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                [
                                  if (formatPlaceDistance(shop.metres / 1000)
                                      case final away?)
                                    away,
                                  if (shop.address case final address?)
                                    shopAddressText(l, address),
                                ].join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: muted,
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                children: [
                                  if (shop.halal)
                                    ActionChip(
                                      key: ValueKey('gap-halal-${shop.id}'),
                                      avatar: const Icon(Icons.add, size: 18),
                                      label: Text(l.t('gapsHalal')),
                                      onPressed: () => unawaited(_halal(shop)),
                                    ),
                                  if (shop.hours)
                                    ActionChip(
                                      key: ValueKey('gap-hours-${shop.id}'),
                                      avatar:
                                          const Icon(Icons.schedule, size: 18),
                                      label: Text(l.t('gapsHours')),
                                      onPressed: () => unawaited(_hours(shop)),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
