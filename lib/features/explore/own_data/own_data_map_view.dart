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

/// Kawasan pertama yang mempunyai data; pintasan ini hanya menggerakkan peta.
const ownDataAreas = <(String, double, double)>[
  ('Puncak Alam', 3.2290, 101.4250),
  ('Setia Alam', 3.1070, 101.4560),
  ('Shah Alam', 3.0733, 101.5185),
  ('Petaling Jaya', 3.1073, 101.6067),
  ('Puchong', 3.0270, 101.6180),
];

class OwnDataFocus {
  const OwnDataFocus(
    this.latitude,
    this.longitude,
    this.revision, {
    this.zoom = 14,
  });
  final double latitude, longitude, zoom;
  final int revision;
}

class OwnDataMapView {
  const OwnDataMapView({
    required this.places,
    required this.onViewport,
    required this.onSelect,
    required this.onStatus,
    this.focus,
    this.selectedId,
  });
  final List<OwnDataPlace> places;
  final void Function(OwnDataBounds) onViewport;

  /// Every shop under the tap: shops in one mall often share the same point.
  final void Function(List<String>) onSelect;
  final void Function({required bool ready, required bool failed}) onStatus;
  final OwnDataFocus? focus;
  final String? selectedId;
}

typedef OwnDataMapBuilder = Widget Function(
    BuildContext context, OwnDataMapView view);
