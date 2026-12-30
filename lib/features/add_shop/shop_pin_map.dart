import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/own_data/own_data_place.dart';
import '../../core/own_data/shop_submission.dart';
import '../explore/own_data/own_data_map_providers.dart';
import '../explore/own_data/own_data_map_view.dart';
import '../explore/own_data/own_place_card.dart' show ownPlaceDistanceKm;

/// Peta kecil untuk menunjuk satu tempat, bersama kedai yang sudah ada.
///
/// Biasanya pin kekal di tengah dan peta yang digerakkan. Dengan [marked], pin
/// itu melekat pada peta untuk dilihat sahaja.
class ShopPinMap extends ConsumerStatefulWidget {
  const ShopPinMap({super.key, this.start, this.onChanged}) : marked = null;
  const ShopPinMap.show(OwnDataPlace this.marked, {super.key})
      : start = null,
        onChanged = null;

  /// Tempat mula; null bermaksud lokasi telefon.
  final ShopPin? start;
  final OwnDataPlace? marked;

  /// Null selagi tempatnya belum cukup tepat.
  final ValueChanged<ShopPin?>? onChanged;

  /// Peta yang lebih luas daripada ini terlalu jauh untuk menunjuk satu kedai
  /// (kira-kira 700 m dari atas ke bawah).
  static const tightest = .0065;

  @override
  ConsumerState<ShopPinMap> createState() => _ShopPinMapState();
}

class _ShopPinMapState extends ConsumerState<ShopPinMap> {
  OwnDataFocus? _focus;
  ShopPin? _pin;
  OwnDataBounds? _bounds;
  bool _ready = false, _failed = false, _locating = false, _noGps = false;
  int _moves = 0, _asked = 0, _nonce = 0;
  List<OwnDataPlace> _places = const [];

  @override
  void initState() {
    super.initState();
    final at = widget.marked == null
        ? widget.start
        : (
            latitude: widget.marked!.latitude,
            longitude: widget.marked!.longitude,
          );
    if (at != null) {
      _focus = OwnDataFocus(at.latitude, at.longitude, ++_moves, zoom: 17);
    } else {
      unawaited(Future.microtask(_locate));
    }
  }

  Future<void> _locate() async {
    if (!mounted || _locating) return;
    setState(() {
      _locating = true;
      _noGps = false;
    });
    ShopPin? at;
    try {
      at = await ref
          .read(ownDataLocationReaderProvider)()
          .timeout(const Duration(seconds: 20));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _locating = false;
      _noGps = at == null;
      if (at != null) {
        _focus = OwnDataFocus(at.latitude, at.longitude, ++_moves, zoom: 17);
      }
    });
    // Tanpa peta, lokasi telefon itulah pinnya.
    if (_failed && at != null) _set(at);
  }

  void _set(ShopPin? pin) {
    if (!mounted) return;
    setState(() => _pin = pin);
    widget.onChanged?.call(pin);
  }

  void _moved(OwnDataBounds b) {
    if (_failed || b == _bounds) return;
    _bounds = b;
    final tight = b.valid && b.north - b.south <= ShopPinMap.tightest;
    _set(tight
        ? (
            latitude: (b.north + b.south) / 2,
            longitude: (b.east + b.west) / 2,
          )
        : null);
    if (tight) unawaited(_load(b));
  }

  /// Senarai yang sama dikekalkan selagi kedainya sama, supaya peta tidak
  /// melukis semula pin setiap kali skrin dibina.
  List<OwnDataMark> _marks(OwnDataPlace? marked) {
    if (!identical(_places, _markedFrom.$1) || marked != _markedFrom.$2) {
      _markedFrom = (_places, marked);
      _drawn = [
        for (final p in [if (marked != null) marked, ..._places])
          OwnDataMark.place(p),
      ];
    }
    return _drawn;
  }

  List<OwnDataMark> _drawn = const [];
  (List<OwnDataPlace>?, OwnDataPlace?) _markedFrom = (null, null);

  /// Kedai sedia ada, supaya orang nampak kedainya sudah ada. Tidak wajib.
  Future<void> _load(OwnDataBounds b) async {
    final asked = ++_asked;
    try {
      final page =
          await ref.read(ownDataRepositoryProvider).area(b, limit: 100);
      if (mounted && asked == _asked) setState(() => _places = page.places);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    // Kekalkan klien sepanjang peta terbuka.
    ref.watch(ownDataRepositoryProvider);
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final marked = widget.marked;
    final from = switch (_pin) {
      final pin? => OwnDataFocus(pin.latitude, pin.longitude, 0),
      null => null,
    };
    final near = from == null || marked != null
        ? const <String>[]
        : [
            for (final p in [..._places]..sort((a, b) =>
                ownPlaceDistanceKm(from, a)
                    .compareTo(ownPlaceDistanceKm(from, b))))
              if (ownPlaceDistanceKm(from, p) <= .1) p.name,
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 280,
            child: _failed
                ? ColoredBox(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l.t('ownMapNotReady')),
                          TextButton(
                            onPressed: () => setState(() {
                              _nonce++;
                              _failed = _ready = false;
                              _bounds = null;
                            }),
                            child: Text(l.t('ownMapRetry')),
                          ),
                        ],
                      ),
                    ),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      // Petak lembut sementara peta dimuatkan.
                      ColoredBox(
                          color: context.mm.border.withValues(alpha: .45)),
                      KeyedSubtree(
                        key: ValueKey(_nonce),
                        child: ref.watch(ownDataMapBuilderProvider)(
                          context,
                          OwnDataMapView(
                            marks: _marks(marked),
                            selectedId: marked?.canonicalId,
                            focus: _focus,
                            onViewport: _moved,
                            onSelect: (_) {},
                            onStatus: ({required ready, required failed}) {
                              if (!mounted ||
                                  (ready == _ready && failed == _failed)) {
                                return;
                              }
                              setState(() {
                                _ready = ready;
                                _failed = failed;
                              });
                              if (failed) _set(null);
                            },
                          ),
                        ),
                      ),
                      if (marked == null)
                        // Hujung pin tepat di tengah peta.
                        IgnorePointer(
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 44),
                              child: Icon(
                                Icons.location_on,
                                key: const Key('add-shop-pin'),
                                size: 48,
                                color: _pin == null
                                    ? theme.disabledColor
                                    : theme.colorScheme.primary,
                                shadows: const [
                                  Shadow(blurRadius: 6, color: Colors.black38),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (!_ready)
                        const Align(
                          alignment: Alignment.topCenter,
                          child: LinearProgressIndicator(),
                        ),
                    ],
                  ),
          ),
        ),
        if (marked == null) ...[
          const SizedBox(height: 8),
          Text(
            l.t(_locating
                ? 'addShopLocating'
                : _failed && _pin != null
                    ? 'addShopPhonePoint'
                    : _noGps
                        ? 'ownMapLocationError'
                        : _pin == null
                            ? 'addShopZoom'
                            : 'addShopWhereHint'),
            key: const Key('add-shop-where'),
          ),
          if (near.isNotEmpty)
            Text(
              l.t('addShopNear').replaceAll('{names}', near.take(4).join(', ')),
              key: const Key('add-shop-near'),
              style: theme.textTheme.bodySmall,
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const Key('add-shop-locate'),
              style: TextButton.styleFrom(
                  padding: const EdgeInsetsDirectional.only(end: 12)),
              onPressed: _locating ? null : () => unawaited(_locate()),
              icon: const Icon(Icons.my_location),
              label: Text(l.t('ownMapLocation')),
            ),
          ),
        ],
      ],
    );
  }
}
