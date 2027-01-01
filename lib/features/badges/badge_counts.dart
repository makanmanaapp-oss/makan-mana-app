import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/widgets/food_badge.dart';
import '../saved_places/saved_places_providers.dart';
import '../social/social_providers.dart' show ownThreadsProvider;
import 'badge_nudges.dart';

typedef BadgeDoc = Map<String, dynamic>;

/// Waktu Malaysia. Jam telefon boleh ditukar; masa pelayan tidak.
DateTime? _malaysia(Object? value) => switch (value) {
      final Timestamp t => t.toDate().toUtc().add(const Duration(hours: 8)),
      _ => null,
    };

bool _live(BadgeDoc d) => (d['status'] ?? 'active') != 'deleted';

/// Kiraan daripada siaran sendiri. [visited] ialah kedai "Pernah pergi".
Map<BadgeArt, int> countPosts(
    String uid, Iterable<BadgeDoc> posts, Set<String> visited) {
  final shops = {...visited}, nights = <DateTime>{}, mornings = <DateTime>{};
  var photos = 0, likes = 0;
  for (final post in posts.where(_live)) {
    // Threads sendiri memberi bilangannya sahaja, bukan siapa.
    if (post['likes'] case final int n) {
      likes += n;
    } else if (post['likedBy'] case final List<Object?> by) {
      likes += by.toSet().difference({uid}).length;
    }
    if (post['photos'] case final int n) {
      if (n > 0) photos++;
    } else if (post['imageUrls'] case [_, ...]) {
      photos++;
    } else if (post['imageUrl'] case final String url when url.isNotEmpty) {
      photos++;
    }
    if (post['type'] != 'checkin') continue;
    final id = post['placeId'], name = post['placeName'];
    if (id is String && id.isNotEmpty) {
      shops.add(id);
    } else if (name is String && name.trim().isNotEmpty) {
      shops.add('nama:${name.trim().toLowerCase()}');
    }
    final at = _malaysia(post['createdAt']);
    if (at == null) continue;
    final day = DateTime.utc(at.year, at.month, at.day);
    if (at.hour < 5) nights.add(day);
    if (at.hour >= 5 && at.hour < 9) mornings.add(day);
  }
  return {
    BadgeArt.kakiMakan: shops.length,
    BadgeArt.kelawarMakan: nights.length,
    BadgeArt.ayamBerkokok: mornings.length,
    BadgeArt.kameraDulu: photos,
    BadgeArt.kataOrangSedap: likes,
  };
}

/// Siaran orang lain yang pernah dikomen; [mine] ialah siaran sendiri.
int countCommentedPosts(
        Iterable<({String post, BadgeDoc data})> comments, Set<String> mine) =>
    {
      for (final c in comments)
        if (_live(c.data) && c.post.isNotEmpty && !mine.contains(c.post)) c.post
    }.length;

/// Bil yang sudah selesai dan memang dikongsi dengan orang lain.
int countSettledBills(Iterable<BadgeDoc> bills) => bills
    .where((b) =>
        b['status'] == 'settled' &&
        ((b['participants'] as List?)?.length ?? 0) >= 2)
    .length;

int countSpendingDays(Iterable<BadgeDoc> expenses) => {
      for (final e in expenses)
        if (e['dateKey'] case final String day when day.isNotEmpty) day
    }.length;

/// Kira semula [sources] untuk [uid]. Sumber yang gagal dibaca tidak disertakan,
/// jadi kiraan lama pada pelayan kekal.
typedef BadgeFacts = Future<Map<BadgeArt, int>> Function(
    String uid, Set<BadgeSource> sources);

final badgeFactsProvider = Provider<BadgeFacts>((ref) => (uid, sources) async {
      if (!ref.read(firebaseReadyProvider) || uid.isEmpty) return const {};
      final db = FirebaseFirestore.instance;
      Future<List<QueryDocumentSnapshot<BadgeDoc>>> read(
              Query<BadgeDoc> query) async =>
          (await query.get().timeout(const Duration(seconds: 15))).docs;
      List<BadgeDoc> data(List<QueryDocumentSnapshot<BadgeDoc>> docs) =>
          [for (final d in docs) d.data()];

      final counts = <BadgeArt, int>{};
      Future<void> of(BadgeSource source,
          Future<Map<BadgeArt, int>> Function() count) async {
        if (!sources.contains(source)) return;
        try {
          counts.addAll(await count());
        } catch (e) {
          debugPrint('MakanMana: kiraan badge ${source.name} gagal: $e');
        }
      }

      // Siaran dalam grup masih pada Firebase; yang lain ada dalam Threads
      // sendiri, termasuk yang dibawa dari sana.
      final own = ref.read(ownThreadsProvider);
      late final ours = own?.tally();
      // Komen perlu tahu siaran mana milik sendiri.
      late final posts = read(db
              .collection('feed_posts')
              .where('authorUid', isEqualTo: uid)
              .orderBy('createdAt', descending: true)
              .limit(300))
          .then((docs) => [
                for (final d in docs)
                  if (own == null || d.data()['groupId'] != null) d,
              ]);
      await Future.wait([
        of(BadgeSource.posts, () async {
          final visited = await (ref
                  .read(visitedPlacesStoreProvider)
                  ?.visited(uid)
                  .first
                  .timeout(const Duration(seconds: 15)) ??
              Future.value(const <String>{}));
          return countPosts(
              uid, [...?(await ours)?.posts, ...data(await posts)], visited);
        }),
        of(BadgeSource.comments, () async {
          final comments = await read(db
              .collectionGroup('comments')
              .where('authorUid', isEqualTo: uid)
              .limit(500));
          final mine = {for (final p in await posts) p.id};
          return {
            BadgeArt.rajinSembang: countCommentedPosts([
              for (final c in comments)
                if (own == null ||
                    c.data()['parentVisibility'] == 'group_only')
                  (post: c.reference.parent.parent?.id ?? '', data: c.data()),
            ], mine) +
                ((await ours)?.commented ?? 0),
          };
        }),
        of(
            BadgeSource.bills,
            () async => {
                  BadgeArt.adilTongTong: countSettledBills(data(await read(db
                      .collection('group_bills')
                      .where('participantUids', arrayContains: uid)
                      .orderBy('createdAt', descending: true)
                      .limit(100)))),
                }),
        of(
            BadgeSource.spending,
            () async => {
                  BadgeArt.jimatBijak: countSpendingDays(data(await read(db
                      .collection('meal_expenses')
                      .where('userId', isEqualTo: uid)
                      .limit(1000)))),
                }),
        of(
            BadgeSource.reviews,
            () async => {
                  BadgeArt.lidahJujur: (await db
                              .collection('place_reviews')
                              .where('authorUid', isEqualTo: uid)
                              .where('status', isEqualTo: 'approved')
                              .count()
                              .get()
                              .timeout(const Duration(seconds: 15)))
                          .count ??
                      0,
                }),
      ]);
      return counts;
    });
