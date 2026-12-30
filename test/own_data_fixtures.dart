import 'package:makan_mana/core/own_data/own_data_place.dart';

Map<String, dynamic> ownRow([String id = 'PLC-A']) => {
      'publication_id': '30000000-0000-0000-0000-000000000001',
      'canonical_place_id': id,
      'display_name': 'Synthetic Cafe $id',
      'branch_name': 'Bangi',
      'address': 'Synthetic test address',
      'latitude': 3.14,
      'longitude': 101.69,
      'primary_category': 'cafe',
      'price_range': 'unknown',
      'halal_status': 'unknown',
      'business_status': 'active',
      'published_at': '2026-11-03T00:00:00Z',
      'review_state': 'reviewed',
    };
OwnDataPlace ownSource([String id = 'src-A']) =>
    OwnDataPlace.fromJson({...ownRow(id), 'review_state': 'source'});
OwnDataPlace ownPlace([String id = 'PLC-A']) =>
    OwnDataPlace.fromJson(ownRow(id));
const ownBounds = OwnDataBounds(3.1, 3.2, 101.6, 101.7);

OwnDataMapAnswer ownAnswer(
  List<OwnDataPlace> places, {
  int? total,
  List<OwnDataMark>? marks,
  bool hasReviewed = true,
}) =>
    OwnDataMapAnswer(
      total: total ?? places.length,
      hasReviewed: hasReviewed,
      marks: marks ?? [for (final p in places) OwnDataMark.place(p)],
      places: places,
    );

class FakeOwnDataRepository implements OwnDataRepository {
  final calls = <(OwnDataBounds, String, int)>[];
  final filtersUsed = <OwnDataAreaFilters>[];
  final detailCalls = <String>[];
  Future<OwnDataPage> Function(OwnDataBounds, String, int) onArea =
      (_, __, ___) async => OwnDataPage([], null);
  Future<OwnDataPlace?> Function(String) onDetail = (id) async => ownPlace(id);
  @override
  Future<OwnDataPage> area(
    OwnDataBounds b, {
    String after = '',
    int limit = 50,
    OwnDataAreaFilters filters = const OwnDataAreaFilters(),
  }) {
    calls.add((b, after, limit));
    filtersUsed.add(filters);
    return onArea(b, after, limit);
  }

  final near = <({double latitude, double longitude})?>[];
  final offsets = <int>[];

  /// Kedai daripada [onArea], setiap satu sebagai satu tanda. Halaman lain
  /// memotong senarai yang sama.
  Future<OwnDataMapAnswer> Function(OwnDataBounds, int offset, int limit)?
      onMap;
  bool hasReviewed = true;

  @override
  Future<OwnDataMapAnswer> map(
    OwnDataBounds b, {
    ({double latitude, double longitude})? near,
    int limit = 30,
    int offset = 0,
    bool marks = true,
    OwnDataAreaFilters filters = const OwnDataAreaFilters(),
  }) async {
    calls.add((b, '', limit));
    filtersUsed.add(filters);
    this.near.add(near);
    offsets.add(offset);
    if (onMap case final onMap?) return onMap(b, offset, limit);
    final all = (await onArea(b, '', limit)).places;
    return ownAnswer(
      all.skip(offset).take(limit).toList(),
      total: all.length,
      marks: marks ? [for (final p in all) OwnDataMark.place(p)] : const [],
      hasReviewed: hasReviewed,
    );
  }

  @override
  Future<OwnDataPlace?> detail(String id) {
    detailCalls.add(id);
    return onDetail(id);
  }
}
