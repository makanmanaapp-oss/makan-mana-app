import 'package:flutter/widgets.dart';
import '../../../core/own_data/own_data_place.dart';

const ownDataDefaultLatitude = 3.139;
const ownDataDefaultLongitude = 101.6869;
const ownDataDefaultArea = OwnDataBounds(
  ownDataDefaultLatitude - .05,
  ownDataDefaultLatitude + .05,
  ownDataDefaultLongitude - .05,
  ownDataDefaultLongitude + .05,
);

class OwnDataFocus {
  const OwnDataFocus(
    this.latitude,
    this.longitude,
    this.revision, {
    this.zoom = 14,
  });
  final double latitude, longitude;

  /// Null mengekalkan zum semasa.
  final double? zoom;
  final int revision;
}

class OwnDataMapView {
  const OwnDataMapView({
    required this.marks,
    required this.onViewport,
    required this.onSelect,
    required this.onStatus,
    this.focus,
    this.selectedId,
    this.me,
    this.start,
    this.covered = EdgeInsets.zero,
  });

  /// Jumlah [OwnDataMark.count] ialah jumlah kedai di kawasan itu.
  final List<OwnDataMark> marks;

  /// Kawasan yang benar-benar kelihatan, tanpa bahagian [covered].
  final void Function(OwnDataBounds) onViewport;

  /// Every shop under the tap: shops in one mall often share the same point.
  final void Function(List<String>) onSelect;
  final void Function({required bool ready, required bool failed}) onStatus;
  final OwnDataFocus? focus;
  final String? selectedId;

  /// Kedudukan pengguna untuk titik biru.
  final ({double latitude, double longitude})? me;

  /// Tempat peta mula dibuka, jika lokasi sudah diketahui.
  final OwnDataFocus? start;

  /// Bahagian peta di bawah kotak carian dan senarai.
  final EdgeInsets covered;
}

typedef OwnDataMapBuilder = Widget Function(
    BuildContext context, OwnDataMapView view);
