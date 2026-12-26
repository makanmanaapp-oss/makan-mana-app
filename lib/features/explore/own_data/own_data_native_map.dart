import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../../core/own_data/own_data_place.dart';
import 'own_data_map_view.dart';

/// External basemap cartography is never imported into the outlet database.
class OwnDataNativeMap extends StatefulWidget {
  const OwnDataNativeMap({super.key, required this.view});
  final OwnDataMapView view;
  static const styleUrl = 'https://tiles.openfreemap.org/styles/liberty';

  static const _source = 'mm-places',
      _clusters = 'mm-clusters',
      _counts = 'mm-cluster-counts',
      _pins = 'mm-pins';
  @override
  State<OwnDataNativeMap> createState() => _OwnDataNativeMapState();
}

class _OwnDataNativeMapState extends State<OwnDataNativeMap> {
  MapLibreMapController? _map;
  bool _ready = false, _layered = false;
  int _render = 0, _cameraRead = 0;
  Timer? _deadline;
  Future<void> _updates = Future.value();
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
    if (!identical(oldWidget.view.places, widget.view.places) ||
        oldWidget.view.selectedId != widget.view.selectedId) {
      _syncPins();
    }
    if (oldWidget.view.focus?.revision != widget.view.focus?.revision &&
        _ready) {
      unawaited(_focus());
    }
  }

  Future<void> _focus() async {
    final map = _map, p = widget.view.focus;
    if (map == null || p == null || !mounted || map.isDisposed) return;
    try {
      await map.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(p.latitude, p.longitude), p.zoom),
      );
    } catch (_) {
      if (mounted && map == _map && p.revision == widget.view.focus?.revision) {
        widget.view.onStatus(ready: false, failed: true);
      }
    }
  }

  Future<void> _viewport() async {
    final token = ++_cameraRead;
    final map = _map;
    if (!_ready || map == null || map.isDisposed) return;
    try {
      final b = await map.getVisibleRegion();
      if (!mounted || map != _map || token != _cameraRead) return;
      widget.view.onViewport(
        OwnDataBounds(
          b.southwest.latitude,
          b.northeast.latitude,
          b.southwest.longitude,
          b.northeast.longitude,
        ),
      );
    } catch (_) {
      if (mounted && map == _map && token == _cameraRead) {
        widget.view.onStatus(ready: false, failed: true);
      }
    }
  }

  /// Kedai yang berdekatan digabung menjadi bulatan bernombor oleh enjin peta.
  Future<void> _addLayers(MapLibreMapController map) async {
    const clustered = ['has', 'point_count'];
    await map.addSource(
      OwnDataNativeMap._source,
      GeojsonSourceProperties(
        data: _features(),
        cluster: true,
        clusterRadius: 44,
        clusterMaxZoom: 14,
      ),
    );
    await map.addCircleLayer(
      OwnDataNativeMap._source,
      OwnDataNativeMap._clusters,
      const CircleLayerProperties(
        circleColor: '#F59E14',
        circleRadius: [
          'step',
          ['get', 'point_count'],
          18,
          10,
          22,
          50,
          28,
        ],
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 3,
      ),
      filter: clustered,
    );
    await map.addSymbolLayer(
      OwnDataNativeMap._source,
      OwnDataNativeMap._counts,
      const SymbolLayerProperties(
        textField: ['get', 'point_count_abbreviated'],
        textFont: ['Noto Sans Bold'],
        textSize: 14,
        textColor: '#1F1F1F',
        textAllowOverlap: true,
        textIgnorePlacement: true,
      ),
      filter: clustered,
      enableInteraction: false,
    );
    await map.addCircleLayer(
      OwnDataNativeMap._source,
      OwnDataNativeMap._pins,
      const CircleLayerProperties(
        circleColor: [
          'case',
          ['get', 'selected'],
          '#123C72',
          ['get', 'reviewed'],
          '#DD1F22',
          '#6B7280',
        ],
        circleRadius: [
          'case',
          ['get', 'selected'],
          12,
          8,
        ],
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
      ),
      filter: const [
        '!',
        ['has', 'point_count'],
      ],
    );
  }

  Map<String, dynamic> _features() => {
        'type': 'FeatureCollection',
        'features': [
          for (final p in widget.view.places)
            {
              'type': 'Feature',
              'properties': {
                'canonical_id': p.canonicalId,
                'selected': p.canonicalId == widget.view.selectedId,
                'reviewed': p.reviewed,
              },
              'geometry': {
                'type': 'Point',
                'coordinates': [p.longitude, p.latitude],
              },
            },
        ],
      };

  Future<void> _tap(Point<double> point, LatLng at, String layerId) async {
    final map = _map;
    if (map == null || !mounted || map.isDisposed) return;
    try {
      if (layerId == OwnDataNativeMap._clusters) {
        final zoom = map.cameraPosition?.zoom ?? 12;
        await map.animateCamera(CameraUpdate.newLatLngZoom(at, zoom + 2));
        return;
      }
      if (layerId != OwnDataNativeMap._pins) return;
      final hits = await map.queryRenderedFeatures(
          point, const [OwnDataNativeMap._pins], null);
      if (!mounted || map != _map) return;
      final known = {for (final p in widget.view.places) p.canonicalId};
      final ids = <String>{
        for (final hit in hits)
          if (hit is Map && hit['properties'] is Map)
            if ((hit['properties'] as Map)['canonical_id'] case final String id
                when known.contains(id))
              id,
      };
      if (ids.isNotEmpty) widget.view.onSelect(ids.toList());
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
      unawaited(_tap(point, at, layerId));

  void _syncPins() {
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
      if (_layered) {
        await map.setGeoJsonSource(OwnDataNativeMap._source, _features());
      } else {
        _layered = true;
        await _addLayers(map);
      }
    }).catchError((Object _) {
      if (mounted && token == _render) {
        widget.view.onStatus(ready: false, failed: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) => MapLibreMap(
        styleString: OwnDataNativeMap.styleUrl,
        initialCameraPosition: const CameraPosition(
          target: LatLng(ownDataDefaultLatitude, ownDataDefaultLongitude),
          zoom: 12,
        ),
        myLocationEnabled: false,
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
          _layered = false; // Gaya baharu tiada lapisan kita.
          _deadline?.cancel();
          widget.view.onStatus(ready: true, failed: false);
          _syncPins();
          unawaited(_viewport());
          unawaited(_focus());
        },
        onCameraIdle: () => unawaited(_viewport()),
      );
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
