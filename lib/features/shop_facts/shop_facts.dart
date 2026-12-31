import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/own_data/own_data_place.dart';
import '../../core/own_data/own_data_repository.dart';
import '../../core/own_data/shop_halal.dart';
import '../../core/own_data/shop_submission.dart';
import '../../core/providers.dart';
import '../explore/own_data/own_data_map_providers.dart'
    show ownDataSettingsProvider;
import '../reviews/shop_reviews.dart' show hereNow;
import '../saved_places/saved_places_providers.dart';

/// Status halal awam sebuah kedai; null jika belum ada sesiapa menyatakannya.
final shopHalalProvider =
    FutureProvider.autoDispose.family<ShopHalal?, String>((ref, placeId) async {
  final settings = ref.watch(ownDataSettingsProvider);
  if (!settings.configured) return null;
  final client = http.Client();
  ref.onDispose(client.close);
  final (:status, :body) = await postOwnData(
    client,
    settings,
    '/rest/v1/rpc/own_data_halal_v1',
    {
      'p_place_ids': [placeId],
    },
  );
  if (status != 200 || body is! List) {
    throw const OwnDataException(OwnDataProblem.unavailable);
  }
  return ShopHalal.read(body.firstOrNull);
});

/// Jawapan sendiri, dan sama ada jawapan orang ini terus dipaparkan.
typedef MyHalal = ({HalalStatus? mine, bool admin});

MyHalal _mine(Map<String, dynamic> answer) =>
    (mine: HalalStatus.of(answer['mine']), admin: answer['admin'] == true);

@immutable
class ShopGap {
  const ShopGap({
    required this.id,
    required this.name,
    required this.metres,
    required this.halal,
    required this.hours,
    this.address,
  });

  factory ShopGap.read(Map<String, dynamic> row) => ShopGap(
        id: row['id'] as String,
        name: row['name'] as String,
        metres: (row['metres'] as num).toInt(),
        address: row['address'] as String?,
        halal: (row['needs'] as List).contains('halal'),
        hours: (row['needs'] as List).contains('hours'),
      );

  final String id, name;
  final String? address;
  final int metres;

  /// Apa yang masih belum ada.
  final bool halal, hours;

  ShopGap without({bool halal = false, bool hours = false}) => ShopGap(
        id: id,
        name: name,
        metres: metres,
        address: address,
        halal: this.halal && !halal,
        hours: this.hours && !hours,
      );
}

/// Apa yang seorang pengguna boleh beritahu tentang sebuah kedai. Setiap satu
/// melontar [ShopException] jika ditolak.
class ShopFacts {
  const ShopFacts(this.ref);
  final Ref ref;

  Future<Map<String, dynamic>> _ask(
    String action,
    Map<String, Object?> item,
  ) async {
    final uid = ref.read(currentUidProvider),
        server = ref.read(ownMyShopsProvider);
    if (uid.isEmpty || server == null) {
      throw const ShopException(ShopProblem.signIn);
    }
    return server.facts(uid, action, item);
  }

  Future<MyHalal> mine(String placeId) async =>
      _mine(await _ask('read', {'id': placeId}));

  /// [answer] null membuang jawapan sendiri.
  Future<MyHalal> tell(String placeId, HalalStatus? answer) async {
    final now =
        _mine(await _ask('halal', {'id': placeId, 'answer': answer?.wire}));
    ref.invalidate(shopHalalProvider(placeId));
    return now;
  }

  /// Kedai terdekat yang belum lengkap. Null jika lokasi tidak dapat dibaca.
  Future<List<ShopGap>?> near() async {
    final here = await hereNow(
      ref.read(locationServiceProvider),
      ref.read(currentUidProvider),
    );
    if (here == null) return null;
    final answer = await _ask('near', {'lat': here.lat, 'lng': here.lng});
    try {
      return [
        for (final row
            in (answer['shops'] as List).cast<Map<String, dynamic>>())
          ShopGap.read(row),
      ];
    } catch (_) {
      throw const ShopException(ShopProblem.tryAgain);
    }
  }
}

final shopFactsProvider = Provider(ShopFacts.new);

String halalProblemKey(Object error) =>
    switch (error is ShopException ? error.problem : null) {
      ShopProblem.signIn => 'halalSignIn',
      ShopProblem.limit => 'halalLimit',
      _ => 'halalFailed',
    };
