import 'package:http/http.dart' as http;

import 'own_data_place.dart';
import 'own_data_repository.dart';
import 'shop_hours.dart';

/// Kenapa kedai ini disenaraikan. Hanya [hours] ialah fakta; dua yang lain
/// ialah tekaan daripada nama atau jenis kedai, dan mesti dipaparkan begitu.
enum NightEvidence { hours, name, type }

class NightPlace {
  const NightPlace({required this.place, required this.evidence, this.days});
  final OwnDataPlace place;
  final NightEvidence evidence;

  /// Waktu seminggu, jika diketahui.
  final List<List<OpenSpan>?>? days;

  factory NightPlace.fromJson(Map<String, dynamic> row) {
    final evidence = NightEvidence.values.asNameMap()[row['night_evidence']];
    if (evidence == null ||
        (evidence == NightEvidence.hours && row['hours'] == null)) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    return NightPlace(
      place: OwnDataPlace.fromJson(row),
      evidence: evidence,
      days: row['hours'] == null ? null : ShopHours.parseDays(row['hours']),
    );
  }
}

/// [total] ialah jumlah semua kedai yang sepadan, bukan halaman ini sahaja.
typedef NightPage = ({List<NightPlace> places, int total});

/// Malam ini milik hari apa (0 = Isnin): sebelum 6 pagi masih malam semalam,
/// waktu Malaysia. Sama seperti own_data_night_day_v1.
int nightDay(DateTime now) =>
    now.toUtc().add(const Duration(hours: 2)).weekday - 1;

class NightPlacesRepository {
  NightPlacesRepository(this.settings, this.client);
  final OwnDataSettings settings;
  final http.Client client;
  static const pageSize = 50;

  /// Kedai malam sekitar satu titik, terdekat dahulu.
  Future<NightPage> near(
    double latitude,
    double longitude, {
    required int radiusKm,
    int offset = 0,
    bool confirmedOnly = false,
  }) async {
    if (!settings.configured) {
      throw const OwnDataException(OwnDataProblem.unavailable);
    }
    final (:status, :body) = await postOwnData(
      client,
      settings,
      '/rest/v1/rpc/own_data_night_v1',
      {
        // Kira-kira 100 m: cukup untuk mencari, tanpa menghantar lokasi tepat.
        'p_lat': _round(latitude),
        'p_lng': _round(longitude),
        'p_radius_m': radiusKm * 1000,
        'p_limit': pageSize,
        'p_offset': offset,
        'p_confirmed': confirmedOnly,
      },
    );
    if (status != 200) {
      throw const OwnDataException(OwnDataProblem.unavailable);
    }
    if (body is! List || body.length > pageSize) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    var total = offset;
    final places = [
      for (final row in body)
        if (row case {'total': final int count})
          () {
            total = count;
            return NightPlace.fromJson(row.cast<String, dynamic>());
          }()
        else
          throw const OwnDataException(OwnDataProblem.invalidResponse),
    ];
    return (places: places, total: total);
  }

  static double _round(double v) => (v * 1000).roundToDouble() / 1000;
}
