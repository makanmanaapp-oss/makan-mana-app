import 'package:http/http.dart' as http;

import 'own_data_repository.dart';
import 'shop_hours.dart';

/// Jenis kedai yang boleh dipilih. Sama dengan own_data_private.shop_kinds;
/// pelayan menolak yang lain.
const shopKinds = <String>[
  'Gerai', 'Burger', 'Mamak', 'Restoran', 'Masakan Malaysia', //
  'Medan selera', 'Pasar malam', 'Kafe', 'Kopi', 'Kopitiam', 'Thai',
  'Lok-lok', 'Bakar-bakar', 'Makanan laut', 'Ayam', 'Mi', 'Cina', 'India',
  'Arab', 'Barat', 'Makanan segera', 'Bakeri', 'Pencuci mulut', 'Aiskrim',
  'Teh susu',
];

typedef ShopPin = ({double latitude, double longitude});

enum SubmissionStatus { pending, approved, rejected }

enum RejectReason {
  exists('exists'),
  notFound('not_found'),
  wrong('wrong');

  const RejectReason(this.code);
  final String code;
}

enum ShopProblem {
  signIn,
  blocked,
  notAdmin,
  invalid,
  unavailable,
  exists,
  limit,

  /// Ulasan: telefon tidak dekat dengan kedai.
  far,

  /// Ulasan: belum check-in, atau belum cukup lima minit.
  early,

  /// Threads: @nama itu milik orang lain.
  taken,
  tryAgain
}

class ShopException implements Exception {
  const ShopException(this.problem);
  final ShopProblem problem;
}

/// Hasil hantaran: menunggu semakan, terus dipaparkan (pentadbir), atau
/// sudah ada dalam app.
class ShopSent {
  const ShopSent({required this.live, this.existing, this.metres = 0});
  final bool live;

  /// Nama kedai sedia ada; null jika kedai ini memang baharu.
  final String? existing;
  final int metres;
}

class MyShop {
  const MyShop({
    required this.id,
    required this.name,
    required this.category,
    required this.area,
    required this.status,
    this.reason,
  });
  final String id, name, category, area;
  final SubmissionStatus status;
  final RejectReason? reason;
}

/// Kiriman pengguna ini, dan berapa yang menunggu jika dia pentadbir.
typedef MyShops = ({bool admin, int pending, List<MyShop> shops});

class PendingShop {
  const PendingShop({
    required this.id,
    required this.name,
    required this.category,
    required this.area,
    required this.state,
    required this.at,
    required this.near,
    this.address,
    this.days,
  });
  final String id, name, category, area, state;
  final String? address;
  final ShopPin at;
  final List<List<OpenSpan>?>? days;

  /// Kedai yang sudah dipaparkan dalam 150 m.
  final List<({String name, int metres})> near;
}

/// "Tambah kedai" dalam Supabase MakanMana sendiri. Tiada pembekal luar.
class ShopSubmissionRepository {
  ShopSubmissionRepository(this.settings, this.client, this.idToken);

  final OwnDataSettings settings;
  final http.Client client;

  /// Bukti log masuk semasa, atau null jika tetamu.
  final Future<String?> Function() idToken;

  Future<MyShops> mine() => _ask({'action': 'mine'}, (r) {
        return (
          admin: r['admin'] as bool,
          pending: r['pending'] as int,
          shops: [
            for (final s in (r['shops'] as List).cast<Map<String, dynamic>>())
              MyShop(
                id: s['id'] as String,
                name: s['name'] as String,
                category: s['category'] as String,
                area: s['area'] as String,
                status: SubmissionStatus.values.byName(s['status'] as String),
                reason: s['reason'] == null
                    ? null
                    : RejectReason.values
                        .firstWhere((x) => x.code == s['reason']),
              ),
          ],
        );
      });

  Future<ShopSent> submit({
    required String name,
    required String category,
    required ShopPin at,
    String address = '',
    List<List<OpenSpan>?>? days,
  }) =>
      _ask({
        'action': 'submit',
        'shop': {
          'name': name,
          'category': category,
          'lat': at.latitude,
          'lng': at.longitude,
          if (address.isNotEmpty) 'address': address,
          if (days != null) 'hours': ShopHours.daysToJson(days),
        },
      }, (r) {
        final place = r['place'] as Map<String, dynamic>?;
        return switch (r['status']) {
          'sent' => const ShopSent(live: false),
          'approved' => const ShopSent(live: true),
          'exists' => ShopSent(
              live: false,
              existing: place!['name'] as String,
              metres: (place['metres'] as num).round(),
            ),
          _ => throw const FormatException(),
        };
      });

  /// Untuk pentadbir sahaja; pelayan yang menentukannya.
  Future<({int pending, List<PendingShop> shops})> queue() =>
      _ask({'action': 'queue'}, (r) {
        return (
          pending: r['pending'] as int,
          shops: [
            for (final s in (r['shops'] as List).cast<Map<String, dynamic>>())
              PendingShop(
                id: s['id'] as String,
                name: s['name'] as String,
                category: s['category'] as String,
                address: s['address'] as String?,
                area: s['area'] as String,
                state: s['state'] as String,
                at: (
                  latitude: (s['lat'] as num).toDouble(),
                  longitude: (s['lng'] as num).toDouble(),
                ),
                days:
                    s['hours'] == null ? null : ShopHours.parseDays(s['hours']),
                near: [
                  for (final n in (s['near'] as List).cast<Map>())
                    (
                      name: n['name'] as String,
                      metres: (n['metres'] as num).round(),
                    ),
                ],
              ),
          ],
        );
      });

  Future<void> approve(String id) => _decide(id, 'approve');
  Future<void> reject(String id, RejectReason reason) =>
      _decide(id, 'reject', reason);

  /// Kembalikan ke senarai menunggu, dan keluarkan dari peta jika dipaparkan.
  Future<void> undo(String id) => _decide(id, 'undo');

  Future<void> _decide(String id, String decision, [RejectReason? reason]) =>
      _ask({
        'action': 'decide',
        'id': id,
        'decision': decision,
        if (reason != null) 'reason': reason.code,
      }, (_) {});

  Future<T> _ask<T>(
    Map<String, Object?> body,
    T Function(Map<String, dynamic>) read,
  ) async {
    final String? token;
    try {
      token = await idToken();
    } catch (_) {
      throw const ShopException(ShopProblem.tryAgain);
    }
    if (token == null || token.isEmpty) {
      throw const ShopException(ShopProblem.signIn);
    }
    try {
      final (:status, body: answer) = await postOwnData(
        client,
        settings,
        '/functions/v1/tambah-kedai',
        body,
        bearer: token,
        timeout: const Duration(seconds: 15),
      );
      if (status == 200) return read(answer! as Map<String, dynamic>);
      throw ShopException(switch (status) {
        400 => ShopProblem.invalid,
        401 => ShopProblem.signIn,
        403 when body['action'] == 'submit' => ShopProblem.blocked,
        403 => ShopProblem.notAdmin,
        404 => ShopProblem.unavailable,
        409 => ShopProblem.exists,
        429 => ShopProblem.limit,
        _ => ShopProblem.tryAgain,
      });
    } on ShopException {
      rethrow;
    } catch (_) {
      // Rangkaian, atau jawapan yang tidak seperti dijangka.
      throw const ShopException(ShopProblem.tryAgain);
    }
  }
}
