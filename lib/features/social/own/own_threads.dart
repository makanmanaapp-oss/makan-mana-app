/// Threads dalam Supabase MakanMana sendiri, untuk seorang pengguna.
///
/// Pelayan (`own_data_threads_v1`) menentukan apa yang boleh dilihat dan diubah.
/// Di sini jawapannya disimpan dalam ingatan; lihat [OwnCache].
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/foundation.dart';

import '../../../core/own_data/own_cache.dart';
import '../../../core/own_data/shop_submission.dart';
import '../food_profile.dart';
import '../social_providers.dart' show FeedPostData;
import '../threads/thread_pages.dart' show PostPage;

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

  /// like, follow, comment, reply, repost, quote, mention, group_invite,
  /// group_accepted atau bill.
  final String id, kind, actor;

  /// Siarannya; bagi tiga yang terakhir, grup atau bil itu.
  final String? postId;
  final DateTime at;
  final bool seen;
}

/// Siaran, komen, orang atau grup yang dilaporkan, seperti yang dilihat pentadbir.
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

  /// post, comment, person atau group.
  final String kind;
  final String id, postId, author, text;
  final List<String> photos, reasons;
  final int reports;

  /// Sudah hilang daripada suapan kerana tiga orang melaporkannya.
  final bool hidden;
}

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

class OwnThreads extends OwnCache {
  OwnThreads({
    required super.uid,
    required this.ask,
    required super.photos,
    this.newcomer = _nobody,
    this.check = _none,
    super.now,
  });

  final OwnAsk ask;

  /// Nama dan gambar daripada log masuk, hanya untuk orang yang belum ada nama
  /// di sini.
  final Map<String, Object?> Function() newcomer;

  /// Bukti App Check, diperlukan hanya untuk membawa siaran lama.
  final Future<String?> Function() check;

  static Future<String?> _none() async => null;
  static Map<String, Object?> _nobody() => const {};

  static const _personLasts = Duration(minutes: 10);

  final _posts = <String, FeedPostData>{};
  final _gone = <String>{};
  final _people = <String, FoodProfile>{};
  final _lists = <String, List<String>>{};
  final _comments = <String, List<FeedPostData>>{};
  MyThreads? _mine;
  List<ThreadNotice>? _notices;
  final _read = <String>{};
  bool _brought = false;

  // ---------------------------------------------------------------- membaca

  Stream<List<FeedPostData>> public() => _list('public', {'kind': 'public'});
  Stream<List<FeedPostData>> following() =>
      _list('following', {'kind': 'following'});
  Stream<List<FeedPostData>> top() => _list('top', {'kind': 'top'});
  Stream<List<FeedPostData>> person(String id) =>
      _list('person:$id', {'kind': 'person', 'id': id});
  Stream<List<FeedPostData>> saved() => _list('saved', {'kind': 'saved'});

  /// Dinding sebuah grup; pelayan hanya menjawab ahlinya.
  Stream<List<FeedPostData>> wall(String group) =>
      _list(wallKey(group), {'kind': 'wall', 'id': group});

  static String wallKey(String group) => 'wall:$group';

  /// Baca semula dinding dan komen yang sedang dipapar.
  Future<void> refreshWall(String group) => refresh(
      only: (key) => key == wallKey(group) || key.startsWith('comments:'));

  Stream<List<FeedPostData>> _list(String key, Map<String, Object?> item) =>
      watch(key, () {
        if (_lists[key] case final ids?) {
          return [
            for (final id in ids)
              if (_posts[id] case final post?) post,
          ];
        }
        return null;
      }, () async {
        final answer = take(await ask('feed', {...item, 'limit': 60}));
        _lists[key] = _ids(answer, 'posts');
        tell();
      });

  /// Null jika siaran itu tiada, sudah dipadam, atau bukan untuk saya.
  Stream<FeedPostData?> post(String id) => watch<(FeedPostData?,)>(
        'post:$id',
        () => _posts[id] != null
            ? (_posts[id],)
            : _gone.contains(id)
                ? (null,)
                : null,
        // Suapan yang baru dibaca sudah membawa siaran ini.
        () => fresh('of:$id', OwnCache.together * 15)
            ? Future.value()
            : _askPosts.add(id),
      ).map((post) => post.$1);

  late final _askPosts = _Together((ids) async {
    final answer = take(await ask('post', {'ids': ids}));
    final found = _ids(answer, 'posts').toSet();
    for (final id in ids) {
      if (found.contains(id)) continue;
      _posts.remove(id);
      _gone.add(id);
    }
    tell();
  });

  Stream<String?> myVote(String id) =>
      post(id).map((post) => post?.data['myVote'] as String?).distinct();

  /// Seratus komen pertama, yang lama dahulu.
  Stream<List<FeedPostData>> comments(String postId) =>
      watch('comments:$postId', () => _comments[postId], () async {
        final first = await _commentsFrom(postId, null);
        _comments[postId] = first;
        tell();
      });

  Future<List<FeedPostData>> laterComments(String postId, Object after) =>
      _commentsFrom(postId, after is Timestamp ? _wire(after) : null);

  Future<List<FeedPostData>> _commentsFrom(String id, String? after) async {
    final answer = take(
        await ask('comments', {'id': id, if (after != null) 'after': after}));
    return [for (final c in OwnCache.maps(answer['comments'])) _comment(c)];
  }

  /// Komen seseorang, yang baharu dahulu.
  Stream<List<FeedPostData>> replies(String id) =>
      watch('replies:$id', () => _comments['by:$id'], () async {
        final answer = take(await ask('replies', {'id': id}));
        _comments['by:$id'] = [
          for (final c in OwnCache.maps(answer['comments'])) _comment(c)
        ];
        tell();
      });

  Stream<FoodProfile> profile(String id) =>
      watch('of:$id:profile', () => _people[id], () => _person(id));

  Future<void> _person(String id) =>
      fresh('who:$id', _personLasts) ? Future.value() : _askPeople.add(id);

  late final _askPeople = _Together((ids) async {
    take(await ask('people', {'ids': ids}));
    for (final id in ids) {
      received('who:$id');
      // Ditanya dan tiada: akaun itu belum ada di sini, atau sudah dipadam.
      _people[id] ??= FoodProfile.fromMap(id, null);
    }
    tell();
  });

  Stream<List<String>> followers(String id) => _people2(id, 'followers');
  Stream<List<String>> followed(String id) => _people2(id, 'following');

  Stream<List<String>> _people2(String id, String way) =>
      watch('$way:$id', () => _lists['$way:$id'], () async {
        final answer = take(await ask('follows', {'id': id, 'way': way}));
        _lists['$way:$id'] = (answer['ids'] as List).cast<String>();
        tell();
      });

  /// Setiap perubahan di telefon ini sudah dijawab dengan senarai baharu, jadi
  /// ia tidak dibaca lagi bagi setiap profil yang dibuka.
  Stream<MyThreads> mine() =>
      watch('mine', () => _mine, _start, lasts: const Duration(minutes: 5));

  Stream<List<ThreadNotice>> notices() =>
      watch('notices', () => _notices, () async {
        final answer = take(await ask('notices'));
        _notices = [
          for (final n in OwnCache.maps(answer['notices']))
            ThreadNotice(
              n['id'] as String,
              n['kind'] as String,
              n['actor'] as String,
              n['post_id'] as String?,
              DateTime.parse(n['at'] as String).toLocal(),
              n['seen'] == true || _read.contains(n['id']),
            ),
        ];
        tell();
      });

  Future<List<String>> find(String term) async =>
      (take(await ask('find', {'term': term}))['ids'] as List).cast<String>();

  /// Orang yang nama atau username-nya mengandungi [term].
  Future<List<FoodProfile>> matches(String term) async => [
        for (final id in await find(term))
          if (_people[id] case final person?) person,
      ];

  Future<String?> named(String username) async =>
      (await ask('named', {'username': username}))['uid'] as String?;

  /// Siaran yang lebih lama. [authors] bukan kosong bermaksud yang saya ikut.
  Future<PostPage> older({
    Timestamp? from,
    required int limit,
    bool following = false,
  }) async {
    final answer = take(await ask('feed', {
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
          {bool quote = false,
          String text = '',
          String? visibility,
          String? group}) =>
      _added(ask('repost', {
        'id': id,
        'quote': quote,
        'text': text,
        if (visibility != null) 'visibility': visibility,
        if (group != null) 'group': group,
      }));

  Future<String> _added(Future<Map<String, dynamic>> request) async {
    final answer = take(await request);
    final id = _ids(answer, 'posts').first, post = _posts[id]!;
    for (final key in [
      if (post.data['groupId'] case final String group)
        wallKey(group)
      else
        'person:$uid',
      if (post.data['visibility'] == 'public') 'public',
    ]) {
      if (_lists[key] case final ids? when !ids.contains(id)) {
        _lists[key] = [id, ...ids];
      }
    }
    tell();
    return id;
  }

  Future<void> edit(String id, Map<String, Object?> changes) async {
    take(await ask('edit', {'id': id, ...changes}));
    if (_posts[id]?.data['visibility'] != 'public') {
      for (final key in ['public', 'top', 'following']) {
        _drop(key, id);
      }
    }
    tell();
  }

  Future<void> remove(String id) async {
    await ask('remove', {'id': id});
    _posts.remove(id);
    _gone.add(id);
    _comments.remove(id);
    tell();
  }

  /// Ketikan pantas dijawab satu demi satu, supaya suka kemudian batal tidak
  /// menjadi dua kali suka.
  Future<bool> like(String id) {
    final mine = _turn.then((_) async {
      take(await ask('like', {'id': id, 'on': !_liked(id)}));
      tell();
      return _liked(id);
    });
    _turn = mine.then<void>((_) {}, onError: (_) {});
    return mine;
  }

  Future<void> _turn = Future.value();

  bool _liked(String id) =>
      (_posts[id]?.data['likedBy'] as List?)?.contains(uid) ?? false;

  Future<void> save(String id, bool on) async {
    take(await ask('save', {'id': id, 'on': on}));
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
    tell();
  }

  Future<void> vote(String id, String option) async {
    take(await ask('vote', {'id': id, 'option': option}));
    tell();
  }

  Future<void> closePoll(String id) async {
    take(await ask('close', {'id': id}));
    tell();
  }

  Future<void> comment(String postId, String text, {String? parent}) async {
    final answer = take(await ask('comment', {
      'id': postId,
      'text': text,
      if (parent != null) 'parent': parent,
    }));
    final added = _comment(answer['comment'] as Map<String, dynamic>);
    _putComment(postId, added);
    _putComment('by:$uid', added, first: true);
    tell();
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
    final answer = take(await ask('edit_comment', {'id': id, 'text': text}));
    final changed = _comment(answer['comment'] as Map<String, dynamic>);
    _comments.updateAll((_, list) => [
          for (final c in list) c.id == id ? changed : c,
        ]);
    tell();
  }

  Future<void> removeComment(String id) async {
    take(await ask('remove_comment', {'id': id}));
    _comments.updateAll((_, list) => [
          for (final c in list)
            if (c.id != id) c,
        ]);
    tell();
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
    tell();
  }

  Future<void> _with(String action, String id, bool on) async {
    _takeMine(take(await ask(action, {'id': id, 'on': on})));
    // Senarai pengikut dan suapan orang yang diikut kini berbeza.
    for (final key in ['followers:$id', 'following:$uid', 'following']) {
      stale(key);
    }
    tell();
  }

  /// [kind]: post, comment, person atau group.
  Future<void> report(String kind, String id, String reason) =>
      ask('report', {'kind': kind, 'id': id, 'reason': reason});

  /// Untuk pentadbir sahaja; pelayan menolak yang lain.
  Future<List<ReportedThread>> reported() async => [
        for (final r in OwnCache.maps((await ask('waiting'))['waiting']))
          ReportedThread._(r, photo),
      ];

  Future<void> decide(ReportedThread item, {required bool show}) async {
    await ask('decide', {'kind': item.kind, 'id': item.id, 'show': show});
    unawaited(refresh());
  }

  Future<void> saveProfile(Map<String, Object?> changes) async {
    take(await ask('profile', changes));
    tell();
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
    tell();
    await ask('seen', {if (id != null) 'id': id});
  }

  /// Untuk badge: siaran sendiri dalam bentuk yang dikira, dan bilangan
  /// siaran orang lain yang pernah dikomen.
  Future<({List<Map<String, dynamic>> posts, int commented})> tally() async {
    final answer = await ask('tally');
    return (
      posts: [for (final post in OwnCache.maps(answer['posts'])) data(post)],
      commented: answer['commented'] as int,
    );
  }

  // ------------------------------------------------------------ bermula

  Future<void> _start() async {
    final answer = take(await ask('start'));
    _takeMine(answer);
    tell();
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
      if (closed) return;
      _takeMine(take(await ask('start', newcomer())));
      tell();
      if (moved) await refresh();
    } catch (_) {
      // Dibaca semula apabila app dibuka semula.
    }
  }

  @override
  bool same(Object a, Object? b) => switch ((a, b)) {
        (final MyThreads a, final MyThreads b) =>
          setEquals(a.following, b.following) &&
              setEquals(a.blocked, b.blocked) &&
              setEquals(a.muted, b.muted) &&
              setEquals(a.saved, b.saved),
        _ => super.same(a, b),
      };

  // ----------------------------------------------------------- jawapan

  static List<String> _ids(Map<String, dynamic> answer, String key) =>
      [for (final item in OwnCache.maps(answer[key])) item['id'] as String];

  void _drop(String key, String id) {
    if (_lists[key] case final ids? when ids.contains(id)) {
      _lists[key] = [
        for (final other in ids)
          if (other != id) other,
      ];
    }
  }

  /// Dinding yang tidak lagi boleh dibaca.
  void wallClosed(String group) => _lists.remove(wallKey(group));

  /// Simpan semua siaran dan orang dalam satu jawapan. Yang tidak berubah kekal
  /// objek yang sama, jadi kadnya tidak dilukis semula.
  Map<String, dynamic> take(Map<String, dynamic> answer) {
    try {
      for (final map in OwnCache.maps(answer['posts'])
          .followedBy(OwnCache.maps(answer['also']))) {
        final id = map['id'] as String, row = data(map);
        _gone.remove(id);
        received('of:$id');
        if (!OwnCache.equal(_posts[id]?.data, row)) {
          _posts[id] = FeedPostData(id: id, data: row);
        }
      }
      final person = answer['person'];
      for (final map in OwnCache.maps(answer['people'])
          .followedBy([if (person is Map<String, dynamic>) person])) {
        final id = map['uid'] as String, row = data(map);
        received('who:$id');
        if (!OwnCache.equal(_personData[id], row)) {
          _personData[id] = row;
          _people[id] = FoodProfile.fromMap(id, row);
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
      FeedPostData(id: map['id'] as String, data: data(map));

  static String _wire(Timestamp at) => at.toDate().toUtc().toIso8601String();
}
