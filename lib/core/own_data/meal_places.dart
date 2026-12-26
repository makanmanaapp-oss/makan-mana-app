import 'package:http/http.dart' as http;

import 'own_data_place.dart';
import 'own_data_repository.dart';
import 'shop_hours.dart';

/// Kenapa kedai ini disenaraikan. Hanya [hours] ialah fakta; dua yang lain
/// ialah tekaan daripada nama atau jenis kedai, dan mesti dipaparkan begitu.
enum MealEvidence { hours, name, type }

class MealPlace {
  const MealPlace({
    required this.place,
    required this.evidence,
    required this.day,
    this.days,
  });
  final OwnDataPlace place;
  final MealEvidence evidence;

  /// Hari yang disemak pelayan (0 = Isnin): esok jika waktunya hari ini sudah
  /// lepas, dan malam semalam sebelum 6 pagi.
  final int day;

  /// Waktu seminggu, jika diketahui.
  final List<List<OpenSpan>?>? days;

  factory MealPlace.fromJson(Map<String, dynamic> row) {
    final evidence = MealEvidence.values.asNameMap()[row['evidence']];
    final day = row['day'], hours = row['hours'];
    final days = hours == null ? null : ShopHours.parseDays(hours);
    if (evidence == null ||
        day is! int ||
        day < 0 ||
        day > 6 ||
        (evidence == MealEvidence.hours && days?[day] == null)) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    return MealPlace(
      place: OwnDataPlace.fromJson(row),
      evidence: evidence,
      day: day,
      days: days,
    );
  }
}

/// [total] ialah jumlah semua kedai yang sepadan, bukan halaman ini sahaja.
typedef MealPage = ({List<MealPlace> places, int total});

class MealPlacesRepository {
  MealPlacesRepository(this.settings, this.client);
  final OwnDataSettings settings;
  final http.Client client;
  static const pageSize = 50;

  /// Kedai untuk [meal] sekitar satu titik, terdekat dahulu.
  Future<MealPage> near(
    MealTime meal,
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
      '/rest/v1/rpc/own_data_meal_v1',
      {
        'p_meal': meal.name,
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
            return MealPlace.fromJson(row.cast<String, dynamic>());
          }()
        else
          throw const OwnDataException(OwnDataProblem.invalidResponse),
    ];
    return (places: places, total: total);
  }

  static double _round(double v) => (v * 1000).roundToDouble() / 1000;
}
