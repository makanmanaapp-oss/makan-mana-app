import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/localization/app_localizations.dart';
import '../../../core/own_data/own_data_place.dart';
import '../../../core/providers.dart';
import '../../../core/utils/place_display_format.dart';
import '../../add_shop/add_shop_screen.dart';
import '../../add_shop/shop_pin_map.dart' show ShopPinMap;
import '../../saved_places/saved_places_screen.dart';
import 'own_data_areas.dart';
import 'own_data_map_providers.dart';
import 'own_data_map_controller.dart';
import 'own_data_map_view.dart';
import 'own_place_card.dart';

class OwnDataExploreScreen extends ConsumerStatefulWidget {
  const OwnDataExploreScreen({super.key});
  @override
  ConsumerState<OwnDataExploreScreen> createState() =>
      _OwnDataExploreScreenState();
}

class _OwnDataExploreScreenState extends ConsumerState<OwnDataExploreScreen> {
  bool _ready = false,
      _mapFailed = false,
      _gpsBusy = false,
      _locationFailed = false,
      _expanded = false;
  int _nonce = 0, _gps = 0, _moves = 0;
  OwnDataFocus? _focus, _origin;
  final _term = TextEditingController();
  VoidCallback? _cancelLocation;
  Future<void> _locate() async {
    if (_gpsBusy) return;
    final token = ++_gps, uid = ref.read(currentUidProvider);
    setState(() {
      _gpsBusy = true;
      _locationFailed = false;
    });
    try {
      final result = Completer<({double latitude, double longitude})?>();
      final timer = Timer(const Duration(seconds: 20), () {
        if (!result.isCompleted) result.complete(null);
      });
      _cancelLocation = () {
        timer.cancel();
        if (!result.isCompleted) result.complete(null);
      };
      ref.read(ownDataLocationReaderProvider)().then(
        (value) {
          timer.cancel();
          if (!result.isCompleted) result.complete(value);
        },
        onError: (Object error, StackTrace stack) {
          timer.cancel();
          if (!result.isCompleted) result.completeError(error, stack);
        },
      );
      final p = await result.future;
      if (!mounted || token != _gps || uid != ref.read(currentUidProvider)) {
        return;
      }
      final lat = p?.latitude, lng = p?.longitude;
      if (lat == null ||
          lng == null ||
          !lat.isFinite ||
          !lng.isFinite ||
          lat.abs() > 90 ||
          lng.abs() > 180 ||
          (lat == 0 && lng == 0)) {
        setState(() => _locationFailed = true);
      } else {
        _goTo(lat, lng);
        setState(() => _origin = _focus);
      }
    } catch (_) {
      if (mounted && token == _gps) setState(() => _locationFailed = true);
    } finally {
      _cancelLocation?.call();
      _cancelLocation = null;
      if (mounted && token == _gps) setState(() => _gpsBusy = false);
    }
  }

  /// Moves the map (or the list area when the map failed); never searches.
  void _goTo(double lat, double lng) {
    setState(() => _focus = OwnDataFocus(lat, lng, ++_moves));
    if (!_mapFailed) return;
    ref.read(ownDataMapControllerProvider.notifier).viewportChanged(
          OwnDataBounds(
            (lat - .05).clamp(-90.0, 90.0).toDouble(),
            (lat + .05).clamp(-90.0, 90.0).toDouble(),
            (lng - .05).clamp(-180.0, 180.0).toDouble(),
            (lng + .05).clamp(-180.0, 180.0).toDouble(),
          ),
        );
  }

  /// Bermula di tempat yang sedang dilihat jika peta sudah cukup dekat.
  void _addShop() {
    final b = ref.read(ownDataMapControllerProvider).viewport;
    final close = !_mapFailed &&
        b != null &&
        b.valid &&
        b.north - b.south <= ShopPinMap.tightest * 2;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AddShopScreen(
            start: close
                ? (
                    latitude: (b.north + b.south) / 2,
                    longitude: (b.east + b.west) / 2,
                  )
                : null,
          ),
        ),
      ),
    );
  }

  Future<void> _tapped(List<String> ids) async {
    if (ids.length == 1) return _details(ids.single);
    final places = nearestFirst(
      ref
          .read(ownDataMapControllerProvider)
          .places
          .where((p) => ids.contains(p.canonicalId))
          .toList(),
      _origin,
    );
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * .7,
          ),
          child: ListView.separated(
            key: const Key('own-data-choose'),
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: places.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => OwnPlaceCard(
              key: ValueKey('own-choose-${places[i].canonicalId}'),
              place: places[i],
              origin: _origin,
              onTap: () => Navigator.of(sheet).pop(places[i].canonicalId),
            ),
          ),
        ),
      ),
    );
    if (chosen != null && mounted) _details(chosen);
  }

  void _details(String id) {
    unawaited(ref.read(ownDataMapControllerProvider.notifier).select(id));
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _OwnDataDetails(canonicalId: id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (!ref.watch(ownDataSettingsProvider).configured) {
      return SafeArea(child: Center(child: Text(l.t('ownMapNotReady'))));
    }
    final state = ref.watch(ownDataMapControllerProvider),
        c = ref.read(ownDataMapControllerProvider.notifier);
    final mapBuilder = ref.watch(ownDataMapBuilderProvider);
    final places = nearestFirst(state.places, _origin);
    final knownArea = state.viewport?.searchable ?? false;
    final useDefaultArea = _mapFailed && !knownArea;
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
          key: const PageStorageKey('own-data-explore'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.t('ownMapTitle'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      key: const Key('own-data-saved'),
                      tooltip: l.t('savedOpen'),
                      icon: const Icon(Icons.bookmarks_outlined),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SavedPlacesScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: _expanded
                    ? (constraints.maxHeight - 76).clamp(180.0, 2000.0)
                    : (constraints.maxHeight * .45).clamp(180.0, 340.0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    KeyedSubtree(
                      key: ValueKey(_nonce),
                      child: mapBuilder(
                        context,
                        OwnDataMapView(
                          places: state.places,
                          selectedId: state.selectedId,
                          focus: _focus,
                          onViewport: (bounds) {
                            if (!_mapFailed) c.viewportChanged(bounds);
                          },
                          onSelect: _tapped,
                          onStatus: ({required ready, required failed}) {
                            if (mounted &&
                                (ready != _ready || failed != _mapFailed)) {
                              setState(() {
                                _ready = ready;
                                _mapFailed = failed;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                    if (!_ready && !_mapFailed)
                      IgnorePointer(
                        child: Center(
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              child: Text(l.t('ownMapMapLoading')),
                            ),
                          ),
                        ),
                      ),
                    if (_ready && !_mapFailed)
                      Positioned(
                        top: 12,
                        left:
                            12, // Kanan atas ialah atribusi peta; jangan ditindih.
                        child: IconButton.filledTonal(
                          key: const Key('own-data-expand'),
                          tooltip: l.t(
                            _expanded ? 'ownMapCollapse' : 'ownMapExpand',
                          ),
                          icon: Icon(
                            _expanded ? Icons.view_list : Icons.fullscreen,
                          ),
                          onPressed: () =>
                              setState(() => _expanded = !_expanded),
                        ),
                      ),
                    if (_expanded && !_mapFailed)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 40, // Ruang untuk butang kredit enjin peta.
                        child: _MapCarousel(
                          state: state,
                          places: places,
                          origin: _origin,
                          onOpen: _details,
                          onSearch: !state.loading &&
                                  knownArea &&
                                  state.filters.validTerm
                              ? () => unawaited(c.searchAll())
                              : null,
                        ),
                      ),
                    if (_mapFailed)
                      ColoredBox(
                        color: Theme.of(context).colorScheme.surface,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(l.t('ownMapNotReady')),
                              TextButton(
                                onPressed: () {
                                  c.clearSession(preserveFilters: true);
                                  setState(() {
                                    _nonce++;
                                    _ready = false;
                                    _mapFailed = false;
                                  });
                                },
                                child: Text(l.t('ownMapRetry')),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (!_expanded || _mapFailed) ...[
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l.t('ownMapLegend'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      TextField(
                        key: const Key('own-data-term'),
                        controller: _term,
                        maxLength: OwnDataAreaFilters.maxTermLength,
                        decoration: InputDecoration(
                          labelText: l.t('ownMapSearchTerm'),
                          counterText: '',
                          errorText: state.filters.validTerm
                              ? null
                              : l.t('ownMapTermTooLong'),
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (value) => c.filtersChanged(
                          state.filters.copyWith(term: value.trim()),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          DropdownButton<OwnDataPriceRange>(
                            key: const Key('own-data-price-filter'),
                            isExpanded: true,
                            value: state.filters.priceRange,
                            hint: Text(
                              l.t('ownMapAllPrices'),
                              overflow: TextOverflow.ellipsis,
                            ),
                            items: [
                              DropdownMenuItem<OwnDataPriceRange>(
                                child: Text(
                                  l.t('ownMapAllPrices'),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              for (final price in OwnDataPriceRange.values)
                                DropdownMenuItem(
                                  value: price,
                                  child: Text(
                                    l.t(priceCategoryKey(price.index + 1)!),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (value) => c.filtersChanged(
                              state.filters.copyWith(priceRange: () => value),
                            ),
                          ),
                          FilterChip(
                            key: const Key('own-data-halal-filter'),
                            label: Text(l.t('ownMapVerifiedHalal')),
                            selected: state.filters.verifiedHalal,
                            onSelected: (value) => c.filtersChanged(
                              state.filters.copyWith(verifiedHalal: value),
                            ),
                          ),
                          for (final meal in MealTime.values)
                            FilterChip(
                              key: Key('own-data-${meal.name}-filter'),
                              label: Text(l.t('${meal.name}Title')),
                              selected: state.filters.meal == meal,
                              onSelected: (value) => c.filtersChanged(
                                state.filters
                                    .copyWith(meal: () => value ? meal : null),
                              ),
                            ),
                        ],
                      ),
                      if (state.filters.meal case final meal?)
                        Text(
                          l.t('${meal.name}MapNote'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            key: const Key('own-data-search'),
                            onPressed: (!_ready && !_mapFailed) ||
                                    !state.filters.validTerm ||
                                    state.loading ||
                                    (!knownArea && !useDefaultArea)
                                ? null
                                : () {
                                    FocusScope.of(context).unfocus();
                                    if (useDefaultArea) {
                                      c.viewportChanged(ownDataDefaultArea);
                                    }
                                    unawaited(c.searchAll());
                                  },
                            icon: const Icon(Icons.search),
                            label: Text(l.t(useDefaultArea ||
                                    (_mapFailed &&
                                        state.viewport == ownDataDefaultArea)
                                ? 'ownMapSearchDefaultArea'
                                : 'ownMapSearch')),
                          ),
                          OutlinedButton.icon(
                            key: const Key('own-data-locate'),
                            onPressed:
                                _gpsBusy ? null : () => unawaited(_locate()),
                            icon: const Icon(Icons.my_location),
                            label: Text(l.t('ownMapLocation')),
                          ),
                          OutlinedButton.icon(
                            key: const Key('own-data-add'),
                            onPressed: _addShop,
                            icon: const Icon(Icons.add_business_outlined),
                            label: Text(l.t('addShopTitle')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(
                                key: const Key('own-data-area-all'),
                                avatar:
                                    const Icon(Icons.place_outlined, size: 18),
                                label: Text(l.t('mealPickArea')),
                                onPressed: () async {
                                  final b = state.viewport;
                                  final area = await pickOwnDataArea(
                                    context,
                                    near: b != null && b.valid
                                        ? (
                                            (b.north + b.south) / 2,
                                            (b.east + b.west) / 2,
                                          )
                                        : null,
                                  );
                                  if (area != null && mounted) {
                                    _goTo(area.$2, area.$3);
                                  }
                                },
                              ),
                            ),
                            for (final (name, lat, lng) in ownDataAreas)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ActionChip(
                                  key: ValueKey('own-data-area-$name'),
                                  label: Text(name),
                                  onPressed: () => _goTo(lat, lng),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_mapFailed) Text(l.t('ownMapListMode')),
                      if (_locationFailed) Text(l.t('ownMapLocationError')),
                      if (state.loading) ...[
                        const LinearProgressIndicator(),
                        Text(l.t('ownMapLoading')),
                      ] else if (state.problem != null)
                        Text(
                          l.t(
                            state.problem == OwnDataProblem.areaTooLarge &&
                                    !_mapFailed
                                ? 'ownMapZoom'
                                : 'ownMapUnavailable',
                          ),
                        )
                      else if (!state.searched && !_mapFailed)
                        Text(l.t('ownMapHint'))
                      else if (state.searched && state.places.isEmpty)
                        Text(
                          l.t(
                            state.filters.active
                                ? 'ownMapNoMatches'
                                : 'ownMapEmpty',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.separated(
                  itemCount: places.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final p = places[index];
                    return OwnPlaceCard(
                      key: ValueKey('own-place-${p.canonicalId}'),
                      place: p,
                      selected: state.selectedId == p.canonicalId,
                      origin: _origin,
                      onTap: () => _details(p.canonicalId),
                    );
                  },
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state.cursor != null && !state.capped)
                        OutlinedButton(
                          onPressed: state.loading
                              ? null
                              : () => unawaited(c.search(more: true)),
                          child: Text(l.t('ownMapMore')),
                        ),
                      if (state.capped) Text(l.t('ownMapZoom')),
                      const _MapCredit(),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _gps++;
    _cancelLocation?.call();
    _term.dispose();
    super.dispose();
  }
}

/// Kredit peta wajib; dipaparkan dalam kedua-dua mod peta.
class _MapCredit extends StatelessWidget {
  const _MapCredit();

  @override
  Widget build(BuildContext context) => TextButton(
        key: const Key('own-data-map-credit'),
        onPressed: () => unawaited(
          launchUrl(Uri.parse('https://openfreemap.org/quick_start/')),
        ),
        child: const Text(
          '© OpenStreetMap · OpenMapTiles · OpenFreeMap · Overture Maps',
          textAlign: TextAlign.center,
        ),
      );
}

/// Kad kedai yang boleh dileret di atas peta besar.
class _MapCarousel extends StatelessWidget {
  const _MapCarousel({
    required this.state,
    required this.places,
    required this.onOpen,
    required this.onSearch,
    this.origin,
  });

  final OwnDataMapState state;
  final List<OwnDataPlace> places;
  final OwnDataFocus? origin;
  final void Function(String) onOpen;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final message = state.loading
        ? 'ownMapLoading'
        : state.problem != null
            ? 'ownMapUnavailable'
            : state.searched && state.places.isEmpty
                ? (state.filters.active ? 'ownMapNoMatches' : 'ownMapEmpty')
                : state.capped
                    ? 'ownMapZoom'
                    : null;
    final width = (MediaQuery.sizeOf(context).width * .82).clamp(240.0, 380.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.icon(
          key: const Key('own-data-search-expanded'),
          onPressed: onSearch,
          icon: const Icon(Icons.search),
          label: Text(l.t('ownMapSearch')),
        ),
        if (message != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(l.t(message)),
            ),
          ),
        if (places.isNotEmpty) ...[
          const SizedBox(height: 8),
          // Tinggi ikut kandungan, jadi teks besar tidak pernah terpotong.
          SingleChildScrollView(
            key: const Key('own-data-carousel'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final p in places.take(50))
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: SizedBox(
                      width: width,
                      child: OwnPlaceCard(
                        key: ValueKey('own-carousel-${p.canonicalId}'),
                        place: p,
                        compact: true,
                        selected: state.selectedId == p.canonicalId,
                        origin: origin,
                        onTap: () => onOpen(p.canonicalId),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 6),
        Material(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .9),
          borderRadius: BorderRadius.circular(20),
          child: const _MapCredit(),
        ),
      ],
    );
  }
}

class _OwnDataDetails extends ConsumerWidget {
  const _OwnDataDetails({required this.canonicalId});
  final String canonicalId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context),
        s = ref.watch(ownDataMapControllerProvider);
    final p = s.selectedId == canonicalId ? s.detail : null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.t('ownMapDetail'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (s.selectedId == canonicalId && s.detailLoading)
              const LinearProgressIndicator()
            else if (p == null) ...[
              Text(
                l.t(
                  s.selectedId == canonicalId && s.detailWithdrawn
                      ? 'ownMapWithdrawn'
                      : 'ownMapUnavailable',
                ),
              ),
              TextButton(
                onPressed: () => unawaited(
                  ref
                      .read(ownDataMapControllerProvider.notifier)
                      .select(canonicalId),
                ),
                child: Text(l.t('ownMapRetry')),
              ),
            ] else ...[
              OwnPlaceDetailContent(place: p),
            ],
          ],
        ),
      ),
    );
  }
}
