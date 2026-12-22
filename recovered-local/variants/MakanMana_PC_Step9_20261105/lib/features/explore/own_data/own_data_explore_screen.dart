import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/localization/app_localizations.dart';
import '../../../core/own_data/own_data_place.dart';
import '../../../core/providers.dart';
import 'own_data_map_providers.dart';
import 'own_data_map_view.dart';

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
      _locationFailed = false;
  int _nonce = 0, _gps = 0;
  OwnDataFocus? _focus;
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
      ref.read(ownDataLocationReaderProvider)().then((value) {
        timer.cancel();
        if (!result.isCompleted) result.complete(value);
      }, onError: (Object error, StackTrace stack) {
        timer.cancel();
        if (!result.isCompleted) result.completeError(error, stack);
      });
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
        setState(() => _focus = OwnDataFocus(lat, lng, token));
      }
    } catch (_) {
      if (mounted && token == _gps) setState(() => _locationFailed = true);
    } finally {
      _cancelLocation?.call();
      _cancelLocation = null;
      if (mounted && token == _gps) setState(() => _gpsBusy = false);
    }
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
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
          key: const PageStorageKey('own-data-explore'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              sliver: SliverToBoxAdapter(
                child: Text(
                  l.t('ownMapTitle'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: (constraints.maxHeight * .45).clamp(180.0, 340.0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    KeyedSubtree(
                      key: ValueKey(_nonce),
                      child: mapBuilder(
                        context,
                        OwnDataMapView(
                          places: state.places,
                          focus: _focus,
                          onViewport: c.viewportChanged,
                          onSelect: _details,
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
                                  c.clearSession();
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
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          key: const Key('own-data-search'),
                          onPressed: !_ready ||
                                  state.loading ||
                                  state.viewport == null ||
                                  !state.viewport!.searchable
                              ? null
                              : () => unawaited(c.search()),
                          icon: const Icon(Icons.search),
                          label: Text(l.t('ownMapSearch')),
                        ),
                        OutlinedButton.icon(
                          key: const Key('own-data-locate'),
                          onPressed:
                              _gpsBusy ? null : () => unawaited(_locate()),
                          icon: const Icon(Icons.my_location),
                          label: Text(l.t('ownMapLocation')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_locationFailed) Text(l.t('ownMapLocationError')),
                    if (state.loading) ...[
                      const LinearProgressIndicator(),
                      Text(l.t('ownMapLoading')),
                    ] else if (state.problem != null)
                      Text(
                        l.t(
                          state.problem == OwnDataProblem.areaTooLarge
                              ? 'ownMapZoom'
                              : 'ownMapUnavailable',
                        ),
                      )
                    else if (!state.searched)
                      Text(l.t('ownMapHint'))
                    else if (state.places.isEmpty)
                      Text(l.t('ownMapEmpty')),
                  ],
                ),
              ),
            ),
            SliverList.builder(
              itemCount: state.places.length,
              itemBuilder: (context, index) {
                final p = state.places[index];
                return ListTile(
                  key: ValueKey('own-place-${p.canonicalId}'),
                  leading: const Icon(Icons.place_outlined),
                  title: Text(p.name),
                  subtitle: Text(
                    [
                      if (p.branch != null) p.branch!,
                      if (p.address != null) p.address!,
                      if (p.businessStatus == 'temporarily_closed')
                        l.t('ownMapClosed'),
                    ].join('\n'),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _details(p.canonicalId),
                );
              },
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
                    TextButton(
                      onPressed: () => unawaited(
                        launchUrl(
                          Uri.parse(
                            'https://openfreemap.org/quick_start/',
                          ),
                        ),
                      ),
                      child: const Text(
                        '© OpenStreetMap · OpenMapTiles · OpenFreeMap',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _gps++;
    _cancelLocation?.call();
    super.dispose();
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
              Text(p.name, style: Theme.of(context).textTheme.headlineSmall),
              if (p.branch != null) Text(p.branch!),
              if (p.address != null) Text(p.address!),
              if (p.category != null) Text(p.category!),
              if (p.businessStatus == 'temporarily_closed')
                Text(l.t('ownMapClosed')),
              const SizedBox(height: 12),
              Text(l.t('ownMapHours')),
            ],
          ],
        ),
      ),
    );
  }
}
