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

  @override
  Future<OwnDataPlace?> detail(String id) {
    detailCalls.add(id);
    return onDetail(id);
  }
}
