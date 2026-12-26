import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../app/localization/app_localizations.dart';
import '../../core/own_data/night_places.dart';
import '../add_shop/add_shop_screen.dart';
import '../explore/own_data/own_data_areas.dart';
import '../explore/own_data/own_data_map_providers.dart';
import '../explore/own_data/own_data_map_view.dart';
import '../explore/own_data/own_place_card.dart';
import '../shop_hours/shop_hours_panel.dart';

final nightPlacesRepositoryProvider =
    Provider.autoDispose<NightPlacesRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return NightPlacesRepository(ref.watch(ownDataSettingsProvider), client);
});

/// Kedai yang buka lepas tengah malam, terdekat dahulu. Kedai yang waktunya
/// belum diketahui tetap disenaraikan jika nama atau jenisnya menunjukkan ia
/// buka malam, dan dilabel sebagai belum diketahui.
class NightScreen extends ConsumerStatefulWidget {
  const NightScreen({super.key});
  @override
  ConsumerState<NightScreen> createState() => _NightScreenState();
}

class _NightScreenState extends ConsumerState<NightScreen> {
  static const _distances = [5, 10, 25, 50];
  OwnDataFocus? _origin;

  /// Pekan yang dipilih; null jika menggunakan lokasi pengguna.
  String? _area;
  int _radius = 10, _query = 0, _total = 0;
  bool _confirmed = false, _locating = false, _loading = false;
  bool _failed = false, _noLocation = false;
  List<NightPlace> _places = const [];

  @override
  void initState() {
    super.initState();
    unawaited(Future.microtask(_locate));
  }

  Future<void> _locate() async {
    if (!mounted || _locating) return;
    final token = ++_query;
    setState(() {
      _locating = true;
      _loading = false;
      _noLocation = false;
    });
    ({double latitude, double longitude})? at;
    try {
      at = await ref
          .read(ownDataLocationReaderProvider)()
          .timeout(const Duration(seconds: 20));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _locating = false);
    // Pengguna sudah memilih pekan semasa menunggu GPS.
    if (token != _query) return;
    if (at == null) {
      setState(() => _noLocation = true);
      if (_places.isEmpty) await _load();
      return;
    }
    _area = null;
    _origin = OwnDataFocus(at.latitude, at.longitude, 0);
    await _load();
  }

  Future<void> _pickArea() async {
    final area = await pickOwnDataArea(context);
    if (area == null || !mounted) return;
    _area = area.$1;
    _origin = OwnDataFocus(area.$2, area.$3, 0);
    _noLocation = false;
    await _load();
  }

  Future<void> _load({bool more = false}) async {
    final origin = _origin;
    if (origin == null || (more && _loading)) return;
    final token = ++_query;
    setState(() {
      _loading = true;
      _failed = false;
      if (!more) {
        _places = const [];
        _total = 0;
      }
    });
    try {
      final page = await ref.read(nightPlacesRepositoryProvider).near(
            origin.latitude,
            origin.longitude,
            radiusKm: _radius,
            offset: _places.length,
            confirmedOnly: _confirmed,
          );
      if (!mounted || token != _query) return;
      final seen = {for (final p in _places) p.place.canonicalId};
      setState(() {
        _places = [
          ..._places,
          ...page.places.where((p) => seen.add(p.place.canonicalId)),
        ];
        _total = page.places.isEmpty ? _places.length : page.total;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || token != _query) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _details(NightPlace p) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: OwnPlaceDetailContent(place: p.place),
        ),
      );

  Widget _evidence(AppLocalizations l, NightPlace p) {
    final theme = Theme.of(context);
    final known = p.evidence == NightEvidence.hours;
    final text = switch (p.evidence) {
      NightEvidence.hours => l.t('nightTonight').replaceAll(
            '{time}',
            shopDayText(
              context,
              p.days![nightDay(ref.read(shopHoursClockProvider)())],
            ),
          ),
      NightEvidence.name => l.t('nightByName'),
      NightEvidence.type => l.t('nightByType'),
    };
    final color =
        known ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(known ? Icons.schedule : Icons.help_outline,
              size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: known ? FontWeight.w700 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    String fill(String key) => l
        .t(key)
        .replaceAll('{n}', '$_total')
        .replaceAll('{km}', '$_radius')
        .replaceAll('{area}', _area ?? l.t('ownMapLocation').toLowerCase());
    final ready = ref.watch(ownDataSettingsProvider).configured;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('nightTitle'))),
      body: !ready
          ? Center(child: Text(l.t('ownMapUnavailable')))
          : CustomScrollView(
              key: const Key('night-list'),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l.t('nightIntro')),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            ChoiceChip(
                              key: const Key('night-here'),
                              avatar: const Icon(Icons.my_location, size: 18),
                              showCheckmark: false,
                              label: Text(l.t('ownMapLocation')),
                              selected: _origin != null && _area == null,
                              onSelected: (_) => unawaited(_locate()),
                            ),
                            ChoiceChip(
                              key: const Key('night-area'),
                              avatar: const Icon(Icons.place_outlined, size: 18),
                              showCheckmark: false,
                              label: Text(_area ?? l.t('nightPickArea')),
                              selected: _area != null,
                              onSelected: (_) => unawaited(_pickArea()),
                            ),
                            FilterChip(
                              key: const Key('night-confirmed'),
                              label: Text(l.t('nightKnownOnly')),
                              selected: _confirmed,
                              onSelected: (value) {
                                _confirmed = value;
                                setState(() {});
                                unawaited(_load());
                              },
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final km in _distances)
                              ChoiceChip(
                                key: ValueKey('night-radius-$km'),
                                label: Text('$km km'),
                                selected: _radius == km,
                                onSelected: (_) {
                                  setState(() => _radius = km);
                                  unawaited(_load());
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_locating || _loading)
                          const LinearProgressIndicator(
                            key: Key('night-loading'),
                          ),
                        if (_noLocation)
                          Text(
                            l.t('nightNoLocation'),
                            key: const Key('night-no-location'),
                          )
                        else if (_origin != null && !_loading && !_failed)
                          Text(
                            fill(_places.isEmpty ? 'nightEmpty' : 'nightCount'),
                            key: const Key('night-count'),
                            style: theme.textTheme.titleMedium,
                          ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.separated(
                    itemCount: _places.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => OwnPlaceCard(
                      key: ValueKey(
                          'night-place-${_places[i].place.canonicalId}'),
                      place: _places[i].place,
                      origin: _origin,
                      note: _evidence(l, _places[i]),
                      onTap: () => _details(_places[i]),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_failed) ...[
                          Text(l.t('ownMapUnavailable')),
                          TextButton(
                            key: const Key('night-retry'),
                            onPressed: () =>
                                unawaited(_load(more: _places.isNotEmpty)),
                            child: Text(l.t('ownMapRetry')),
                          ),
                        ] else if (_places.length < _total)
                          OutlinedButton(
                            key: const Key('night-more'),
                            onPressed: _loading
                                ? null
                                : () => unawaited(_load(more: true)),
                            child: Text(l.t('ownMapMore')),
                          ),
                        TextButton.icon(
                          key: const Key('night-add'),
                          onPressed: () => unawaited(
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AddShopScreen(),
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.add_business_outlined),
                          label: Text(l.t('addShopNight')),
                        ),
                        if (_places.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(l.t('nightHelp'),
                              style: theme.textTheme.bodySmall),
                          Text(
                            'Overture Maps',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
