/// Siaran yang lebih lama daripada 50 teratas, dibaca sehelai demi sehelai.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../food_profile.dart';
import '../social_providers.dart';

class PostPage {
  const PostPage(this.posts, this.next);

  final List<FeedPostData> posts;

  /// Masa untuk mula membaca halaman seterusnya; null jika sudah habis.
  final Timestamp? next;
}

/// Baca siaran awam bermula daripada [from] ke belakang. [authors] mengehadkan
/// kepada orang tertentu. Melontar jika pelayan tidak menjawab.
typedef PostPageReader = Future<PostPage> Function({
  Timestamp? from,
  required int limit,
  List<String> authors,
});

/// Had `whereIn` Firestore.
const _authorsPerQuery = 30;

final postPageReaderProvider = Provider<PostPageReader>((ref) {
  final ready = ref.watch(firebaseReadyProvider);
  final myUid = ref.watch(currentUidProvider);
  final own = ref.watch(ownThreadsProvider);
  return ({from, required limit, authors = const []}) async {
    if (!ready) throw const FeedBackendUnavailable();
    if (own != null) {
      return own.older(from: from, limit: limit, following: authors.isNotEmpty);
    }
    Future<QuerySnapshot<Map<String, dynamic>>> read(List<String> slice) async {
      // Indeks sedia ada: (visibility, status, createdAt) dan
      // (authorUid, visibility, status, createdAt).
      var q = FirebaseFirestore.instance
          .collection('feed_posts')
          .where('visibility', isEqualTo: 'public')
          .where('status', isEqualTo: kPostStatusActive);
      if (slice.isNotEmpty) q = q.where('authorUid', whereIn: slice);
      q = q.orderBy('createdAt', descending: true);
      // startAt, bukan startAfter: siaran pada saat yang sama tidak tercicir.
      if (from != null) q = q.startAt([from]);
      final snap =
          await q.limit(limit).get().timeout(const Duration(seconds: 12));
      // Kosong daripada simpanan telefon bermaksud belum tahu, bukan tiada.
      if (snap.docs.isEmpty && snap.metadata.isFromCache) {
        throw const FeedBackendUnavailable();
      }
      return snap;
    }

    final snaps = await Future.wait([
      if (authors.isEmpty)
        read(const [])
      else
        for (var i = 0; i < authors.length; i += _authorsPerQuery)
          read(authors.skip(i).take(_authorsPerQuery).toList()),
    ]);
    return mergePostPages([
      for (final snap in snaps)
        (
          full: snap.docs.length >= limit,
          posts: [
            for (final d in snap.docs) FeedPostData(id: d.id, data: d.data())
          ],
        ),
    ], from: from, myUid: myUid);
  };
});

/// Gabungkan jawapan beberapa pertanyaan. Pertanyaan yang belum habis hanya
/// lengkap sehingga siaran terakhirnya, jadi yang lebih lama daripada itu
/// dibaca semula kemudian supaya susunan masa tidak berlubang.
PostPage mergePostPages(
  List<({bool full, List<FeedPostData> posts})> parts, {
  Timestamp? from,
  String myUid = '',
}) {
  Timestamp? next;
  for (final part in parts) {
    if (!part.full || part.posts.isEmpty) continue;
    final last = part.posts.last.data['createdAt'];
    if (last is Timestamp && (next == null || last.compareTo(next) > 0)) {
      next = last;
    }
  }
  final posts = [
    for (final part in parts)
      for (final p in part.posts)
        if (isListablePost(p.data, myUid))
          if (p.data['createdAt'] case final Timestamp at
              when next == null || at.compareTo(next) >= 0)
            p,
  ]..sort((a, b) => (b.data['createdAt'] as Timestamp)
      .compareTo(a.data['createdAt'] as Timestamp));
  // Semua siaran pada saat yang sama: berhenti daripada berpusing di situ.
  return PostPage(posts, next == from ? null : next);
}

class OlderPostsState {
  const OlderPostsState({
    this.posts = const [],
    this.read = 0,
    this.busy = false,
    this.failed = false,
    this.done = false,
  });

  final List<FeedPostData> posts;

  /// Berapa kali halaman dibaca.
  final int read;
  final bool busy, failed, done;

  OlderPostsState _with({bool busy = false, bool failed = false}) =>
      OlderPostsState(
          posts: posts, read: read, busy: busy, failed: failed, done: done);
}

/// Siaran lama yang sudah dimuat bagi satu senarai.
class OlderPosts extends StateNotifier<OlderPostsState> {
  OlderPosts(this._read, {this.authors = const [], this.alive = true})
      : super(const OlderPostsState());

  final PostPageReader _read;
  final List<String> authors;

  /// Palsu jika senarai ini tiada apa untuk dibaca.
  final bool alive;
  Timestamp? _next;
  int _generation = 0;

  /// [after] ialah siaran terakhir yang sudah dipapar; hanya halaman pertama
  /// memerlukannya. Panggilan semasa sedang memuat atau selepas habis diabaikan.
  Future<void> more({FeedPostData? after, int limit = 40}) async {
    if (state.busy || state.done || !alive) return;
    final mine = _generation;
    final at = after?.data['createdAt'];
    final from = _next ?? (at is Timestamp ? at : null);
    state = state._with(busy: true);
    try {
      final page = await _read(from: from, limit: limit, authors: authors);
      if (!mounted || mine != _generation) return;
      final known = {for (final p in state.posts) p.id};
      _next = page.next;
      state = OlderPostsState(
        posts: [
          ...state.posts,
          for (final p in page.posts)
            if (known.add(p.id)) p,
        ],
        read: state.read + 1,
        done: page.next == null,
      );
    } catch (_) {
      if (mounted && mine == _generation) state = state._with(failed: true);
    }
  }

  void reset() {
    _generation++;
    _next = null;
    state = const OlderPostsState();
  }
}

/// Semua siaran awam. Dikongsi oleh "Untuk Anda", "Berdekatan" dan carian, jadi
/// siaran yang sudah dibaca tidak dibaca dua kali.
final olderPublicPostsProvider =
    StateNotifierProvider<OlderPosts, OlderPostsState>(
        (ref) => OlderPosts(ref.watch(postPageReaderProvider)));

/// Siaran orang yang saya ikut.
final olderFollowingPostsProvider =
    StateNotifierProvider.autoDispose<OlderPosts, OlderPostsState>((ref) {
  final ids = ref.watch(myFollowingIdsProvider).valueOrNull ?? const {};
  return OlderPosts(
    ref.watch(postPageReaderProvider),
    authors: ids.toList()..sort(),
    alive: ids.isNotEmpty,
  );
});

/// Siaran awam yang sudah ada pada telefon: yang terkini dan yang lama.
List<FeedPostData> joinPosts(
    List<FeedPostData> fresh, List<FeedPostData> older) {
  final seen = <String>{};
  return [
    for (final p in fresh.followedBy(older))
      if (seen.add(p.id)) p,
  ];
}
