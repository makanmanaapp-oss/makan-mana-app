import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../constants/app_constants.dart';

/// Label pilihan; nama wayar sama dengan `VOUCH_TAGS` di pelayan.
enum VouchTag {
  tasty('tasty'),
  worthPrice('worth_price'),
  fast('fast'),
  friendly('friendly'),
  clean('clean');

  const VouchTag(this.wire);
  final String wire;
}

class PlaceVouch {
  const PlaceVouch({required this.recommend, this.tags = const {}});
  final bool recommend;
  final Set<VouchTag> tags;

  static PlaceVouch? fromMap(Map<Object?, Object?>? data) {
    final recommend = data?['recommend'], tags = data?['tags'];
    if (recommend is! bool) return null;
    return PlaceVouch(
      recommend: recommend,
      tags: {
        for (final t in VouchTag.values)
          if (tags is List && tags.contains(t.wire)) t,
      },
    );
  }
}

class VouchStats {
  const VouchStats({this.up = 0, this.down = 0, this.tags = const {}});
  final int up, down;
  final Map<VouchTag, int> tags;

  int get total => up + down;

  /// Peratus hanya bermakna dengan cukup undi. Di bawah had ini paparan
  /// menunjukkan bilangan sebenar, bukan "100%" daripada seorang.
  static const minVotesForPercent = 10;
  int? get percent =>
      total < minVotesForPercent ? null : (up * 100 / total).round();

  static VouchStats fromMap(Map<Object?, Object?>? data) {
    int count(Object? v) => v is num && v.isFinite && v > 0 ? v.floor() : 0;
    final tags = data?['tags'];
    return VouchStats(
      up: count(data?['up']),
      down: count(data?['down']),
      tags: {
        for (final t in VouchTag.values)
          if (tags is Map && count(tags[t.wire]) > 0) t: count(tags[t.wire]),
      },
    );
  }
}

typedef VouchSnapshot = ({PlaceVouch? mine, VouchStats stats});

abstract interface class PlaceVouchRepository {
  Future<VouchSnapshot> read(String uid, String canonicalId);

  /// [vouch] null membuang undi. Memulangkan jumlah baharu daripada pelayan.
  Future<VouchSnapshot> set(String uid, String canonicalId, PlaceVouch? vouch);
}

class CloudPlaceVouchRepository implements PlaceVouchRepository {
  CloudPlaceVouchRepository(this.db);
  final FirebaseFirestore db;
  static const timeout = Duration(seconds: 12);

  /// ID deterministik yang sama dengan `restaurantFollowDocId` di pelayan.
  static String docId(String uid, String canonicalId) {
    String enc(String v) =>
        base64Url.encode(utf8.encode(v)).replaceAll('=', '');
    return 'rf.${enc(uid)}.${enc(canonicalId)}';
  }

  @override
  Future<VouchSnapshot> read(String uid, String canonicalId) async {
    final (mine, stats) = await (
      db.collection('place_vouches').doc(docId(uid, canonicalId)).get(),
      db.collection('place_vouch_stats').doc(canonicalId).get(),
    ).wait.timeout(timeout);
    return (
      mine: PlaceVouch.fromMap(mine.data()),
      stats: VouchStats.fromMap(stats.data()),
    );
  }

  @override
  Future<VouchSnapshot> set(
    String uid,
    String canonicalId,
    PlaceVouch? vouch,
  ) async {
    final res = await FirebaseFunctions.instanceFor(
      region: AppConstants.functionsRegion,
    ).httpsCallable('setPlaceVouch').call<Map<Object?, Object?>>({
      'canonicalPlaceId': canonicalId,
      'recommend': vouch?.recommend,
      'tags': [for (final t in vouch?.tags ?? const <VouchTag>{}) t.wire],
    }).timeout(timeout);
    return (
      mine: PlaceVouch.fromMap(res.data['vouch'] as Map<Object?, Object?>?),
      stats: VouchStats.fromMap(res.data['stats'] as Map<Object?, Object?>?),
    );
  }
}
