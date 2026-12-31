import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/own_data/shop_submission.dart';
import '../../core/providers.dart';
import '../../core/services/location_service.dart';
import '../badges/badge_nudges.dart';
import '../saved_places/saved_places_providers.dart';

/// Kenapa pelayan percaya penulis pernah makan di situ.
enum ReviewProof { checkin, meal, delivery }

enum ReviewStatus { shown, waiting, hidden }

T _named<T extends Enum>(List<T> values, Object? name) =>
    values.byName(name as String);

/// Satu ulasan orang (atau diri sendiri) untuk sebuah kedai.
@immutable
class ShopReview {
  const ShopReview({
    required this.id,
    required this.author,
    required this.rating,
    required this.proof,
    required this.at,
    this.words = '',
    this.mine = false,
    this.place = '',
    this.reports = 0,
  });

  factory ShopReview.read(Map<String, dynamic> row) => ShopReview(
        id: row['id'] as String,
        author: row['author'] as String,
        rating: (row['rating'] as num).toInt(),
        words: row['words'] as String? ?? '',
        proof: _named(ReviewProof.values, row['proof']),
        at: DateTime.parse(row['at'] as String).toLocal(),
        mine: row['mine'] == true,
        place: row['place'] as String? ?? '',
        reports: (row['reports'] as num?)?.toInt() ?? 0,
      );

  final String id, author, words;
  final int rating;
  final ReviewProof proof;
  final DateTime at;
  final bool mine;

  /// Untuk senarai semakan pentadbir sahaja.
  final String place;
  final int reports;
}

/// Ulasan sendiri, termasuk yang belum atau tidak dipaparkan.
typedef MyReview = ({
  int rating,
  String words,
  ReviewProof proof,
  ReviewStatus status,
});

/// Apa yang seorang pengguna nampak dan boleh buat pada sebuah kedai.
@immutable
class ShopReviews {
  const ShopReviews({
    this.mine,
    this.readyAt,
    this.count = 0,
    this.average,
    this.reviews = const [],
  });

  factory ShopReviews.read(Map<String, dynamic> answer) {
    try {
      final mine = answer['mine'] as Map<String, dynamic>?;
      final readyIn = answer['ready_in'] as num?;
      return ShopReviews(
        mine: mine == null
            ? null
            : (
                rating: (mine['rating'] as num).toInt(),
                words: mine['words'] as String? ?? '',
                proof: _named(ReviewProof.values, mine['proof']),
                status: _named(ReviewStatus.values, mine['status']),
              ),
        readyAt: readyIn == null
            ? null
            : DateTime.now().add(Duration(seconds: readyIn.toInt())),
        count: (answer['count'] as num).toInt(),
        average: (answer['average'] as num?)?.toDouble(),
        reviews: readAll(answer),
      );
    } catch (_) {
      throw const ShopException(ShopProblem.tryAgain);
    }
  }

  static List<ShopReview> readAll(Map<String, dynamic> answer) => [
        for (final row
            in (answer['reviews'] as List).cast<Map<String, dynamic>>())
          ShopReview.read(row),
      ];

  final MyReview? mine;

  /// Bila borang dibuka; null jika belum check-in (atau check-in sudah luput).
  final DateTime? readyAt;
  final int count;
  final double? average;
  final List<ShopReview> reviews;
}

/// Ulasan sebuah kedai pada peta kita. Ralat [ShopProblem.unavailable] bermakna
/// kedai itu tiada pada peta.
final shopReviewsProvider = FutureProvider.autoDispose
    .family<ShopReviews, String>((ref, placeId) async {
  final uid = ref.watch(currentUidProvider),
      server = ref.watch(ownMyShopsProvider);
  if (uid.isEmpty || server == null) {
    throw const ShopException(ShopProblem.signIn);
  }
  return ShopReviews.read(await server.reviews(uid, 'of', {'id': placeId}));
});

/// Ulasan yang menunggu keputusan pentadbir.
final waitingReviewsProvider =
    FutureProvider.autoDispose<List<ShopReview>>((ref) async {
  final uid = ref.watch(currentUidProvider),
      server = ref.watch(ownMyShopsProvider);
  if (uid.isEmpty || server == null) return const [];
  return ShopReviews.readAll(await server.reviews(uid, 'waiting'));
});

/// Lokasi telefon sekarang. Null jika hanya lokasi lama yang ada: ulasan tidak
/// boleh bergantung pada tempat orang itu berada pagi tadi.
Future<({double lat, double lng})?> hereNow(
  LocationService service,
  String uid,
) async {
  final here = await service.getPosition(uid: uid);
  if (here == null ||
      (service.lastSource != LocationSource.live &&
          DateTime.now().difference(here.timestamp) >
              const Duration(minutes: 10))) {
    return null;
  }
  return (lat: here.latitude, lng: here.longitude);
}

/// Semua yang mengubah ulasan. Setiap satu melontar [ShopException] jika
/// ditolak, dan menyegarkan ulasan kedai itu jika berjaya.
class ShopReviewActions {
  const ShopReviewActions(this.ref);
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
    return server.reviews(uid, action, item);
  }

  /// Null jika lokasi tidak dapat dibaca.
  Future<({double lat, double lng})?> _here() =>
      hereNow(ref.read(locationServiceProvider), ref.read(currentUidProvider));

  /// False jika lokasi tidak dapat dibaca.
  Future<bool> checkIn(String placeId) async {
    final here = await _here();
    if (here == null) return false;
    await _ask('arrive', {'id': placeId, 'lat': here.lat, 'lng': here.lng});
    ref.invalidate(shopReviewsProvider(placeId));
    return true;
  }

  /// Null jika lokasi diperlukan tetapi tidak dapat dibaca.
  Future<MyReview?> write(
    String placeId, {
    required int rating,
    required String words,
    required String author,
    required ReviewProof proof,

    /// Mengubah ulasan sendiri tidak memerlukan lokasi.
    bool change = false,
  }) async {
    final needsPlace = proof == ReviewProof.checkin && !change;
    final here = needsPlace ? await _here() : null;
    if (needsPlace && here == null) return null;
    final now = ShopReviews.read(await _ask('write', {
      'id': placeId,
      'rating': rating,
      'words': words,
      'author': author,
      'proof': proof.name,
      if (here != null) ...{'lat': here.lat, 'lng': here.lng},
    }));
    ref.invalidate(shopReviewsProvider(placeId));
    ref.read(badgeNudgesProvider).add(const {BadgeSource.own});
    return now.mine;
  }

  Future<void> remove(String placeId) async {
    await _ask('remove', {'id': placeId});
    ref.invalidate(shopReviewsProvider(placeId));
  }

  Future<void> report(String placeId, ShopReview review) async {
    await _ask('report', {'id': review.id});
    ref.invalidate(shopReviewsProvider(placeId));
  }

  Future<void> decide(ShopReview review, {required bool show}) async {
    await _ask('decide', {'id': review.id, 'show': show});
    ref.invalidate(waitingReviewsProvider);
  }
}

final shopReviewActionsProvider = Provider(ShopReviewActions.new);

/// Ayat yang jujur untuk setiap penolakan.
String reviewProblemKey(Object error) =>
    switch (error is ShopException ? error.problem : null) {
      ShopProblem.far => 'shopReviewFar',
      ShopProblem.early => 'shopReviewEarly',
      ShopProblem.limit => 'shopReviewLimit',
      ShopProblem.signIn => 'shopReviewSignIn',
      _ => 'postFailed',
    };
