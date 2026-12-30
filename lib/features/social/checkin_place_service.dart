import 'package:cloud_functions/cloud_functions.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/app_constants.dart';
import '../../core/own_data/own_data_place.dart';
import '../../core/own_data/own_data_repository.dart';
import '../explore/own_data/own_data_areas.dart';
import 'checkin_place.dart';

/// Carian tempat untuk composer sahaja: kedai MakanMana, tiada pembekal luar.
/// Terus daripada Supabase kita apabila data sendiri dihidupkan; jika tidak,
/// melalui callable lama.
class CheckinPlaceService {
  const CheckinPlaceService(this.settings, {this.client});

  final OwnDataSettings settings;

  /// Hanya untuk ujian. Biasanya satu klien dibuka bagi setiap carian.
  final http.Client? client;

  static const _maxTerm = 80, _maxResults = 8;

  /// [near] menyusun kedai terdekat dahulu. Lokasi yang sudah diketahui sahaja;
  /// carian ini tidak pernah meminta kebenaran lokasi. [withinKm] mengehadkan
  /// carian di sekeliling [near].
  Future<List<CheckinPlace>> search(
    String query, {
    String languageCode = 'ms',
    ({double latitude, double longitude})? near,
    double? withinKm,
    int limit = _maxResults,
  }) async {
    final clean = query.trim();
    if (clean.length < 2) return const [];
    if (settings.enabled) return _own(clean, near, withinKm, limit);
    final result = await FirebaseFunctions.instanceFor(
            region: AppConstants.functionsRegion)
        .httpsCallable('searchCheckinPlaces',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 12)))
        .call<Map<Object?, Object?>>(
            {'query': clean, 'languageCode': languageCode});
    final data = Map<Object?, Object?>.from(result.data);
    return (data['places'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => CheckinPlace.fromMap(Map<Object?, Object?>.from(item)))
        .toList();
  }

  /// Kedai di sekeliling [near], yang terdekat dahulu. Kosong tanpa data sendiri.
  Future<List<CheckinPlace>> nearby(
    ({double latitude, double longitude}) near, {
    double withinKm = 3,
    int limit = 12,
  }) async =>
      settings.enabled ? _own('', near, withinKm, limit) : const [];

  Future<List<CheckinPlace>> _own(
    String term,
    ({double latitude, double longitude})? near,
    double? withinKm,
    int limit,
  ) async {
    final connection = client ?? http.Client();
    try {
      final (:status, :body) = await postOwnData(
        connection,
        settings,
        '/rest/v1/rpc/own_data_nearby_v1',
        // Setiap parameter dihantar: fungsi ini tidak dijumpai tanpa semuanya.
        {
          'p_lat': near?.latitude,
          'p_lng': near?.longitude,
          'p_radius_m':
              near == null || withinKm == null ? null : withinKm * 1000,
          'p_limit': limit,
          'p_term': term.length > _maxTerm ? term.substring(0, _maxTerm) : term,
          'p_seed': null,
        },
      );
      if (status != 200 || body is! List) {
        throw const OwnDataException(OwnDataProblem.unavailable);
      }
      return [
        for (final row in body.whereType<Map<String, dynamic>>())
          if (_place(row) case final place?) place,
      ];
    } finally {
      if (client == null) connection.close();
    }
  }

  /// Null untuk baris yang tidak lengkap; selebihnya masih berguna.
  static CheckinPlace? _place(Map<String, dynamic> row) {
    String text(String key) => switch (row[key]) {
          final String value => value.trim(),
          _ => '',
        };
    final id = text('canonical_place_id'), name = text('display_name');
    final branch = text('branch_name'), address = text('address');
    if (id.isEmpty || name.isEmpty) return null;
    final lat = (row['latitude'] as num?)?.toDouble();
    final lng = (row['longitude'] as num?)?.toDouble();
    return CheckinPlace(
      placeId: id,
      provider: 'makanmana',
      name: branch.isEmpty || name.contains(branch) ? name : '$name ($branch)',
      // Banyak kedai senama tanpa alamat: nama pekan membezakannya.
      areaLabel: address.isEmpty && lat != null && lng != null
          ? ownDataAreaNear(lat, lng) ?? ''
          : address,
      address: address,
      lat: lat,
      lng: lng,
      source: 'makanmana_shared',
      // Kedai data terbuka ditanda jelas sebagai belum disahkan.
      verified: row['review_state'] == 'reviewed' &&
          !id.startsWith(OwnDataPlace.sourceIdPrefix),
    );
  }
}
