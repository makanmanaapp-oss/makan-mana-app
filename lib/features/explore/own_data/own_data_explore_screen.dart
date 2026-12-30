import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/localization/app_localizations.dart';
import '../../../core/own_data/own_data_place.dart';
import '../../../core/providers.dart';
import '../../../core/utils/place_display_format.dart';
import '../../../core/utils/shop_picture.dart';
import '../../add_shop/add_shop_screen.dart';
import '../../add_shop/shop_pin_map.dart' show ShopPinMap;
import '../../saved_places/saved_places_screen.dart';
import 'own_data_areas.dart';
import 'own_data_map_providers.dart';
import 'own_data_map_controller.dart';
import 'own_data_map_view.dart';
import 'own_place_card.dart';

/// Jenis yang boleh dipilih dengan gambar: kunci nama, istilah carian (nama jenis
/// dalam data) dan gambarnya.
const exploreTypes = <(String, String, ShopPicture)>[
  ('Melayu', 'Masakan Malaysia', ShopPicture.melayu),
  ('Mamak', 'Mamak', ShopPicture.mamak),
  ('Thai', 'Thai', ShopPicture.thai),
  ('Burger', 'Burger', ShopPicture.segera),
  ('Ayam', 'Ayam', ShopPicture.ayam),
  ('Cina', 'Cina', ShopPicture.cina),
  ('India', 'India', ShopPicture.india),
  ('Laut', 'Makanan laut', ShopPicture.laut),
  ('Gerai', 'Gerai', ShopPicture.gerai),
  ('Kafe', 'Kafe', ShopPicture.kafe),
  ('Kopi', 'Kopi', ShopPicture.kopi),
  ('Bakeri', 'Bakeri', ShopPicture.bakeri),
  ('Pizza', 'Pizza', ShopPicture.barat),
  ('Barat', 'Barat', ShopPicture.barat),
  ('Jepun', 'Jepun', ShopPicture.jepun),
  ('Korea', 'Korea', ShopPicture.jepun),
  ('Arab', 'Arab', ShopPicture.arab),
  ('Manis', 'Pencuci mulut', ShopPicture.manis),
  ('TehSusu', 'Teh susu', ShopPicture.minuman),
];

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
      _expanded = false,
      // Kedai muncul sendiri di kawasan pertama dan kawasan yang dipilih.
      // Menggerakkan peta dengan jari tidak mencari; butang di peta yang mencari.
      _searchOnArrival = true;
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

  void _arrived(OwnDataBounds b) {
    if (_mapFailed) return;
    final c = ref.read(ownDataMapControllerProvider.notifier), to = _focus;
    c.viewportChanged(b);
    if (!_searchOnArrival ||
        !b.searchable ||
        (to != null &&
            (to.latitude < b.south ||
                to.latitude > b.north ||
                to.longitude < b.west ||
                to.longitude > b.east))) {
      return; // Belum sampai.
    }
    _searchOnArrival = false;
    if (ref.read(ownDataMapControllerProvider).filters.validTerm) {
      unawaited(c.searchAll());
    }
  }

  void _search() {
    FocusScope.of(context).unfocus();
    final c = ref.read(ownDataMapControllerProvider.notifier),
        state = ref.read(ownDataMapControllerProvider);
    if (!state.filters.validTerm || state.loading) return;
    if (!(state.viewport?.searchable ?? false)) {
      if (!_mapFailed) return;
      c.viewportChanged(ownDataDefaultArea);
    }
    unawaited(c.searchAll());
  }

  /// Penapis yang ditekan terus mencari; teks yang ditaip menunggu dihantar.
  void _filter(OwnDataAreaFilters filters) {
    ref.read(ownDataMapControllerProvider.notifier).filtersChanged(filters);
    if (ref.read(ownDataMapControllerProvider).viewport?.searchable ?? false) {
      _search();
    }
  }

  void _setTerm(String term) {
    _term.text = term;
    _filter(
      ref.read(ownDataMapControllerProvider).filters.copyWith(term: term),
    );
  }

  /// Moves the map (or the list area when the map failed) and searches there.
  void _goTo(double lat, double lng) {
    setState(() {
      _focus = OwnDataFocus(lat, lng, ++_moves);
      _searchOnArrival = !_mapFailed;
    });
    if (!_mapFailed) return;
    final c = ref.read(ownDataMapControllerProvider.notifier);
    c.viewportChanged(
      OwnDataBounds(
        (lat - .05).clamp(-90.0, 90.0).toDouble(),
        (lat + .05).clamp(-90.0, 90.0).toDouble(),
        (lng - .05).clamp(-180.0, 180.0).toDouble(),
        (lng + .05).clamp(-180.0, 180.0).toDouble(),
      ),
    );
    _search();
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
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    if (!ref.watch(ownDataSettingsProvider).configured) {
      return SafeArea(child: Center(child: Text(l.t('ownMapNotReady'))));
    }
    final state = ref.watch(ownDataMapControllerProvider),
        c = ref.read(ownDataMapControllerProvider.notifier);
    final mapBuilder = ref.watch(ownDataMapBuilderProvider);
    final view = state.viewport;
    // Tanpa lokasi pengguna, yang paling hampir dengan tengah peta dahulu.
    final places = nearestFirst(
      state.places,
      _origin ??
          (view == null || !view.valid
              ? null
              : OwnDataFocus(
                  (view.north + view.south) / 2,
                  (view.east + view.west) / 2,
                  0,
                )),
    );
    final knownArea = view?.searchable ?? false;
    final useDefaultArea = _mapFailed && !knownArea;
    final canSearch =
        !state.loading && state.filters.validTerm && (knownArea || _mapFailed);
    // Butang hanya apabila ada yang belum dicari di sini.
    final stale = !state.searched || state.problem != null;
    final searchLabel = l.t(
      useDefaultArea || (_mapFailed && view == ownDataDefaultArea)
          ? 'ownMapSearchDefaultArea'
          : 'ownMapSearch',
    );
    final browsing = !_expanded || _mapFailed;
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
          key: const PageStorageKey('own-data-explore'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.t('ownMapTitle'),
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      key: const Key('own-data-add'),
                      tooltip: l.t('addShopTitle'),
                      icon: const Icon(Icons.add_business_outlined),
                      onPressed: _addShop,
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
            if (browsing) ...[
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: TextField(
                    key: const Key('own-data-term'),
                    controller: _term,
                    maxLength: OwnDataAreaFilters.maxTermLength,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: l.t('ownMapSearchTerm'),
                      counterText: '',
                      isDense: true,
                      filled: true,
                      fillColor: theme.colorScheme.surfaceContainerHighest,
                      errorText: state.filters.validTerm
                          ? null
                          : l.t('ownMapTermTooLong'),
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: state.filters.term.isEmpty
                          ? null
                          : IconButton(
                              key: const Key('own-data-term-clear'),
                              tooltip: l.t('exploreClear'),
                              icon: const Icon(Icons.close),
                              onPressed: () => _setTerm(''),
                            ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (value) => c.filtersChanged(
                      state.filters.copyWith(term: value.trim()),
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.only(top: 12, bottom: 12),
                sliver: SliverToBoxAdapter(
                  child: _TypePictures(
                    selected: state.filters.term,
                    onPick: (term) =>
                        _setTerm(state.filters.term == term ? '' : term),
                  ),
                ),
              ),
            ],
            SliverToBoxAdapter(
              key: const ValueKey('own-data-map'),
              child: SizedBox(
                height: _expanded
                    ? (constraints.maxHeight - 76).clamp(180.0, 2000.0)
                    : (constraints.maxHeight * .34).clamp(180.0, 300.0),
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
                          onViewport: _arrived,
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
                          child: _MapNote(text: l.t('ownMapMapLoading')),
                        ),
                      ),
                    if (_ready && !_mapFailed)
                      Positioned(
                        top: 8,
                        left:
                            12, // Kanan atas ialah atribusi peta; jangan ditindih.
                        child: Column(
                          children: [
                            IconButton.filledTonal(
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
                            IconButton.filledTonal(
                              key: const Key('own-data-locate'),
                              tooltip: l.t('ownMapLocation'),
                              icon: _gpsBusy
                                  ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : const Icon(Icons.my_location),
                              onPressed:
                                  _gpsBusy ? null : () => unawaited(_locate()),
                            ),
                          ],
                        ),
                      ),
                    if (_ready && !_mapFailed && !_expanded)
                      Positioned(
                        left: 64,
                        right: 64,
                        bottom: 10,
                        child: Center(
                          child: state.loading
                              ? _MapNote(text: l.t('ownMapLoading'), busy: true)
                              : stale
                                  ? FilledButton.icon(
                                      key: const Key('own-data-search'),
                                      onPressed: canSearch ? _search : null,
                                      icon: const Icon(Icons.search, size: 20),
                                      label: Text(searchLabel),
                                    )
                                  : null,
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
                          showSearch: stale,
                          onSearch: canSearch ? _search : null,
                        ),
                      ),
                    if (_mapFailed)
                      ColoredBox(
                        color: theme.colorScheme.surface,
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
                                    _searchOnArrival = true;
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
            if (browsing) ...[
              SliverPadding(
                padding: const EdgeInsets.only(top: 12),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ChipRow(
                        children: [
                          ActionChip(
                            key: const Key('own-data-area-all'),
                            avatar: const Icon(Icons.place_outlined, size: 18),
                            label: Text(l.t('mealPickArea')),
                            onPressed: () async {
                              final area = await pickOwnDataArea(
                                context,
                                near: view != null && view.valid
                                    ? (
                                        (view.north + view.south) / 2,
                                        (view.east + view.west) / 2,
                                      )
                                    : null,
                              );
                              if (area != null && mounted) {
                                _goTo(area.$2, area.$3);
                              }
                            },
                          ),
                          for (final (name, lat, lng) in ownDataAreas)
                            ActionChip(
                              key: ValueKey('own-data-area-$name'),
                              label: Text(name),
                              onPressed: () => _goTo(lat, lng),
                            ),
                        ],
                      ),
                      _ChipRow(
                        children: [
                          for (final meal in MealTime.values)
                            FilterChip(
                              key: Key('own-data-${meal.name}-filter'),
                              label: Text(l.t('${meal.name}Title')),
                              selected: state.filters.meal == meal,
                              onSelected: (value) => _filter(
                                state.filters
                                    .copyWith(meal: () => value ? meal : null),
                              ),
                            ),
                          FilterChip(
                            key: const Key('own-data-halal-filter'),
                            label: Text(l.t('ownMapVerifiedHalal')),
                            selected: state.filters.verifiedHalal,
                            onSelected: (value) => _filter(
                              state.filters.copyWith(verifiedHalal: value),
                            ),
                          ),
                          for (final price in OwnDataPriceRange.values)
                            FilterChip(
                              key: Key('own-data-price-${price.name}'),
                              label: Text(
                                l.t(priceCategoryKey(price.index + 1)!),
                              ),
                              selected: state.filters.priceRange == price,
                              onSelected: (value) => _filter(
                                state.filters.copyWith(
                                  priceRange: () => value ? price : null,
                                ),
                              ),
                            ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_mapFailed) ...[
                              Text(l.t('ownMapListMode')),
                              const SizedBox(height: 8),
                              if (stale)
                                FilledButton.icon(
                                  key: const Key('own-data-search'),
                                  onPressed: canSearch ? _search : null,
                                  icon: const Icon(Icons.search),
                                  label: Text(searchLabel),
                                ),
                              OutlinedButton.icon(
                                key: const Key('own-data-locate'),
                                onPressed: _gpsBusy
                                    ? null
                                    : () => unawaited(_locate()),
                                icon: const Icon(Icons.my_location),
                                label: Text(l.t('ownMapLocation')),
                              ),
                            ],
                            if (_locationFailed)
                              Text(l.t('ownMapLocationError')),
                            if (state.loading && places.isEmpty) ...[
                              const LinearProgressIndicator(),
                              const SizedBox(height: 6),
                              Text(l.t('ownMapLoading')),
                            ] else if (state.problem != null)
                              Text(
                                l.t(
                                  state.problem ==
                                              OwnDataProblem.areaTooLarge &&
                                          !_mapFailed
                                      ? 'ownMapZoom'
                                      : 'ownMapUnavailable',
                                ),
                              )
                            else if (!state.searched) ...[
                              if (!_mapFailed) Text(l.t('ownMapHint')),
                            ] else if (places.isEmpty)
                              Text(
                                l.t(
                                  state.filters.active
                                      ? 'ownMapNoMatches'
                                      : 'ownMapEmpty',
                                ),
                              )
                            else ...[
                              Text(
                                l
                                    .t(
                                      state.capped || state.cursor != null
                                          ? 'exploreCountMore'
                                          : 'exploreCount',
                                    )
                                    .replaceAll('{n}', '${places.length}'),
                                key: const Key('own-data-count'),
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l.t('shopPictureNote'),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                            if (state.filters.meal case final meal?)
                              Text(
                                l.t('${meal.name}MapNote'),
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state.cursor != null &&
                          !state.capped &&
                          !state.loading)
                        OutlinedButton(
                          onPressed: () => unawaited(c.search(more: true)),
                          child: Text(l.t('ownMapMore')),
                        ),
                      if (state.searched && !state.loading)
                        TextButton.icon(
                          onPressed: _addShop,
                          icon: const Icon(Icons.add_business_outlined),
                          label: Text(l.t('addShopTitle')),
                        ),
                      Text(
                        l.t('ownMapLegend'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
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

/// Satu baris cip yang boleh dileret ke tepi.
class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final child in children)
              Padding(padding: const EdgeInsets.only(right: 8), child: child),
          ],
        ),
      );
}

class _MapNote extends StatelessWidget {
  const _MapNote({required this.text, this.busy = false});
  final String text;
  final bool busy;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy) ...[
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
              ],
              Flexible(child: Text(text)),
            ],
          ),
        ),
      );
}

/// Pilih jenis makanan dengan gambar; tekan sekali lagi untuk membuangnya.
class _TypePictures extends StatelessWidget {
  const _TypePictures({required this.selected, required this.onPick});
  final String selected;
  final void Function(String term) onPick;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final width = MediaQuery.textScalerOf(context).scale(76).clamp(76.0, 118.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            l.t('exploreTypes'),
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        SingleChildScrollView(
          key: const Key('own-data-types'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (name, term, picture) in exploreTypes)
                Semantics(
                  button: true,
                  selected: selected == term,
                  child: InkWell(
                    key: ValueKey('own-data-type-$name'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onPick(term),
                    child: SizedBox(
                      width: width,
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                width: 2.5,
                                color: selected == term
                                    ? theme.colorScheme.primary
                                    : Colors.transparent,
                              ),
                            ),
                            child: ClipOval(
                              child: ColoredBox(
                                color:
                                    theme.colorScheme.surfaceContainerHighest,
                                child: Image.asset(
                                  picture.asset,
                                  width: 58,
                                  height: 58,
                                  fit: BoxFit.cover,
                                  cacheWidth: (58 *
                                          4 /
                                          3 *
                                          MediaQuery.devicePixelRatioOf(
                                            context,
                                          ))
                                      .ceil(),
                                  excludeFromSemantics: true,
                                  errorBuilder: (_, __, ___) =>
                                      const SizedBox.square(
                                    dimension: 58,
                                    child: Icon(Icons.restaurant),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Text(
                              l.t('exploreType$name'),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: selected == term
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected == term
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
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
    required this.showSearch,
    this.origin,
  });

  final OwnDataMapState state;
  final List<OwnDataPlace> places;
  final OwnDataFocus? origin;
  final void Function(String) onOpen;
  final VoidCallback? onSearch;
  final bool showSearch;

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
        if (showSearch)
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
