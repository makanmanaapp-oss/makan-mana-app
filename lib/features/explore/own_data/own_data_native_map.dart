import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../../core/own_data/own_data_place.dart';
import '../../../core/utils/shop_picture.dart';
import 'own_data_map_groups.dart';
import 'own_data_map_pins.dart';
import 'own_data_map_view.dart';

/// External basemap cartography is never imported into the outlet database.
class OwnDataNativeMap extends StatefulWidget {
  const OwnDataNativeMap({super.key, required this.view});
  final OwnDataMapView view;
  static const styleUrl = 'https://tiles.openfreemap.org/styles/liberty';

  static const _shops = 'mm-shops',
      _dots = 'mm-dots',
      _pins = 'mm-pins',
      _halo = 'mm-groups-halo',
      _groups = 'mm-groups',
      _counts = 'mm-group-counts',
      _me = 'mm-me',
      _meHalo = 'mm-me-halo',
      _meDot = 'mm-me-dot';
  @override
  State<OwnDataNativeMap> createState() => _OwnDataNativeMapState();
}

class _OwnDataNativeMapState extends State<OwnDataNativeMap> {
  MapLibreMapController? _map;
  bool _ready = false, _layered = false;
  int _render = 0, _cameraRead = 0;
  Timer? _deadline;
  Future<void> _updates = Future.value();

  /// Kumpulan yang sedang dilukis dan zum ketika ia dikira.
  Map<String, OwnDataGroup> _drawn = const {};
  double _groupedAt = -1;
  final _images = <String, bool>{}; // false: gambarnya gagal, guna titik.
  double get _zoom => _map?.cameraPosition?.zoom ?? 12;

  /// Nama kedai dipaparkan apabila ada ruang untuknya.
  static const _namesFrom = 15.5;

  @override
  void initState() {
    super.initState();
    _deadline = Timer(const Duration(seconds: 15), () {
      if (mounted && !_ready) widget.view.onStatus(ready: false, failed: true);
    });
  }

  @override
  void didUpdateWidget(covariant OwnDataNativeMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.view, view = widget.view;
    if (!identical(old.marks, view.marks) ||
        old.selectedId != view.selectedId ||
        old.me != view.me) {
      _sync();
    }
    if (old.focus?.revision != view.focus?.revision && _ready) {
      unawaited(_focus());
    } else if (old.covered != view.covered) {
      unawaited(_viewport());
    }
  }

  void _failed(MapLibreMapController? map) {
    if (mounted && map == _map) {
      widget.view.onStatus(ready: false, failed: true);
    }
  }

  Future<void> _moveTo(double lat, double lng, double zoom) async {
    final at = cameraCentre(lat, lng, zoom, widget.view.covered);
    await _map?.animateCamera(
      CameraUpdate.newLatLngZoom(LatLng(at.latitude, at.longitude), zoom),
    );
  }

  Future<void> _focus() async {
    final map = _map, p = widget.view.focus;
    if (map == null || p == null || !mounted || map.isDisposed) return;
    try {
      await _moveTo(p.latitude, p.longitude, p.zoom ?? _zoom);
    } catch (_) {
      if (p.revision == widget.view.focus?.revision) _failed(map);
    }
  }

  Future<void> _viewport() async {
    final token = ++_cameraRead;
    final map = _map;
    if (!_ready || map == null || map.isDisposed) return;
    try {
      final b = await map.getVisibleRegion();
      if (!mounted || map != _map || token != _cameraRead) return;
      final size = context.size;
      if (size == null) return;
      widget.view.onViewport(
        uncoveredBounds(
          OwnDataBounds(
            b.southwest.latitude,
            b.northeast.latitude,
            b.southwest.longitude,
            b.northeast.longitude,
          ),
          size,
          widget.view.covered,
        ),
      );
    } catch (_) {
      if (token == _cameraRead) _failed(map);
    }
  }

  static const _amber = '#F59E14';

  Future<void> _addLayers(MapLibreMapController map) async {
    const isGroup = [
      '==',
      ['get', 't'],
      'g'
    ];
    // Saiz mengikut bilangan kedai; labelnya sudah dikira dalam Dart.
    List<Object> radius(double extra) => [
          'step',
          ['get', 'n'],
          17 + extra,
          10,
          20 + extra,
          100,
          24 + extra,
          1000,
          28 + extra,
        ];
    await map.addSource(
      OwnDataNativeMap._shops,
      GeojsonSourceProperties(data: _features()),
    );
    await map.addSource(
      OwnDataNativeMap._me,
      GeojsonSourceProperties(data: _position()),
    );
    await map.addCircleLayer(
      OwnDataNativeMap._shops,
      OwnDataNativeMap._dots,
      const CircleLayerProperties(
        circleColor: [
          'case',
          ['get', 'reviewed'],
          '#DD1F22',
          '#6B7280'
        ],
        circleRadius: [
          'case',
          ['get', 'selected'],
          11,
          7
        ],
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
      ),
      filter: const [
        '==',
        ['get', 't'],
        'd'
      ],
    );
    await map.addSymbolLayer(
      OwnDataNativeMap._shops,
      OwnDataNativeMap._pins,
      SymbolLayerProperties(
        iconImage: const ['get', 'icon'],
        iconAnchor: 'bottom',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        iconSize: [
          'case',
          ['get', 'selected'],
          1.3 * _iconScale,
          _iconScale,
        ],
        textField: const ['get', 'name'],
        textFont: const ['Noto Sans Regular'],
        textSize: 11.5,
        textAnchor: 'top',
        textOffset: const [0, .15],
        textMaxWidth: 9,
        textOptional: true,
        textColor: '#1F1F1F',
        textHaloColor: '#FFFFFF',
        textHaloWidth: 1.6,
      ),
      filter: const [
        '==',
        ['get', 't'],
        'p'
      ],
    );
    // Titik biru di atas pin tetapi di bawah nombor, supaya jumlah terbaca.
    await map.addCircleLayer(
      OwnDataNativeMap._me,
      OwnDataNativeMap._meHalo,
      const CircleLayerProperties(
        circleColor: '#2563EB',
        circleOpacity: .18,
        circleRadius: 22,
      ),
      enableInteraction: false,
    );
    await map.addCircleLayer(
      OwnDataNativeMap._me,
      OwnDataNativeMap._meDot,
      const CircleLayerProperties(
        circleColor: '#2563EB',
        circleRadius: 7.5,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 3,
      ),
      enableInteraction: false,
    );
    await map.addCircleLayer(
      OwnDataNativeMap._shops,
      OwnDataNativeMap._halo,
      CircleLayerProperties(
        circleColor: _amber,
        circleOpacity: .28,
        circleRadius: radius(7),
      ),
      filter: isGroup,
      enableInteraction: false,
    );
    await map.addCircleLayer(
      OwnDataNativeMap._shops,
      OwnDataNativeMap._groups,
      CircleLayerProperties(
        circleColor: _amber,
        circleRadius: radius(0),
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2.5,
      ),
      filter: isGroup,
    );
    await map.addSymbolLayer(
      OwnDataNativeMap._shops,
      OwnDataNativeMap._counts,
      const SymbolLayerProperties(
        textField: ['get', 'label'],
        textFont: ['Noto Sans Bold'],
        textSize: 14,
        textColor: '#1F1F1F',
        textAllowOverlap: true,
        textIgnorePlacement: true,
      ),
      filter: isGroup,
      enableInteraction: false,
    );
  }

  /// Pada web enjin peta menganggap satu piksel gambar satu piksel skrin.
  double get _ratio => MediaQuery.devicePixelRatioOf(context);
  double get _iconScale => kIsWeb ? 1 / _ratio : 1;

  static String _icon(OwnDataMark m) =>
      'mm-pin-${ShopPicture.of(m.name!, m.category).name}'
      '${m.reviewed ? '-r' : ''}';

  /// Gambar pin ditambah kepada peta hanya apabila mula diperlukan.
  Future<void> _addPins(MapLibreMapController map) async {
    for (final g in _drawn.values) {
      final m = g.single;
      if (m == null || m.name == null || _images.containsKey(_icon(m))) {
        continue;
      }
      _images[_icon(m)] = false;
      try {
        final bytes = await drawOwnDataPin(
          ShopPicture.of(m.name!, m.category),
          reviewed: m.reviewed,
          ratio: _ratio,
        );
        if (!mounted || map != _map || map.isDisposed) return;
        await map.addImage(_icon(m), bytes);
        _images[_icon(m)] = true;
      } catch (_) {
        // Kedai itu tetap ditunjukkan sebagai titik.
      }
    }
  }

  static Map<String, dynamic> _point(
    double lat,
    double lng, [
    Map<String, Object> properties = const {},
  ]) =>
      {
        'type': 'Feature',
        'properties': properties,
        'geometry': {
          'type': 'Point',
          'coordinates': [lng, lat],
        },
      };

  Map<String, dynamic> _position() => {
        'type': 'FeatureCollection',
        'features': [
          if (widget.view.me case final me?) _point(me.latitude, me.longitude),
        ],
      };

  Map<String, dynamic> _features() => {
        'type': 'FeatureCollection',
        'features': [
          for (final MapEntry(key: k, value: g) in _drawn.entries)
            _point(g.latitude, g.longitude, {
              'k': k,
              'n': g.count,
              if (g.single case final m?) ...{
                't': m.name != null && _images[_icon(m)] == true ? 'p' : 'd',
                'selected': m.id == widget.view.selectedId,
                'reviewed': m.reviewed,
                if (m.name case final name?) ...{
                  'icon': _icon(m),
                  'name': _groupedAt >= _namesFrom ? name : '',
                },
              } else ...{
                't': 'g',
                'selected': false,
                'reviewed': false,
                'label': shortCount(g.count),
              },
            }),
        ],
      };

  Future<void> _tap(Point<double> point) async {
    final map = _map;
    if (map == null || !mounted || map.isDisposed) return;
    final drawn = _drawn;
    try {
      final hits = await map.queryRenderedFeatures(
        point,
        const [
          OwnDataNativeMap._groups,
          OwnDataNativeMap._pins,
          OwnDataNativeMap._dots,
        ],
        null,
      );
      if (!mounted || map != _map) return;
      final found = [
        for (final hit in hits)
          if (hit is Map && hit['properties'] is Map)
            if (drawn[(hit['properties'] as Map)['k']] case final group?) group,
      ];
      if (found.isEmpty) return;
      final group = found.first;
      if (group.single case final one?) {
        // Pin yang bertindih di titik yang sama dipilih bersama.
        widget.view.onSelect(
          {
            one.id!,
            for (final g in found)
              if (g.single?.name != null) g.single!.id!,
          }.toList(),
        );
        return;
      }
      final zoom = _zoom;
      final wider =
          group.expandedZoom(zoom, context.size!, widget.view.covered);
      final ids = group.ids;
      if (wider == null &&
          ids != null &&
          group.marks.every((m) => m.name != null)) {
        widget.view.onSelect(ids);
      } else {
        await _moveTo(group.latitude, group.longitude, wider ?? zoom + 1);
      }
    } catch (_) {
      // Ketukan yang gagal tidak menjejaskan peta; senarai masih boleh dipakai.
    }
  }

  void _onFeature(
    Point<double> point,
    LatLng at,
    String id,
    String layerId,
    Annotation? annotation,
  ) =>
      unawaited(_tap(point));

  void _sync() {
    final token = ++_render;
    _updates = _updates.then((_) async {
      final map = _map;
      if (!mounted ||
          !_ready ||
          map == null ||
          map.isDisposed ||
          token != _render) {
        return;
      }
      _groupedAt = _zoom;
      final groups = groupMarks(widget.view.marks, _groupedAt);
      _drawn = {
        for (final (i, g) in groups.indexed) '$token-$i': g,
      };
      await _addPins(map);
      if (!mounted || map.isDisposed) return;
      if (_layered) {
        await map.setGeoJsonSource(OwnDataNativeMap._shops, _features());
        await map.setGeoJsonSource(OwnDataNativeMap._me, _position());
      } else {
        _layered = true;
        await _addLayers(map);
      }
    }).catchError((Object _) {
      if (token == _render) _failed(_map);
    });
  }

  /// Bulatan berpecah atau bergabung semasa jari mengezum, sebelum jawapan
  /// baharu daripada pelayan sampai.
  void _moved(CameraPosition at) {
    if (_layered && (at.zoom - _groupedAt).abs() > .6) _sync();
  }

  @override
  Widget build(BuildContext context) {
    final start = widget.view.start;
    final zoom = start?.zoom ?? 12;
    final at = cameraCentre(
      start?.latitude ?? ownDataDefaultLatitude,
      start?.longitude ?? ownDataDefaultLongitude,
      zoom,
      widget.view.covered,
    );
    return MapLibreMap(
      styleString: OwnDataNativeMap.styleUrl,
      initialCameraPosition: CameraPosition(
        target: LatLng(at.latitude, at.longitude),
        zoom: zoom,
      ),
      minMaxZoomPreference: const MinMaxZoomPreference(4, 19),
      myLocationEnabled: false,
      compassEnabled: false,
      tiltGesturesEnabled: false,
      rotateGesturesEnabled: false,
      trackCameraPosition: true,
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
      },
      onMapCreated: (map) {
        _map = map;
        map.onFeatureTapped.add(_onFeature);
      },
      onStyleLoadedCallback: () {
        if (!mounted) return;
        _ready = true;
        _layered = false; // Gaya baharu tiada lapisan dan gambar kita.
        _images.clear();
        _deadline?.cancel();
        widget.view.onStatus(ready: true, failed: false);
        _sync();
        unawaited(_viewport());
        unawaited(_focus());
      },
      onCameraMove: _moved,
      onCameraIdle: () {
        if ((_zoom - _groupedAt).abs() > .05) _sync();
        unawaited(_viewport());
      },
    );
  }

  @override
  void dispose() {
    _render++;
    _cameraRead++;
    _deadline?.cancel();
    _map?.onFeatureTapped.remove(_onFeature);
    _map = null;
    super.dispose();
  }
}
