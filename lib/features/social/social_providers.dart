import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/own_data/own_cache.dart';
import '../../core/providers.dart';
import '../../core/security/app_check_bootstrap.dart';
import '../../core/services/social_service.dart';
import '../groups/own/own_groups.dart';
import '../saved_places/saved_places_providers.dart' show ownMyShopsProvider;
import 'food_profile.dart';
import 'own/own_social_service.dart';
import 'own/own_threads.dart';
import 'social_time.dart';

/// Threads dalam Supabase sendiri bagi akaun yang sedang log masuk; null jika
/// data sendiri dimatikan, dan Threads dibaca daripada Firebase seperti dahulu.
final ownThreadsProvider = Provider<OwnThreads?>((ref) {
  final shops = ref.watch(ownMyShopsProvider),
      uid = ref.watch(currentUidProvider);
  if (shops == null || uid.isEmpty) return null;
  final threads = OwnThreads(
    uid: uid,
    ask: (action, [item = const {}]) => shops.threads(uid, action, item),
    photos: '${Uri.parse(shops.settings.origin).origin}'
        '/storage/v1/object/public/threads',
    newcomer: () {
      final me = ref.read(authRepositoryProvider).currentUser;
      return {'name': me?.displayName, 'photo': me?.photoURL};
    },
    check: FirebaseAppCheckBootstrap.token,
  );
  _refreshOnResume(ref, threads);
  return threads;
});

/// Grup pada Supabase sendiri, bersama Threads yang memegang dindingnya.
final ownGroupsProvider = Provider<OwnGroups?>((ref) {
  final threads = ref.watch(ownThreadsProvider),
      shops = ref.watch(ownMyShopsProvider);
  if (threads == null || shops == null) return null;
  final groups = OwnGroups(
    threads: threads,
    ask: (action, [item = const {}]) => shops.groups(threads.uid, action, item),
  );
  _refreshOnResume(ref, groups);
  return groups;
});

/// Tiada sambungan hidup: dibaca semula apabila app dibuka semula.
void _refreshOnResume(Ref ref, OwnCache cache) {
  final life = AppLifecycleListener(
      onResume: () => cache.refresh(olderThan: const Duration(minutes: 1)));
  ref.onDispose(() {
    life.dispose();
    cache.dispose();
  });
}

final socialServiceProvider = Provider<SocialService>((ref) {
  final ready = ref.watch(firebaseReadyProvider);
  final own = ref.watch(ownGroupsProvider), shops = ref.watch(ownMyShopsProvider);
  return own == null || shops == null
      ? SocialService(firebaseReady: ready)
      : OwnSocialService(own, (bytes, type) => shops.photo(own.uid, bytes, type),
          firebaseReady: ready);
});

/// Backend tidak pernah naik (Firebase.initializeApp gagal), jadi feed TIADA
/// jawapan — bukan jawapan "tiada siaran".
///
/// Prinsip sama seperti WAVE 3 GATE 3F pada butang Follow: bacaan yang GAGAL
/// bukan jawapan negatif. Dulu penjaga di bawah memulangkan
/// `Stream.value(const [])`, jadi Riverpod melaporkan AsyncData([]) dan skrin
/// memapar keadaan KOSONG ("Belum ada siaran lagi") sedangkan pelayan tidak
/// pernah ditanya.
class FeedBackendUnavailable implements Exception {
  const FeedBackendUnavailable();

  @override
  String toString() => 'FeedBackendUnavailable';
}

/// Strim yang terus gagal — dipakai oleh setiap senarai feed apabila backend
/// tidak tersedia, supaya UI masuk cabang RALAT (dengan Cuba Lagi) dan bukan
/// cabang KOSONG.
Stream<T> _backendUnavailable<T>() =>
    Stream<T>.error(const FeedBackendUnavailable(), StackTrace.current);

/// Strim yang tidak pernah memancar - mengekalkan penyedia dalam keadaan
/// MEMUATKAN sementara kebergantungannya belum selesai. Memulangkan senarai
/// kosong di sini akan memaparkan "anda tidak mengikut sesiapa" seketika
/// kepada seseorang yang sebenarnya mengikut orang.
Stream<T> _stillLoading<T>() => Stream<T>.fromFuture(Completer<T>().future);

/// PRIVASI (Social 1.1): post auto lama ("makan kat ...") yang dicipta
/// tanpa persetujuan/visibility TIDAK lagi dipapar di permukaan awam —
/// hanya penulisnya sendiri boleh nampak. Backend baharu sudah berhenti
/// mencipta post sebegini; backfill Firestore penuh = Social Prompt 8.
bool _legacyAutoHidden(Map<String, dynamic> data, String myUid) =>
    data['type'] == 'auto' &&
    (myUid.isEmpty || data['authorUid'] != myUid);

/// Penapis klien yang sama untuk setiap senarai siaran awam.
bool isListablePost(Map<String, dynamic> data, String myUid) =>
    data['status'] != 'deleted' &&
    data['groupId'] == null &&
    !_legacyAutoHidden(data, myUid);

List<FeedPostData> _listed(List<FeedPostData> posts, String myUid, int max) => [
      for (final post in posts
          .where((post) => isListablePost(post.data, myUid))
          .take(max))
        post,
    ];

/// Beberapa strim siaran menjadi satu, terkini dahulu. Hanya memancar selepas
/// setiap strim menjawab, supaya senarai separuh siap tidak dipapar; satu yang
/// gagal bermaksud senarai itu gagal.
Stream<List<FeedPostData>> mergePostStreams(
    List<Stream<List<FeedPostData>>> streams) {
  if (streams.length == 1) return streams.single;
  final latest = List<List<FeedPostData>?>.filled(streams.length, null);
  final subscriptions = <StreamSubscription<List<FeedPostData>>>[];
  late final StreamController<List<FeedPostData>> out;
  out = StreamController(
    onListen: () {
      for (final (i, stream) in streams.indexed) {
        subscriptions.add(stream.listen((posts) {
          latest[i] = posts;
          if (latest.contains(null)) return;
          out.add([for (final part in latest) ...part!]
            ..sort((a, b) => comparePostRecencyDesc(
                a.data['createdAt'], b.data['createdAt'])));
        }, onError: out.addError));
      }
    },
    onCancel: () => Future.wait(subscriptions.map((s) => s.cancel())),
  );
  return out.stream;
}

/// WAVE 3C — sempadan bacaan kitaran hayat siaran.
///
/// `canReadPostData` dalam firestore.rules kini menolak SEBARANG bacaan
/// bukan-pengarang melainkan status TEPAT 'active' (hidden/deleted/tidak
/// dikenali/tiada = ditolak). Query senarai Firestore GAGAL SEPENUHNYA jika
/// ia boleh memulangkan dokumen yang rules tolak — jadi setiap query senarai
/// BUKAN-PEMILIK di bawah WAJIB membawa kekangan ini. Ini bukan sekadar
/// penapisan UI: tanpa ia, feed akan permission-denied selepas rules Fasa 7.
///
/// Query PEMILIK-SAHAJA (myPostsProvider, profil sendiri) sengaja TIDAK
/// dikekang — pemilik berhak melihat sejarahnya sendiri (rules benarkan), dan
/// penapis client sedia ada yang menyembunyikan 'deleted' kekal.
const kPostStatusActive = 'active';

/// WAVE 3D — sempadan kitaran hayat KOMEN post.
///
/// Rules menolak bacaan bukan-pengarang melainkan status komen TEPAT
/// 'active' (deleted / tidak dikenali / TIADA = ditolak). Query senarai
/// Firestore GAGAL SEPENUHNYA jika ia boleh memulangkan dokumen yang rules
/// tolak — jadi satu komen yang dipadam-sendiri dahulu mematikan SELURUH
/// thread untuk semua orang kecuali pengarang post. Kekangan di bawah itulah
/// yang menutup blocker tersebut.
///
/// Ini BUKAN menu_comments (domain Wave 3C berasingan).
const kCommentStatusActive = 'active';

/// Feed awam (bukan grup), 50 siaran terkini.
/// SP9.2B: query HANYA visibility=='public' — followers_only kini
/// owner-only di rules (query luas akan gagal jika pulangkan doc yang
/// rules tolak). Post soft-deleted ditapis di client.
final publicFeedProvider =
    StreamProvider<List<FeedPostData>>((ref) {
  // Backend tak tersedia = TIADA jawapan, bukan "tiada siaran" (lihat
  // FeedBackendUnavailable). Senarai feed SAHAJA diubah di sini.
  if (!ref.watch(firebaseReadyProvider)) return _backendUnavailable();
  final myUid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (ref.watch(ownThreadsProvider) case final own?) {
    return own.public().map((posts) => _listed(posts, myUid, 50));
  }
  return FirebaseFirestore.instance
      .collection('feed_posts')
      .where('visibility', isEqualTo: 'public')
      // WAVE 3C: kekangan kitaran hayat WAJIB (lihat kPostStatusActive).
      .where('status', isEqualTo: kPostStatusActive)
      .orderBy('createdAt', descending: true)
      .limit(60)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => FeedPostData(id: d.id, data: d.data(), pending: d.metadata.hasPendingWrites))
          .where((p) =>
              p.data['status'] != 'deleted' &&
              p.data['groupId'] == null &&
              !_legacyAutoHidden(p.data, myUid))
          .take(50)
          .toList());
});

/// Feed "Following": siaran daripada pengguna yang saya ikut.
final followingFeedProvider =
    StreamProvider.autoDispose<List<FeedPostData>>((ref) {
  // Backend tak tersedia = TIADA jawapan, bukan "tiada siaran" (lihat
  // FeedBackendUnavailable). Senarai feed SAHAJA diubah di sini.
  if (!ref.watch(firebaseReadyProvider)) return _backendUnavailable();
  if (ref.watch(ownThreadsProvider) case final own?) {
    final myUid = own.uid;
    return own.following().map((posts) => _listed(posts, myUid, 50));
  }
  // Tiga keadaan, tiga jawapan berbeza. `.value` akan MELONTAR pada ralat dan
  // `?? const {}` akan menukar ralat DAN loading menjadi "tidak mengikut
  // sesiapa" - dua dakwaan yang tidak benar.
  final followingAsync = ref.watch(myFollowingIdsProvider);
  if (followingAsync.hasError) return _backendUnavailable();
  final ids = followingAsync.valueOrNull;
  if (ids == null) return _stillLoading();
  if (ids.isEmpty) return Stream.value(const []);
  final myUid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  final authors = ids.toList()..sort();
  // Had `whereIn` ialah 30 orang bagi satu query, jadi yang ke-31 dan
  // seterusnya memerlukan query sendiri; dahulu mereka langsung tidak muncul.
  // SP9.2B: semasa beta, following feed HANYA post public dari orang
  // diikut (followers_only dimatikan → owner-only; query luas gagal).
  Stream<List<FeedPostData>> read(List<String> slice) => FirebaseFirestore
      .instance
      .collection('feed_posts')
      .where('authorUid', whereIn: slice)
      .where('visibility', isEqualTo: 'public')
      // WAVE 3C: kekangan kitaran hayat WAJIB (lihat kPostStatusActive).
      .where('status', isEqualTo: kPostStatusActive)
      .orderBy('createdAt', descending: true)
      .limit(60)
      .snapshots()
      .map((snap) => [
            for (final d in snap.docs)
              if (isListablePost(d.data(), myUid))
                FeedPostData(
                    id: d.id,
                    data: d.data(),
                    pending: d.metadata.hasPendingWrites),
          ]);
  return mergePostStreams([
    for (var i = 0; i < authors.length; i += 30)
      read(authors.skip(i).take(30).toList()),
  ]).map((posts) => posts.take(50).toList());
});

/// Feed "Trending": siaran awam paling banyak like.
final trendingFeedProvider =
    StreamProvider.autoDispose<List<FeedPostData>>((ref) {
  // Backend tak tersedia = TIADA jawapan, bukan "tiada siaran" (lihat
  // FeedBackendUnavailable). Senarai feed SAHAJA diubah di sini.
  if (!ref.watch(firebaseReadyProvider)) return _backendUnavailable();
  final myUid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (ref.watch(ownThreadsProvider) case final own?) {
    return own.top().map((posts) => _listed(posts, myUid, 40));
  }
  // SP9.2B: query visibility=='public' (bukan groupId null) — selari
  // rules; followers_only owner-only tidak dipulangkan.
  return FirebaseFirestore.instance
      .collection('feed_posts')
      .where('visibility', isEqualTo: 'public')
      // WAVE 3C: kekangan kitaran hayat WAJIB (lihat kPostStatusActive).
      .where('status', isEqualTo: kPostStatusActive)
      .orderBy('likeCount', descending: true)
      .limit(50)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => FeedPostData(id: d.id, data: d.data(), pending: d.metadata.hasPendingWrites))
          .where((p) =>
              p.data['status'] != 'deleted' &&
              p.data['groupId'] == null &&
              !_legacyAutoHidden(p.data, myUid) &&
              ((p.data['likeCount'] as num?)?.toInt() ?? 0) > 0)
          .take(40)
          .toList());
});

/// Post saya (My Posts) - termasuk soft-deleted disembunyikan di UI.
final myPostsProvider =
    StreamProvider.autoDispose<List<FeedPostData>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(const []);
  }
  if (ref.watch(ownThreadsProvider) case final own?) return own.person(uid);
  return FirebaseFirestore.instance
      .collection('feed_posts')
      .where('authorUid', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(60)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => FeedPostData(id: d.id, data: d.data(), pending: d.metadata.hasPendingWrites))
          .where((p) => p.data['status'] != 'deleted')
          .toList());
});

/// Siaran awam seseorang (untuk profil makanan orang lain).
final userPublicPostsProvider = StreamProvider.autoDispose
    .family<List<FeedPostData>, String>((ref, targetUid) {
  if (!ref.watch(firebaseReadyProvider) || targetUid.isEmpty) {
    return Stream.value(const []);
  }
  final myUid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (ref.watch(ownThreadsProvider) case final own?) {
    return own.person(targetUid).map((posts) => _listed(posts, myUid, 40));
  }
  final isOwnProfile = myUid.isNotEmpty && myUid == targetUid;
  final base = FirebaseFirestore.instance
      .collection('feed_posts')
      .where('authorUid', isEqualTo: targetUid);
  // SP9.2B: profil ORANG LAIN → HANYA public (followers_only kini
  // owner-only; private/group_only tak pernah bocor). Profil SENDIRI →
  // semua post sendiri bukan-grup (rules benarkan pemilik).
  // WAVE 3C: profil ORANG LAIN = bacaan bukan-pemilik → kekangan kitaran
  // hayat WAJIB. Profil SENDIRI kekal TANPA kekangan: rules benarkan pemilik
  // membaca sejarahnya sendiri (termasuk hidden), dan menapisnya di sini akan
  // menyembunyikan siaran pemilik daripada pemiliknya.
  final query = isOwnProfile
      ? base.where('groupId', isNull: true)
      : base
          .where('visibility', isEqualTo: 'public')
          .where('status', isEqualTo: kPostStatusActive);
  return query
      .orderBy('createdAt', descending: true)
      .limit(60)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => FeedPostData(id: d.id, data: d.data(), pending: d.metadata.hasPendingWrites))
          .where((p) =>
              p.data['status'] != 'deleted' &&
              (isOwnProfile || p.data['groupId'] == null) &&
              !_legacyAutoHidden(p.data, myUid))
          .take(40)
          .toList());
});

/// Komen saya (My Comments) via collection-group.
final myCommentsProvider =
    StreamProvider.autoDispose<List<FeedPostData>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(const []);
  }
  if (ref.watch(ownThreadsProvider) case final own?) return own.replies(uid);
  return FirebaseFirestore.instance
      .collectionGroup('comments')
      .where('authorUid', isEqualTo: uid)
      .limit(60)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => FeedPostData(
                id: d.id,
                data: {
                  ...d.data(),
                  'postId': d.reference.parent.parent?.id ?? '',
                },
                pending: d.metadata.hasPendingWrites,
              ))
          .where((c) => c.data['status'] != 'deleted')
          .toList());
});

/// ISSUE 005 (closeout keselamatan): balasan AWAM seseorang.
/// Senarai datang daripada indeks ID-SAHAJA public_reply_activity yang
/// dikekalkan Cloud Functions (tiada teks - entri basi tidak membocorkan
/// kandungan). Teks komen diambil per-item melalui GET, dan rules GET
/// menyemak induk SEMASA - induk yang bertukar private/hidden/deleted
/// ditolak serta-merta dan item DISKIP.
final userPublicRepliesProvider = StreamProvider.autoDispose
    .family<List<FeedPostData>, String>((ref, targetUid) {
  if (!ref.watch(firebaseReadyProvider) || targetUid.isEmpty) {
    return Stream.value(const []);
  }
  if (ref.watch(ownThreadsProvider) case final own?) {
    return own.replies(targetUid);
  }
  final db = FirebaseFirestore.instance;
  return db
      .collection('public_reply_activity')
      .where('authorUid', isEqualTo: targetUid)
      .where('active', isEqualTo: true)
      .limit(60)
      .snapshots()
      .asyncMap((snap) async {
    final out = <FeedPostData>[];
    for (final e in snap.docs.take(30)) {
      final postId = e.data()['postId'] as String? ?? '';
      final commentId = e.data()['commentId'] as String? ?? '';
      if (postId.isEmpty || commentId.isEmpty) continue;
      try {
        final c = await db
            .collection('feed_posts')
            .doc(postId)
            .collection('comments')
            .doc(commentId)
            .get();
        final d = c.data();
        if (d != null && d['status'] != 'deleted') {
          out.add(FeedPostData(
              id: c.id,
              data: {...d, 'postId': postId},
              pending: c.metadata.hasPendingWrites));
        }
      } catch (_) {
        // GET ditolak rules (induk tidak lagi boleh dibaca) -> skip.
      }
    }
    return out;
  });
});

/// Feed satu grup.
final groupFeedProvider = StreamProvider.autoDispose
    .family<List<FeedPostData>, String>((ref, groupId) {
  if (!ref.watch(firebaseReadyProvider)) return Stream.value(const []);
  if (ref.watch(ownThreadsProvider) case final own?) return own.wall(groupId);
  return FirebaseFirestore.instance
      .collection('feed_posts')
      .where('groupId', isEqualTo: groupId)
      // WAVE 3C: feed grup memulangkan siaran ahli LAIN → kekangan kitaran
      // hayat WAJIB. Ia juga membetulkan kelemahan sedia ada: feed grup tidak
      // pernah menapis siaran yang dipadam/disorok langsung.
      .where('status', isEqualTo: kPostStatusActive)
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => FeedPostData(
              id: d.id, data: d.data(), pending: d.metadata.hasPendingWrites))
          .toList());
});

/// Semua grup komuniti (50 terbaru).
final allGroupsProvider =
    StreamProvider<List<FeedPostData>>((ref) {
  if (!ref.watch(firebaseReadyProvider)) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('groups')
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => FeedPostData(id: d.id, data: d.data(), pending: d.metadata.hasPendingWrites))
          .toList());
});

/// ID grup yang pengguna semasa sertai.
final myGroupIdsProvider = StreamProvider<Set<String>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(const {});
  }
  if (ref.watch(ownGroupsProvider) case final own?) {
    return own.mine().map((ids) => ids.toSet());
  }
  return FirebaseFirestore.instance
      .collectionGroup('members')
      .where('uid', isEqualTo: uid)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => d.reference.parent.parent?.id ?? '')
          .where((id) => id.isNotEmpty)
          .toSet());
});

/// Komen sesebuah post (100 terawal, susunan kronologi).
final commentsProvider = StreamProvider.autoDispose
    .family<List<FeedPostData>, String>((ref, postId) {
  // Pelayan yang tidak menjawab bukan "belum ada komen".
  if (!ref.watch(firebaseReadyProvider)) return _backendUnavailable();
  if (ref.watch(ownThreadsProvider) case final own?) {
    return own.comments(postId);
  }
  return FirebaseFirestore.instance
      .collection('feed_posts')
      .doc(postId)
      .collection('comments')
      // WAVE 3D: kekangan kitaran hayat WAJIB (lihat kCommentStatusActive).
      .where('status', isEqualTo: kCommentStatusActive)
      .orderBy('createdAt', descending: false)
      .limit(100)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => FeedPostData(id: d.id, data: d.data(), pending: d.metadata.hasPendingWrites))
          .where((c) => c.data['status'] != 'deleted')
          .toList());
});

/// Bilangan komen dalam satu bacaan [commentsProvider].
const kCommentsPerRead = 100;

/// Komen selepas [after] apabila perbualan lebih panjang daripada satu bacaan.
final laterCommentsProvider =
    Provider<Future<List<FeedPostData>> Function(String postId, Object after)>(
        (ref) => (postId, after) async {
              if (ref.read(ownThreadsProvider) case final own?) {
                return own.laterComments(postId, after);
              }
              final snap = await FirebaseFirestore.instance
                  .collection('feed_posts')
                  .doc(postId)
                  .collection('comments')
                  .where('status', isEqualTo: kCommentStatusActive)
                  .orderBy('createdAt', descending: false)
                  .startAfter([after])
                  .limit(kCommentsPerRead)
                  .get()
                  .timeout(const Duration(seconds: 12));
              return [
                for (final d in snap.docs)
                  FeedPostData(id: d.id, data: d.data()),
              ];
            });

/// Dokumen users/{uid} penuh pengguna semasa (nama, username, photoUrl).
final myUserDocProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(null);
  }
  final doc = FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((snap) => snap.data());
  final own = ref.watch(ownThreadsProvider);
  return own == null ? doc : withOwnProfile(doc, own.profile(uid));
});

/// Rekod akaun masih pada Firebase, tetapi nama, @nama dan gambar yang
/// dipapar ialah yang ada dalam Threads sendiri.
Stream<Map<String, dynamic>?> withOwnProfile(
  Stream<Map<String, dynamic>?> account,
  Stream<FoodProfile> profile,
) =>
    Stream.multi((out) {
      (Map<String, dynamic>?,)? doc;
      FoodProfile? me;
      void emit() {
        final now = doc?.$1, mine = me;
        if (doc == null) return;
        out.add(now == null || mine == null || !mine.exists
            ? now
            : {
                ...now,
                'displayName': mine.displayName,
                'username': mine.username,
                'photoUrl': mine.photoUrl,
                'avatarPreset': mine.avatarPreset,
              });
      }

      final subscriptions = [
        account.listen((value) {
          doc = (value,);
          emit();
        }, onError: out.addError),
        profile.listen((value) {
          me = value;
          emit();
          // Nama lama masih boleh dipapar.
        }, onError: (_) {}),
      ];
      out.onCancel = () => Future.wait(subscriptions.map((s) => s.cancel()));
    });

/// Nama paparan pengguna semasa (untuk komen).
final myDisplayNameProvider = StreamProvider<String>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value('Foodie');
  }
  if (ref.watch(ownThreadsProvider) case final own?) {
    return own.profile(uid).map((me) => me.displayName).distinct();
  }
  return FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((snap) {
    final name = snap.data()?['displayName'] as String?;
    if (name != null && name.isNotEmpty) return name;
    final email = snap.data()?['email'] as String? ?? '';
    return email.contains('@') ? email.split('@')[0] : 'Foodie';
  });
});

/// Nama yang ditulis pada ulasan dalam Supabase sendiri. Tidak pernah diambil
/// daripada email: "Foodie" jika pengguna belum memilih nama.
final myPublicNameProvider = FutureProvider.autoDispose<String>((ref) async {
  final uid = ref.watch(currentUidProvider);
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) return '';
  try {
    if (ref.watch(ownThreadsProvider) case final own?) {
      final me = await own.profile(uid).first;
      return me.exists && me.displayName != 'Foodie' ? me.displayName : '';
    }
    final me = await FirebaseFirestore.instance.doc('users/$uid').get();
    return (me.data()?['displayName'] as String? ?? '').trim();
  } catch (_) {
    return '';
  }
});

/// Social Prompt 3: "Tak berminat" — post yang pengguna sorok.
/// Pilihan LOKAL sesi sahaja (tiada tulisan backend); kad runtuh kepada
/// tile kecil dengan butang buat asal. Reset bila app dilancar semula.
final hiddenPostIdsProvider =
    StateProvider<Set<String>>((ref) => const {});

/// Pembalut ringkas dokumen Firestore (id + data).
///
/// [pending]: `snapshot.metadata.hasPendingWrites` — benar hanya untuk tulisan
/// optimistik pengguna sendiri yang serverTimestamp-nya belum diselesaikan.
/// Digunakan supaya post BAHARU papar "baru tadi" manakala post lama/hilang
/// TIDAK (lihat [relativePostTime]).
class FeedPostData {
  const FeedPostData({
    required this.id,
    required this.data,
    this.pending = false,
  });

  final String id;
  final Map<String, dynamic> data;
  final bool pending;
}

/// One shared, lightweight clock for all live social timestamps.
///
/// Riverpod keeps one subscription while any social surface watches it, so a
/// feed of hundreds of cards never creates hundreds of timers. The immediate
/// value still comes from DateTime.now() at render time; this stream only asks
/// active labels to recalculate roughly once per minute.
final socialClockProvider = StreamProvider.autoDispose<DateTime>((ref) {
  return Stream<DateTime>.periodic(
    const Duration(minutes: 1),
    (_) => DateTime.now(),
  );
});

/// QA-DEV17: undi SENDIRI pengguna pada feed poll (feed_posts/{postId}/
/// pollVotes/{uid}). Berkunci postId (bukan groupId/pollId). Rules benarkan
/// baca undi sendiri sahaja. AutoDispose → dilupus bila kad poll tak ditonton;
/// batal semula selepas undi/log keluar/padam melalui aliran Firestore.
final feedPollVoteProvider =
    StreamProvider.autoDispose.family<String?, String>((ref, postId) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty || postId.isEmpty) {
    return Stream.value(null);
  }
  if (ref.watch(ownThreadsProvider) case final own?) {
    return own.myVote(postId);
  }
  return FirebaseFirestore.instance
      .collection('feed_posts')
      .doc(postId)
      .collection('pollVotes')
      .doc(uid)
      .snapshots()
      .map((snap) =>
          snap.exists ? (snap.data()?['optionKey'] as String?) : null);
});
