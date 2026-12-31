import 'package:http/http.dart' as http;

import 'own_data_place.dart';
import 'own_data_repository.dart';
import 'shop_hours.dart';

enum ShopHoursProblem { signIn, blocked, unavailable, limit, tryAgain }

class ShopHoursException implements Exception {
  const ShopHoursException(this.problem);
  final ShopHoursProblem problem;
}

/// Waktu kedai dalam Supabase MakanMana sendiri. Tiada pembekal luar.
class ShopHoursRepository {
  ShopHoursRepository(this.settings, this.client, this.idToken);

  final OwnDataSettings settings;
  final http.Client client;

  /// Bukti log masuk semasa, atau null jika tetamu.
  final Future<String?> Function() idToken;

  /// Null jika belum ada sesiapa menjawab.
  Future<ShopHours?> read(String placeId) async {
    final (:status, :body) = await postOwnData(
      client,
      settings,
      '/rest/v1/rpc/own_data_hours_v1',
      {
        'p_place_ids': [placeId],
      },
    );
    if (status != 200) throw const OwnDataException(OwnDataProblem.unavailable);
    if (body is! List || body.length > 1) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    return body.isEmpty ? null : _row(body.single, placeId);
  }

  /// Hantar jawapan pengguna ini, menggantikan jawapannya yang lama.
  Future<ShopHours> submit(String placeId, List<List<OpenSpan>?> days) async {
    final String? token;
    try {
      token = await idToken();
    } catch (_) {
      throw const ShopHoursException(ShopHoursProblem.tryAgain);
    }
    if (token == null || token.isEmpty) {
      throw const ShopHoursException(ShopHoursProblem.signIn);
    }
    try {
      final (:status, :body) = await postOwnData(
        client,
        settings,
        // Jawapan pentadbir terus dipaparkan; orang lain menunggu dua jawapan.
        '/functions/v1/kedai-saya',
        {
          'about': 'facts',
          'action': 'hours',
          'item': {'id': placeId, 'hours': ShopHours.daysToJson(days)},
        },
        bearer: token,
        timeout: const Duration(seconds: 15),
      );
      if (status == 200) return _row(body, placeId);
      throw ShopHoursException(switch (status) {
        401 => ShopHoursProblem.signIn,
        403 => ShopHoursProblem.blocked,
        404 => ShopHoursProblem.unavailable,
        429 => ShopHoursProblem.limit,
        _ => ShopHoursProblem.tryAgain,
      });
    } on OwnDataException {
      throw const ShopHoursException(ShopHoursProblem.tryAgain);
    }
  }

  ShopHours _row(Object? row, String placeId) {
    if (row is! Map<String, dynamic> || row['place_id'] != placeId) {
      throw const OwnDataException(OwnDataProblem.invalidResponse);
    }
    return ShopHours.fromJson(row);
  }
}
