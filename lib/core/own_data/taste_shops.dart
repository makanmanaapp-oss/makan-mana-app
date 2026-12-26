import 'package:http/http.dart' as http;

import 'own_data_place.dart';
import 'own_data_repository.dart';
import 'shop_hours.dart';

/// Kedai bersama tag seleranya ("thai", "spicy", "has_nuts"). Tag dibaca
/// daripada nama dan jenis kedai: tiada tag bukan bukti tiada bahan itu.
class TasteShop {
  const TasteShop({
    required this.place,
    required this.tags,
    required this.meters,
    this.suitsMeal = false,
    this.days,
  });

  final OwnDataPlace place;
  final Set<String> tags;
  final double meters;

  /// Nama atau jenisnya sesuai dengan waktu makan yang diminta (tekaan).
  final bool suitsMeal;
  final List<List<OpenSpan>?>? days;

  String get id => place.canonicalId;

  /// Null jika waktu hari itu tidak diketahui.
  bool? openAt(DateTime now) {
    final d = days;
    if (d == null) return null;
    final state = ShopHours(days: d, origin: HoursOrigin.community, answers: 0)
        .at(now)
        .state;
    return state == ShopState.unknown ? null : state == ShopState.open;
  }

  factory TasteShop.fromJson(Map<String, dynamic> row) {
    final tags = row['tags'], meters = row['distance_m'], hours = row['hours'];
    if (tags is! List || meters is! num || !meters.isFinite || meters < 0) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    return TasteShop(
      place: OwnDataPlace.fromJson(row),
      tags: {
        for (final t in tags)
          if (t is String) t
      },
      meters: meters.toDouble(),
      suitsMeal: row['meal'] is String && (row['meal'] as String).isNotEmpty,
      days: hours == null ? null : ShopHours.parseDays(hours),
    );
  }
}

/// [total] ialah semua kedai yang sesuai dalam jejari itu, bukan [shops] sahaja.
typedef TastePool = ({List<TasteShop> shops, int total});

class TasteShopsRepository {
  TasteShopsRepository(this.settings, this.client);
  final OwnDataSettings settings;
  final http.Client client;
  static const poolSize = 240, maxWanted = 24;

  /// Kedai sekitar satu titik untuk dipilih oleh telefon. Hanya jenis makanan
  /// dan lokasi kasar dihantar: tiada akaun, alahan atau pilihan halal.
  Future<TastePool> near(
    double latitude,
    double longitude, {
    required int radiusMeters,
    Iterable<String> wanted = const [],
    MealTime? meal,
    String? seed,
  }) async {
    if (!settings.configured) {
      throw const OwnDataException(OwnDataProblem.unavailable);
    }
    final request = {
      // Kira-kira 100 m: cukup untuk mencari, tanpa menghantar lokasi tepat.
      'p_lat': _round(latitude),
      'p_lng': _round(longitude),
      'p_radius_m': radiusMeters.clamp(100, 50000),
      'p_want': wanted.toSet().take(maxWanted).toList(),
      'p_meal': meal?.name,
      'p_seed': seed,
      'p_limit': poolSize,
    };
    Future<({int status, Object? body})> ask() => postOwnData(
        client, settings, '/rest/v1/rpc/own_data_taste_v1', request);
    // Bacaan pertama selepas pelayan lama berehat boleh melebihi had masanya;
    // bacaan kedua menemui data itu sudah sedia dalam ingatan pelayan.
    var answer = await ask();
    if (answer.status >= 500) answer = await ask();
    final (:status, :body) = answer;
    if (status != 200) {
      throw const OwnDataException(OwnDataProblem.unavailable);
    }
    if (body is! List || body.length > poolSize) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    var total = 0;
    final shops = [
      for (final row in body)
        if (row case {'total': final int count})
          () {
            total = count;
            return TasteShop.fromJson(row.cast<String, dynamic>());
          }()
        else
          throw const OwnDataException(OwnDataProblem.invalidResponse),
    ];
    return (shops: shops, total: total);
  }

  static double _round(double v) => (v * 1000).roundToDouble() / 1000;
}
