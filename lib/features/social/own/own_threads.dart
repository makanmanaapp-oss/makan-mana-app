/// Threads dalam Supabase MakanMana sendiri, untuk seorang pengguna.
///
/// Pelayan (`own_data_threads_v1`) menentukan apa yang boleh dilihat dan diubah.
/// Di sini jawapannya disimpan dalam ingatan supaya setiap skrin menunjukkan
/// perkara yang sama: satu suka mengubah kad itu di mana-mana ia kelihatan.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/foundation.dart';

import '../../../core/own_data/shop_submission.dart';
import '../food_profile.dart';
import '../social_providers.dart' show FeedPostData;
import '../threads/thread_pages.dart' show PostPage;

typedef ThreadsAsk = Future<Map<String, dynamic>> Function(String action,
    [Map<String, Object?> item]);

/// Siapa yang saya ikut, sekat, senyapkan, dan siaran yang saya simpan.
typedef MyThreads = ({
  Set<String> following,
  Set<String> blocked,
  Set<String> muted,
  Set<String> saved,
});

class ThreadNotice {
  const ThreadNotice(
      this.id, this.kind, this.actor, this.postId, this.at, this.seen);

  /// like, follow, comment, reply, repost atau quote.
  final String id, kind, actor;
  final String? postId;
  final DateTime at;
  final bool seen;
}

/// Siaran, komen atau orang yang dilaporkan, seperti yang dilihat pentadbir.
class ReportedThread {
  ReportedThread._(Map<String, dynamic> r, String Function(String) photo)
      : kind = r['kind'] as String,
        id = r['id'] as String,
        postId = r['post_id'] as String? ?? '',
        author = r['author'] as String,
        text = r['text'] as String,
        photos = [for (final p in r['photos'] as List) photo(p as String)],
        reports = r['reports'] as int,
        reasons = (r['reasons'] as List).cast<String>(),
        hidden = r['hidden'] == true;

  /// post, comment atau person.
  final String kind;
  final String id, postId, author, text;
  final List<String> photos, reasons;
  final int reports;

  /// Sudah hilang daripada suapan kerana tiga orang melaporkannya.
  final bool hidden;
}

/// Siaran grup masih pada Firebase bersama grupnya. ID yang pernah dibaca dari
/// sana dicatat di sini, supaya suka dan komen pergi ke tempat yang betul.
final groupPostIds = <String>{};

/// Banyak kad yang meminta perkara yang sama serentak menjadi satu pertanyaan.
class _Together {
  _Together(this._ask);

  final Future<void> Function(List<String> ids) _ask;
  var _wanted = <String>{};
  Future<void>? _next;

  Future<void> add(String id) {
    _wanted.add(id);
    return _next ??= Future(() async {
      final ids = _wanted.toList();
      _wanted = {};
      _next = null;
      for (var i = 0; i < ids.length; i += 100) {
        await _ask(ids.skip(i).take(100).toList());
      }
    });
  }
}

class OwnThreads {
  OwnThreads({
    required this.uid,
    required this.ask,
    required this.photos,
    this.newcomer = _nobody,
    this.check = _none,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final String uid;
  final ThreadsAsk ask;

  /// Alamat simpanan gambar; laluan gambar disambung selepasnya.
  final String photos;

  /// Nama dan gambar daripada log masuk, hanya untuk orang yang belum ada nama
  /// di sini.
  final Map<String, Object?> Function() newcomer;

  /// Bukti App Check, diperlukan hanya untuk membawa siaran lama.
  final Future<String?> Function() check;
  final DateTime Function() _now;

  static Future<String?> _none() async => null;
  static Map<String, Object?> _nobody() => const {};

  /// Cukup untuk beberapa skrin yang dibuka serentak berkongsi satu jawapan.
  static const _together = Duration(seconds: 2);
  static const _personLasts = Duration(minutes: 10);

  final _changes = StreamController<void>.broadcast(sync: true);
  final _posts = <String, FeedPostData>{};
  final _gone = <String>{};
  final _people = <String, FoodProfile>{};
  final _asked = <String, DateTime>{};
  final _lists = <String, List<String>>{};
  final _comments = <String, List<FeedPostData>>{};
  MyThreads? _mine;
  List<ThreadNotice>? _notices;
  final _read = <String>{};

  /// Yang sedang dipapar, dan cara membacanya semula.
  final _shown = <String, (int, Future<void> Function())>{};
  final _loading = <String, Future<void>>{};
  final _loaded = <String, DateTime>{};
  bool _brought = false;

  void dispose() => unawaited(_changes.close());

  void _tell() {
    if (!_changes.isClosed) _changes.add(null);
  }

  // ---------------------------------------------------------------- membaca

  Stream<List<FeedPostData>> public() => _list('public', {'kind': 'public'});
  Stream<List<FeedPostData>> following() =>
      _list('following', {'kind': 'following'});
  Stream<List<FeedPostData>> top() => _list('top', {'kind': 'top'});
  Stream<List<FeedPostData>> person(String id) =>
      _list('person:$id', {'kind': 'person', 'id': id});
  Stream<List<FeedPostData>> saved() => _list('saved', {'kind': 'saved'});

  Stream<List<FeedPostData>> _list(String key, Map<String, Object?> item) =>
      _watch(key, () {
        if (_lists[key] case final ids?) {
          return [
            for (final id in ids)
              if (_posts[id] case final post?) post,
          ];
        }
        return null;
      }, () async {
        final answer = _take(await ask('feed', {...item, 'limit': 60}));
        _lists[key] = _ids(answer, 'posts');
        _tell();
      });

  /// Null jika siaran itu tiada, sudah dipadam, atau bukan untuk saya.
  Stream<FeedPostData?> post(String id) => _watch<(FeedPostData?,)>(
        'post:$id',
        () => _posts[id] != null
            ? (_posts[id],)
            : _gone.contains(id)
                ? (null,)
                : null,
        // Suapan yang baru dibaca sudah membawa siaran ini.
        () => _fresh('of:$id', _together * 15)
            ? Future.value()
            : _askPosts.add(id),
      ).map((post) => post.$1);

  late final _askPosts = _Together((ids) async {
    final answer = _take(await ask('post', {'ids': ids}));
    final found = _ids(answer, 'posts').toSet();
    for (final id in ids) {
      if (found.contains(id)) continue;
      _posts.remove(id);
      _gone.add(id);
    }
    _tell();
  });

  Stream<String?> myVote(String id) =>
      post(id).map((post) => post?.data['myVote'] as String?).distinct();

  /// Seratus komen pertama, yang lama dahulu.
  Stream<List<FeedPostData>> comments(String postId) =>
      _watch('comments:$postId', () => _comments[postId], () async {
        final first = await _commentsFrom(postId, null);
        _comments[postId] = first;
        _tell();
      });

  Future<List<FeedPostData>> laterComments(String postId, Object after) =>
      _commentsFrom(postId, after is Timestamp ? _wire(after) : null);

  Future<List<FeedPostData>> _commentsFrom(String id, String? after) async {
    final answer = _take(
        await ask('comments', {'id': id, if (after != null) 'after': after}));
    return [for (final c in _maps(answer['comments'])) _comment(c)];
  }

  /// Komen seseorang, yang baharu dahulu.
  Stream<List<FeedPostData>> replies(String id) =>
      _watch('replies:$id', () => _comments['by:$id'], () async {
        final answer = _take(await ask('replies', {'id': id}));
        _comments['by:$id'] = [
          for (final c in _maps(answer['comments'])) _comment(c)
        ];
        _tell();
      });

  Stream<FoodProfile> profile(String id) =>
      _watch('of:$id:profile', () => _people[id], () => _person(id));

  Future<void> _person(String id) =>
      _fresh('who:$id', _personLasts) ? Future.value() : _askPeople.add(id);

  late final _askPeople = _Together((ids) async {
    _take(await ask('people', {'ids': ids}));
    for (final id in ids) {
      _asked['who:$id'] = _now();
      // Ditanya dan tiada: akaun itu belum ada di sini, atau sudah dipadam.
      _people[id] ??= FoodProfile.fromMap(id, null);
    }
    _tell();
  });

  Stream<List<String>> followers(String id) => _people2(id, 'followers');
  Stream<List<String>> followed(String id) => _people2(id, 'following');

  Stream<List<String>> _people2(String id, String way) =>
      _watch('$way:$id', () => _lists['$way:$id'], () async {
        final answer = _take(await ask('follows', {'id': id, 'way': way}));
        _lists['$way:$id'] = (answer['ids'] as List).cast<String>();
        _tell();
      });

  /// Setiap perubahan di telefon ini sudah dijawab dengan senarai baharu, jadi
  /// ia tidak dibaca lagi bagi setiap profil yang dibuka.
  Stream<MyThreads> mine() =>
      _watch('mine', () => _mine, _start, lasts: const Duration(minutes: 5));

  Stream<List<ThreadNotice>> notices() =>
      _watch('notices', () => _notices, () async {
        final answer = _take(await ask('notices'));
        _notices = [
          for (final n in _maps(answer['notices']))
            ThreadNotice(
              n['id'] as String,
              n['kind'] as String,
              n['actor'] as String,
              n['post_id'] as String?,
              DateTime.parse(n['at'] as String).toLocal(),
              n['seen'] == true || _read.contains(n['id']),
            ),
        ];
        _tell();
      });

  Future<List<String>> find(String term) async =>
      (_take(await ask('find', {'term': term}))['ids'] as List).cast<String>();

  Future<String?> named(String username) async =>
      (await ask('named', {'username': username}))['uid'] as String?;

  /// Siaran yang lebih lama. [authors] bukan kosong bermaksud yang saya ikut.
  Future<PostPage> older({
    Timestamp? from,
    required int limit,
    bool following = false,
  }) async {
    final answer = _take(await ask('feed', {
      'kind': following ? 'following' : 'public',
      'limit': limit,
      if (from != null) 'before': _wire(from),
    }));
    final posts = [
      for (final id in _ids(answer, 'posts'))
        if (_posts[id] case final post?) post,
    ];
    final last = posts.isEmpty ? null : posts.last.data['createdAt'];
    return PostPage(
      posts,
      // Semua siaran pada saat yang sama: berhenti daripada berpusing di situ.
      answer['full'] == true && last is Timestamp && last != from ? last : null,
    );
  }

  // --------------------------------------------------------------- mengubah

  /// Tulis siaran baharu; [item] mengikut `own_data_threads_v1`.
  Future<String> write(Map<String, Object?> item) => _added(ask('write', item));

  Future<String> repost(String id,
          {bool quote = false, String text = '', String? visibility}) =>
      _added(ask('repost', {
        'id': id,
        'quote': quote,
        'text': text,
        if (visibility != null) 'visibility': visibility,
      }));

  Future<String> _added(Future<Map<String, dynamic>> request) async {
    final answer = _take(await request);
    final id = _ids(answer, 'posts').first, post = _posts[id]!;
    for (final key in [
      'person:$uid',
      if (post.data['visibility'] == 'public') 'public',
    ]) {
      if (_lists[key] case final ids? when !ids.contains(id)) {
        _lists[key] = [id, ...ids];
      }
    }
    _tell();
    return id;
  }

  Future<void> edit(String id, Map<String, Object?> changes) async {
    _take(await ask('edit', {'id': id, ...changes}));
    if (_posts[id]?.data['visibility'] != 'public') {
      for (final key in ['public', 'top', 'following']) {
        _drop(key, id);
      }
    }
    _tell();
  }

  Future<void> remove(String id) async {
    await ask('remove', {'id': id});
    _posts.remove(id);
    _gone.add(id);
    _comments.remove(id);
    _tell();
  }

  /// Ketikan pantas dijawab satu demi satu, supaya suka kemudian batal tidak
  /// menjadi dua kali suka.
  Future<bool> like(String id) {
    final mine = _turn.then((_) async {
      _take(await ask('like', {'id': id, 'on': !_liked(id)}));
      _tell();
      return _liked(id);
    });
    _turn = mine.then<void>((_) {}, onError: (_) {});
    return mine;
  }

  Future<void> _turn = Future.value();

  bool _liked(String id) =>
      (_posts[id]?.data['likedBy'] as List?)?.contains(uid) ?? false;

  Future<void> save(String id, bool on) async {
    _take(await ask('save', {'id': id, 'on': on}));
    if (_mine case final mine?) {
      _mine = (
        following: mine.following,
        blocked: mine.blocked,
        muted: mine.muted,
        saved: {
          ...mine.saved.where((s) => s != id),
          if (on) id,
        },
      );
    }
    _drop('saved', id);
    if (_lists['saved'] case final ids? when on) {
      _lists['saved'] = [id, ...ids];
    }
    _tell();
  }

  Future<void> vote(String id, String option) async {
    _take(await ask('vote', {'id': id, 'option': option}));
    _tell();
  }

  Future<void> closePoll(String id) async {
    _take(await ask('close', {'id': id}));
    _tell();
  }

  Future<void> comment(String postId, String text, {String? parent}) async {
    final answer = _take(await ask('comment', {
      'id': postId,
      'text': text,
      if (parent != null) 'parent': parent,
    }));
    final added = _comment(answer['comment'] as Map<String, dynamic>);
    _putComment(postId, added);
    _putComment('by:$uid', added, first: true);
    _tell();
  }

  void _putComment(String key, FeedPostData comment, {bool first = false}) {
    if (_comments[key] case final list?) {
      _comments[key] = [
        if (first) comment,
        ...list,
        if (!first) comment,
      ];
    }
  }

  Future<void> editComment(String id, String text) async {
    final answer = _take(await ask('edit_comment', {'id': id, 'text': text}));
    final changed = _comment(answer['comment'] as Map<String, dynamic>);
    _comments.updateAll((_, list) => [
          for (final c in list) c.id == id ? changed : c,
        ]);
    _tell();
  }

  Future<void> removeComment(String id) async {
    _take(await ask('remove_comment', {'id': id}));
    _comments.updateAll((_, list) => [
          for (final c in list)
            if (c.id != id) c,
        ]);
    _tell();
  }

  Future<void> follow(String id, bool on) => _with('follow', id, on);
  Future<void> mute(String id, bool on) => _with('mute', id, on);

  Future<void> block(String id, bool on) async {
    await _with('block', id, on);
    if (!on) return refresh();
    for (final key in _lists.keys.toList()) {
      _lists[key] = [
        for (final post in _lists[key]!)
          if (_posts[post]?.data['authorUid'] != id && post != id) post,
      ];
    }
    _comments.updateAll((_, list) => [
          for (final c in list)
            if (c.data['authorUid'] != id) c,
        ]);
    _tell();
  }

  Future<void> _with(String action, String id, bool on) async {
    _takeMine(_take(await ask(action, {'id': id, 'on': on})));
    // Senarai pengikut dan suapan orang yang diikut kini berbeza.
    for (final key in ['followers:$id', 'following:$uid', 'following']) {
      _loaded.remove(key);
      if (_shown[key] case (_, final load)?) {
        unawaited(_load(key, load).catchError((Object _) {}));
      }
    }
    _tell();
  }

  /// [kind]: post, comment atau person.
  Future<void> report(String kind, String id, String reason) =>
      ask('report', {'kind': kind, 'id': id, 'reason': reason});

  /// Untuk pentadbir sahaja; pelayan menolak yang lain.
  Future<List<ReportedThread>> reported() async => [
        for (final r in _maps((await ask('waiting'))['waiting']))
          ReportedThread._(r, _photo),
      ];

  Future<void> decide(ReportedThread item, {required bool show}) async {
    await ask('decide', {'kind': item.kind, 'id': item.id, 'show': show});
    unawaited(refresh());
  }

  Future<void> saveProfile(Map<String, Object?> changes) async {
    _take(await ask('profile', changes));
    _tell();
  }

  /// Tanda satu pemberitahuan dibaca, atau semuanya.
  Future<void> seen([String? id]) async {
    final notices = _notices;
    if (notices == null || notices.every((n) => n.seen)) return;
    _read.addAll(id == null ? notices.map((n) => n.id) : [id]);
    _notices = [
      for (final n in notices)
        _read.contains(n.id)
            ? ThreadNotice(n.id, n.kind, n.actor, n.postId, n.at, true)
            : n,
    ];
    _tell();
    await ask('seen', {if (id != null) 'id': id});
  }

  /// Untuk badge: siaran sendiri dalam bentuk yang dikira, dan bilangan
  /// siaran orang lain yang pernah dikomen.
  Future<({List<Map<String, dynamic>> posts, int commented})> tally() async {
    final answer = await ask('tally');
    return (
      posts: [for (final post in _maps(answer['posts'])) _data(post)],
      commented: answer['commented'] as int,
    );
  }

  // ------------------------------------------------------------ bermula

  Future<void> _start() async {
    final answer = _take(await ask('start'));
    _takeMine(answer);
    _tell();
    if (answer['bring'] == true && !_brought) {
      _brought = true;
      unawaited(_bring());
    }
  }

  /// Siaran, ikutan dan simpanan daripada pelayan lama dibawa sekali sahaja.
  /// Jika pelayan lama tidak menjawab, ia dicuba lagi kali lain app dibuka.
  Future<void> _bring() async {
    var moved = false;
    try {
      await ask('bring', {'check': await check()});
      moved = true;
    } catch (error) {
      debugPrint('MakanMana: siaran lama belum dapat dibawa: $error');
    }
    try {
      if (_changes.isClosed) return;
      _takeMine(_take(await ask('start', newcomer())));
      _tell();
      if (moved) await refresh();
    } catch (_) {
      // Dibaca semula apabila app dibuka semula.
    }
  }

  /// Baca semula semua yang sedang dipapar. Yang gagal kekal seperti sedia ada.
  Future<void> refresh({Duration olderThan = Duration.zero}) => Future.wait([
        for (final MapEntry(:key, value: (_, load)) in _shown.entries.toList())
          if (!key.startsWith('of:') && !_fresh(key, olderThan))
            _load(key, load).catchError((Object _) {}),
      ]);

  bool _fresh(String key, Duration within) {
    final at = key.startsWith('of:') || key.startsWith('who:')
        ? _asked[key]
        : _loaded[key];
    return at != null && _now().difference(at) < within;
  }

  Future<void> _load(String key, Future<void> Function() load) {
    if (_loading[key] case final running?) return running;
    final Future<void> work = load().then((_) {
      _loaded[key] = _now();
    }).whenComplete(() {
      // Bukan `=>`: whenComplete menunggu apa yang dipulangkan, iaitu dirinya.
      _loading.remove(key);
    });
    _loading[key] = work;
    return work;
  }

  /// Yang sudah diketahui dipapar terus, kemudian jawapan terkini. Ralat hanya
  /// dipapar jika tiada apa-apa untuk ditunjuk.
  Stream<T> _watch<T extends Object>(
          String key, T? Function() pick, Future<void> Function() load,
          {Duration lasts = _together}) =>
      Stream.multi((out) {
        T? last;
        void emit() {
          final now = pick();
          if (out.isClosed || now == null || _same(now, last)) return;
          last = now;
          out.add(now);
        }

        final changes = _changes.stream.listen((_) => emit());
        _shown[key] = ((_shown[key]?.$1 ?? 0) + 1, load);
        out.onCancel = () {
          final (count, load) = _shown[key]!;
          count == 1 ? _shown.remove(key) : _shown[key] = (count - 1, load);
          return changes.cancel();
        };
        emit();
        if (_fresh(key, lasts)) return;
        _load(key, load).then((_) => emit(),
            onError: (Object error, StackTrace stack) {
          if (last == null && !out.isClosed) out.addError(error, stack);
        });
      });

  static bool _same(Object a, Object? b) => switch ((a, b)) {
        (final List<Object> a, final List<Object> b) => listEquals(a, b),
        (final MyThreads a, final MyThreads b) =>
          setEquals(a.following, b.following) &&
              setEquals(a.blocked, b.blocked) &&
              setEquals(a.muted, b.muted) &&
              setEquals(a.saved, b.saved),
        _ => a == b,
      };

  // ----------------------------------------------------------- jawapan

  static Iterable<Map<String, dynamic>> _maps(Object? list) =>
      (list as List? ?? const []).cast<Map<String, dynamic>>();

  static List<String> _ids(Map<String, dynamic> answer, String key) =>
      [for (final item in _maps(answer[key])) item['id'] as String];

  void _drop(String key, String id) {
    if (_lists[key] case final ids? when ids.contains(id)) {
      _lists[key] = [
        for (final other in ids)
          if (other != id) other,
      ];
    }
  }

  /// Simpan semua siaran dan orang dalam satu jawapan. Yang tidak berubah kekal
  /// objek yang sama, jadi kadnya tidak dilukis semula.
  Map<String, dynamic> _take(Map<String, dynamic> answer) {
    try {
      final now = _now();
      for (final map
          in _maps(answer['posts']).followedBy(_maps(answer['also']))) {
        final id = map['id'] as String, data = _data(map);
        _gone.remove(id);
        _asked['of:$id'] = now;
        if (!_equal(_posts[id]?.data, data)) {
          _posts[id] = FeedPostData(id: id, data: data);
        }
      }
      final person = answer['person'];
      for (final map in _maps(answer['people'])
          .followedBy([if (person is Map<String, dynamic>) person])) {
        final id = map['uid'] as String, data = _data(map);
        _asked['who:$id'] = now;
        if (!_equal(_personData[id], data)) {
          _personData[id] = data;
          _people[id] = FoodProfile.fromMap(id, data);
        }
      }
    } on TypeError {
      throw const ShopException(ShopProblem.tryAgain);
    } on FormatException {
      throw const ShopException(ShopProblem.tryAgain);
    }
    return answer;
  }

  final _personData = <String, Map<String, dynamic>>{};

  void _takeMine(Map<String, dynamic> answer) {
    Set<String> ids(String key) => (answer[key] as List).cast<String>().toSet();
    _mine = (
      following: ids('following'),
      blocked: ids('blocked'),
      muted: ids('muted'),
      saved: ids('saved'),
    );
  }

  FeedPostData _comment(Map<String, dynamic> map) =>
      FeedPostData(id: map['id'] as String, data: _data(map));

  /// Bentuk yang sama seperti rekod lama: masa sebagai [Timestamp], gambar
  /// sebagai alamat penuh.
  Map<String, dynamic> _data(Map<String, dynamic> map) => {
        for (final MapEntry(:key, :value) in map.entries)
          if (value != null)
            key: switch (key) {
              'createdAt' ||
              'editedAt' =>
                Timestamp.fromDate(DateTime.parse(value as String)),
              'photoUrl' || 'imageUrl' => _photo(value as String),
              'imageUrls' => [
                  for (final path in value as List) _photo(path as String)
                ],
              _ => value,
            },
      };

  String _photo(String path) =>
      path.startsWith('https://') ? path : '$photos/$path';

  static String _wire(Timestamp at) => at.toDate().toUtc().toIso8601String();

  static bool _equal(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.entries
              .every((e) => b.containsKey(e.key) && _equal(e.value, b[e.key]));
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_equal(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}
