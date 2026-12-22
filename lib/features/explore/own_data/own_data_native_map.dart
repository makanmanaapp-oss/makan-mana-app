import 'dart:async';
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
  @override
  State<OwnDataNativeMap> createState() => _OwnDataNativeMapState();
}

class _OwnDataNativeMapState extends State<OwnDataNativeMap> {
  MapLibreMapController? _map;
  bool _ready = false;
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
        CameraUpdate.newLatLngZoom(LatLng(p.latitude, p.longitude), 13),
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

  void _tap(Circle c) {
    final id = c.data?['canonical_id'];
    if (id is String && widget.view.places.any((p) => p.canonicalId == id)) {
      widget.view.onSelect(id);
    }
  }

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
      await map.clearCircles();
      if (!mounted || token != _render || map != _map) return;
      final ps = widget.view.places;
      if (ps.isEmpty) return;
      await map.addCircles(
        ps
            .map(
              (p) => CircleOptions(
                geometry: LatLng(p.latitude, p.longitude),
                circleRadius: p.canonicalId == widget.view.selectedId ? 12 : 8,
                circleColor: p.canonicalId == widget.view.selectedId
                    ? '#123C72'
                    : '#DD1F22',
                circleStrokeColor: '#FFFFFF',
                circleStrokeWidth: 2,
              ),
            )
            .toList(),
        ps
            .map((p) => <String, dynamic>{'canonical_id': p.canonicalId})
            .toList(),
      );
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
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
        },
        onMapCreated: (map) {
          _map = map;
          map.onCircleTapped.add(_tap);
        },
        onStyleLoadedCallback: () {
          if (!mounted) return;
          _ready = true;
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
    _map?.onCircleTapped.remove(_tap);
    _map = null;
    super.dispose();
  }
}
