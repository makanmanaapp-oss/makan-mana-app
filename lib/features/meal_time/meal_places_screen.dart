import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/own_data/meal_places.dart';
import '../../core/own_data/own_data_place.dart';
import '../../core/widgets/app_states.dart';
import '../add_shop/add_shop_screen.dart';
import '../explore/own_data/own_data_areas.dart';
import '../explore/own_data/own_data_map_providers.dart';
import '../explore/own_data/own_data_map_view.dart';
import '../explore/own_data/own_place_card.dart';
import '../explore/own_data/shop_data_credit.dart';
import '../shop_hours/shop_hours_panel.dart';

final mealPlacesRepositoryProvider =
    Provider.autoDispose<MealPlacesRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return MealPlacesRepository(ref.watch(ownDataSettingsProvider), client);
});

/// Kedai yang buka untuk [meal], terdekat dahulu. Kedai yang waktunya belum
/// diketahui tetap disenaraikan jika nama atau jenisnya menunjukkan ia buka
/// ketika itu, dan dilabel sebagai belum diketahui.
class MealPlacesScreen extends ConsumerStatefulWidget {
  const MealPlacesScreen({super.key, required this.meal});
  final MealTime meal;
  @override
  ConsumerState<MealPlacesScreen> createState() => _MealPlacesScreenState();
}

class _MealPlacesScreenState extends ConsumerState<MealPlacesScreen> {
  static const _distances = [5, 10, 25, 50];
  OwnDataFocus? _origin;

  /// Pekan yang dipilih; null jika menggunakan lokasi pengguna.
  String? _area;
  int _radius = 10, _query = 0, _total = 0;
  bool _confirmed = false, _locating = false, _loading = false;
  bool _failed = false, _noLocation = false;
  List<MealPlace> _places = const [];

  /// Awalan teks bagi waktu ini, contohnya 'breakfastTitle'.
  String get _meal => widget.meal.name;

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
    final at = _origin;
    final area = await pickOwnDataArea(context,
        near: at == null ? null : (at.latitude, at.longitude));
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
      final page = await ref.read(mealPlacesRepositoryProvider).near(
            widget.meal,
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

  void _details(MealPlace p) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: OwnPlaceDetailContent(place: p.place),
        ),
      );

  Widget _evidence(AppLocalizations l, MealPlace p) {
    final theme = Theme.of(context);
    final known = p.evidence == MealEvidence.hours;
    // Hari ini di Malaysia (0 = Isnin).
    final today = ref
            .read(shopHoursClockProvider)()
            .toUtc()
            .add(const Duration(hours: 8))
            .weekday -
        1;
    final text = switch (p.evidence) {
      MealEvidence.hours => l
          .t(widget.meal == MealTime.night
              ? 'nightTonight'
              : p.day == today
                  ? 'mealToday'
                  : 'mealTomorrow')
          .replaceAll('{time}', shopDayText(context, p.days![p.day]))
          // "9:30 PTG" kekal sebaris.
          .replaceAll(RegExp(' (?=(AM|PM|PG|PTG)\\b)'), '\u00A0'),
      MealEvidence.name => l.t('${_meal}ByName'),
      MealEvidence.type => l.t('${_meal}ByType'),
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
    // Pegang sambungan selagi halaman terbuka. Tanpa pendengar, ia ditutup
    // pada bingkai seterusnya, sebelum pelayan sempat menjawab.
    ref.watch(mealPlacesRepositoryProvider);
    final ready = ref.watch(ownDataSettingsProvider).configured;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('${_meal}Title'))),
      body: !ready
          ? AppEmptyState(
              face: MoodFace.lost, title: l.t('ownMapUnavailable'))
          : CustomScrollView(
              key: const Key('meal-list'),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l.t('${_meal}Intro')),
                        const SizedBox(height: 12),
                        _ChipStrip(
                          children: [
                            ChoiceChip(
                              key: const Key('meal-here'),
                              avatar: const Icon(Icons.my_location, size: 18),
                              showCheckmark: false,
                              label: Text(l.t('ownMapLocation')),
                              selected: _origin != null && _area == null,
                              onSelected: (_) => unawaited(_locate()),
                            ),
                            ChoiceChip(
                              key: const Key('meal-area'),
                              avatar:
                                  const Icon(Icons.place_outlined, size: 18),
                              showCheckmark: false,
                              label: Text(_area ?? l.t('mealPickArea')),
                              selected: _area != null,
                              onSelected: (_) => unawaited(_pickArea()),
                            ),
                            FilterChip(
                              key: const Key('meal-confirmed'),
                              label: Text(l.t('mealKnownOnly')),
                              selected: _confirmed,
                              onSelected: (value) {
                                _confirmed = value;
                                setState(() {});
                                unawaited(_load());
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        _ChipStrip(
                          children: [
                            for (final km in _distances)
                              ChoiceChip(
                                key: ValueKey('meal-radius-$km'),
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
                            key: Key('meal-loading'),
                          ),
                        if (_noLocation)
                          Text(
                            l.t('mealNoLocation'),
                            key: const Key('meal-no-location'),
                          )
                        else if (_origin != null && !_loading && !_failed)
                          Text(
                            fill(_places.isEmpty ? 'mealEmpty' : 'mealCount'),
                            key: const Key('meal-count'),
                            style: theme.textTheme.titleMedium,
                          ),
                        // Diterangkan sekali di sini, bukan pada setiap kad.
                        if (_places.any((p) => p.evidence != MealEvidence.hours))
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              l.t('${_meal}MapNote'),
                              key: const Key('meal-guess-note'),
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: context.mm.onCardMuted),
                            ),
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
                          'meal-place-${_places[i].place.canonicalId}'),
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
                        if (_failed)
                          AppErrorState(
                            message: l.t('ownMapUnavailable'),
                            retryLabel: l.t('ownMapRetry'),
                            retryKey: const Key('meal-retry'),
                            compact: _places.isNotEmpty,
                            onRetry: () =>
                                unawaited(_load(more: _places.isNotEmpty)),
                          )
                        else if (_places.length < _total)
                          OutlinedButton(
                            key: const Key('meal-more'),
                            onPressed: _loading
                                ? null
                                : () => unawaited(_load(more: true)),
                            child: Text(l.t('ownMapMore')),
                          ),
                        TextButton.icon(
                          key: const Key('meal-add'),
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
                          Text(l.t('mealHelp'),
                              style: theme.textTheme.bodySmall),
                          const ShopDataCredit(),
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

/// Satu baris cip yang boleh ditatal ke sisi, bukan melipat ke baris baharu.
class _ChipStrip extends StatelessWidget {
  const _ChipStrip({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              child,
            ],
          ],
        ),
      );
}
