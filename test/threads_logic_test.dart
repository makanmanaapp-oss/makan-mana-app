// Logik tulen Feed Makan: teks, carian, susunan, halaman lama dan balasan.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/notifications/notification_destination.dart';
import 'package:makan_mana/features/social/checkin_place.dart';
import 'package:makan_mana/features/social/social_providers.dart';
import 'package:makan_mana/features/social/threads/comment_tree.dart';
import 'package:makan_mana/features/social/threads/thread_pages.dart';
import 'package:makan_mana/features/social/threads/thread_places.dart';
import 'package:makan_mana/features/social/threads/thread_rank.dart';
import 'package:makan_mana/features/social/threads/thread_search.dart';
import 'package:makan_mana/features/social/threads/threads_text.dart';

final _now = DateTime(2026, 12, 30, 20);

FeedPostData _post(
  String id, {
  String text = '',
  String author = 'a',
  double hoursAgo = 1,
  int likes = 0,
  Map<String, dynamic> more = const {},
}) =>
    FeedPostData(id: id, data: {
      'authorUid': author,
      'displayName': 'Orang $author',
      'text': text,
      'likeCount': likes,
      'visibility': 'public',
      'status': 'active',
      'createdAt': Timestamp.fromDate(
          _now.subtract(Duration(minutes: (hoursAgo * 60).round()))),
      ...more,
    });

List<String> _ids(Iterable<FeedPostData> posts) =>
    [for (final p in posts) p.id];

List<String> _find(List<FeedPostData> posts, String query,
        {ThreadSort sort = ThreadSort.best}) =>
    _ids(searchThreads(posts, ThreadQuery.parse(query), now: _now, sort: sort)
        .posts);

void main() {
  group('teks', () {
    test('lipatan mengekalkan panjang walaupun ada aksen dan emoji', () {
      for (final s in ['Café ÀLA Crème 😋', 'İstanbul', '鸡饭 Nasi', 'தோசை']) {
        expect(foldText(s).length, s.length, reason: s);
      }
      expect(foldText('Café Crème'), 'cafe creme');
    });

    test('bahagian dalam teks', () {
      String parts(String s) =>
          postTextParts(s).where((p) => p.kind != PostTextKind.plain).join(' ');
      expect(parts('Sedap #NasiLemak di @kedai_ali!'),
          'tag:NasiLemak mention:kedai_ali');
      expect(parts('lihat https://contoh.my/menu?x=1.'),
          'link:https://contoh.my/menu?x=1');
      expect(parts('(https://contoh.my)'), 'link:https://contoh.my');
      expect(parts('#鸡饭 #தோசை #2026'), 'tag:鸡饭 tag:தோசை');
      expect(parts('emel a@contoh.my, no#5, C#minor'), '');
      expect(parts('@ali.'), 'mention:ali');
      expect(parts('javascript:alert(1) https://'), '');
    });

    test('sambungan semua bahagian sentiasa teks asal', () {
      for (final s in [
        '', '#', '@', '#a#b', 'x #a, @bb.. https://a.my/#frag)', //
        '😋#sedap😋 https://a.my/(x)', '@@ab ##cd',
      ]) {
        expect(postTextParts(s).map((p) => p.text).join(), s, reason: s);
      }
    });

    test('julat yang ditonjolkan betul dan tidak bertindih', () {
      final text = 'Café nasi lemak, NASI kuali ali';
      String marked(List<String> words) => [
            for (final r in matchRanges(text, words))
              text.substring(r.start, r.end)
          ].join('|');
      expect(marked(['cafe', 'nasi']), 'Café|nasi|NASI');
      expect(marked(['ali']), 'ali', reason: 'bukan "ali" di dalam "kuali"');
      expect(marked(['nasi', 'nasi lemak']), 'nasi lemak|NASI');
      expect(marked(['', 'tiada']), '');
    });
  });

  group('carian', () {
    final posts = [
      _post('teks', text: 'Hari ni makan nasi lemak dengan sambal pedas'),
      _post('kedai', hoursAgo: 60, more: {
        'type': 'checkin',
        'placeName': 'Nasi Lemak Antarabangsa',
        'areaLabel': 'Kampung Baru',
      }),
      _post('menu',
          more: {'menuName': 'Ayam gepuk', 'placeName': 'Pak Gembus'}),
      _post('tag', text: 'Best! #RotiCanai #sarapan', author: 'b'),
      _post('undi', more: {
        'postType': 'poll',
        'poll': {
          'question': 'Makan malam ini?',
          'options': [
            {'label': 'Tomyam'},
            {'label': 'Satay'}
          ],
        },
      }),
      _post('orang', text: 'Selamat pagi', author: 'c', more: {
        'displayName': 'Siti Aminah',
        'username': 'siti.makan',
      }),
      _post('cina', text: '今天吃鸡饭，很好吃'),
      _post('repost', text: 'nasi lemak', more: {'postType': 'repost'}),
    ];

    test('semua perkataan mesti ada, dalam mana-mana bahagian siaran', () {
      expect(_find(posts, 'nasi lemak'), ['kedai', 'teks']);
      expect(_find(posts, 'nasi kampung'), ['kedai']);
      expect(_find(posts, 'gepuk'), ['menu']);
      expect(_find(posts, 'gembus ayam'), ['menu']);
      expect(_find(posts, 'tomyam'), ['undi']);
      expect(_find(posts, 'SITI'), ['orang']);
      expect(_find(posts, '鸡饭'), ['cina']);
      expect(_find(posts, 'nasi briyani'), isEmpty);
      expect(_find(posts, '   '), isEmpty);
      expect(_find(posts, '!!!'), isEmpty);
    });

    test('tag dan nama pengguna', () {
      expect(_find(posts, '#roticanai'), ['tag']);
      expect(_find(posts, '#roti'), ['tag'], reason: 'permulaan tag');
      expect(_find(posts, '#canai'), isEmpty);
      expect(_find(posts, '@siti.makan'), ['orang']);
      expect(_find(posts, '#sarapan best'), ['tag']);
      expect(_find(posts, '#sarapan nasi'), isEmpty);
    });

    test('susunan terkini mengikut masa sahaja', () {
      expect(_find(posts, 'nasi lemak', sort: ThreadSort.latest),
          ['teks', 'kedai']);
    });

    test('salah taip hanya digunakan apabila tiada padanan tepat', () {
      ThreadHits run(String q) =>
          searchThreads(posts, ThreadQuery.parse(q), now: _now);
      for (final q in [
        'nasi lemk',
        'nasi lemal',
        'nasi leamk',
        'nasi lemakk'
      ]) {
        expect(run(q).near, isTrue, reason: q);
        expect(_ids(run(q).posts), containsAll(['teks', 'kedai']), reason: q);
      }
      expect(run('sambl').near, isTrue);
      expect(run('nasi').near, isFalse);
      expect(run('xyzab').posts, isEmpty);
      expect(run('xyzab').near, isFalse);
    });

    test('data yang pelik tidak meruntuhkan carian', () {
      final odd = [
        _post('x', more: {
          'payload': 'bukan peta',
          'poll': {'options': 'bukan senarai'},
          'moodTags': [1, null, 'Pedas'],
          'placeName': 7,
          'createdAt': null,
        }),
      ];
      expect(_find(odd, 'pedas'), ['x']);
    });

    test('tag dan kedai popular dikira seorang sekali', () {
      final p = popularIn([
        _post('1', text: '#kopi', author: 'a'),
        _post('2', text: '#kopi', author: 'a'),
        _post('3', text: '#teh #kopi', author: 'b'),
        _post('4', text: '#TEH', author: 'c', more: {'placeName': 'Kedai Ali'}),
        _post('5', text: '#teh', author: 'd', more: {'placeName': 'KEDAI ALI'}),
        _post('6', more: {'placeName': 'Kedai Abu'}),
      ]);
      expect(p.tags, ['teh', 'kopi']);
      expect(p.places, ['Kedai Ali', 'Kedai Abu']);
    });

    test('seribu siaran dicari dengan pantas', () {
      final many = [
        for (var i = 0; i < 1000; i++)
          _post('$i', text: 'Siaran $i tentang makanan ${'sedap ' * 40}'),
      ];
      final clock = Stopwatch()..start();
      expect(_find(many, 'siaran 777'), contains('777'));
      clock.reset();
      _find(many, 'sedap makanan');
      expect(clock.elapsedMilliseconds, lessThan(400));
    });
  });

  group('susunan', () {
    test('Untuk Anda: baharu dahulu, tetapi ikutan dan selera menaikkan', () {
      final posts = [
        _post('baru', hoursAgo: 1, author: 'x'),
        _post('ikut', hoursAgo: 5, author: 'kawan'),
        _post('selera', hoursAgo: 4, author: 'y', text: 'Tomyam power'),
        _post('lama popular', hoursAgo: 24 * 7, author: 'z', likes: 5000),
      ];
      List<String> rank({Set<String> f = const {}, Set<String> t = const {}}) =>
          _ids(rankForYou(posts, now: _now, following: f, tasteWords: t));
      expect(rank(), ['baru', 'selera', 'ikut', 'lama popular']);
      expect(rank(f: {'kawan'}).first, 'ikut');
      expect(rank(t: {'tomyam'}).first, 'selera');
      expect(rank(f: {'z'}).last, 'lama popular');
    });

    test('tiada tiga siaran berturut-turut daripada orang yang sama', () {
      final ranked = rankForYou([
        for (var i = 0; i < 5; i++) _post('a$i', hoursAgo: 1 + i / 10),
        _post('b', author: 'b', hoursAgo: 30),
        _post('c', author: 'c', hoursAgo: 40),
      ], now: _now);
      expect(_ids(ranked), ['a0', 'a1', 'b', 'a2', 'a3', 'c', 'a4']);
    });

    test('siaran sendiri yang belum bercap masa berada di atas', () {
      final mine = FeedPostData(
          id: 'saya', data: const {'authorUid': 'me'}, pending: true);
      expect(
          _ids(rankForYou([_post('lain', hoursAgo: .5), mine], now: _now))
              .first,
          'saya');
    });

    test('Trending: sambutan hari ini mengatasi suka tahun lepas', () {
      final ranked = rankTrending([
        _post('dulu', hoursAgo: 24 * 300, likes: 900),
        _post('hari ini', hoursAgo: 3, likes: 12),
        _post('tiada suka', hoursAgo: 1),
        _post('hari ini', hoursAgo: 3, likes: 12),
      ], now: _now);
      expect(_ids(ranked), ['hari ini', 'dulu']);
    });
  });

  group('senarai yang sedang dibaca', () {
    test('siaran baharu menunggu, kemudian masuk di atas', () {
      final o = FeedOrder()..reset(['b', 'a']);
      o.update(fresh: ['d', 'c', 'b', 'a'], hold: true);
      expect(o.shown, ['b', 'a']);
      expect(o.waiting, ['d', 'c']);
      o.update(fresh: ['d', 'c', 'b', 'a'], older: ['z'], hold: true);
      expect(o.shown, ['b', 'a', 'z']);
      expect(o.waiting, ['d', 'c'], reason: 'tidak dikira dua kali');
      o.release();
      expect(o.shown, ['d', 'c', 'b', 'a', 'z']);
      expect(o.waiting, isEmpty);
    });

    test('di atas senarai, siaran baharu terus masuk', () {
      final o = FeedOrder()..reset(['a']);
      o.update(fresh: ['b', 'a'], hold: false);
      expect(o.shown, ['b', 'a']);
    });

    test('siaran dipadam hilang; siaran lama yang naik masuk di belakang', () {
      final o = FeedOrder()..reset(['c', 'b', 'a']);
      o.update(fresh: ['c', 'a', 'lama'], hold: false);
      expect(o.shown, ['c', 'a', 'lama']);
      o.update(fresh: const [], hold: true);
      expect(o.shown, isEmpty);
      o.update(fresh: ['x'], hold: true);
      expect(o.shown, ['x'], reason: 'senarai kosong tidak menunggu');
    });
  });

  group('halaman siaran lama', () {
    ({bool full, List<FeedPostData> posts}) part(
            bool full, List<(String, double)> posts) =>
        (
          full: full,
          posts: [for (final (id, h) in posts) _post(id, hoursAgo: h)]
        );

    test('pertanyaan yang belum habis menentukan sempadan', () {
      final page = mergePostPages([
        part(true, [('a1', 1), ('a5', 5)]),
        part(false, [('b2', 2), ('b9', 9)]),
      ]);
      expect(_ids(page.posts), ['a1', 'b2', 'a5'],
          reason: 'b9 dibaca semula kemudian supaya tiada lubang');
      expect(page.next, isNotNull);
      expect(
          mergePostPages([
            part(false, [('x', 1)])
          ]).next,
          isNull);
      expect(mergePostPages([]).posts, isEmpty);
    });

    test('siaran grup dan yang dipadam tidak masuk', () {
      final page = mergePostPages([
        (
          full: false,
          posts: [
            _post('ok'),
            _post('grup', more: {'groupId': 'g'}),
            _post('padam', more: {'status': 'deleted'}),
            _post('auto', more: {'type': 'auto'}),
          ]
        ),
      ], myUid: 'me');
      expect(_ids(page.posts), ['ok']);
    });

    /// Pelayan tiruan dengan [all] siaran, terkini dahulu.
    PostPageReader server(List<FeedPostData> all, {List<int>? limits}) =>
        ({from, required limit, authors = const []}) async {
          limits?.add(limit);
          final at = [
            for (final p in all)
              if (from == null ||
                  (p.data['createdAt'] as Timestamp).compareTo(from) <= 0)
                p,
          ];
          return mergePostPages([
            (full: at.length >= limit, posts: at.take(limit).toList()),
          ], from: from);
        };

    test('semua siaran dibaca sekali, tiada yang tercicir atau berulang',
        () async {
      // Setiap tiga siaran berkongsi masa yang sama.
      final all = [
        for (var i = 0; i < 95; i++) _post('$i', hoursAgo: (i ~/ 3).toDouble()),
      ];
      final head = all.take(20).toList();
      final older = OlderPosts(server(all));
      var guard = 0;
      while (!older.state.done && guard++ < 50) {
        await older.more(after: head.last, limit: 10);
      }
      expect(older.state.failed, isFalse);
      expect(_ids(joinPosts(head, older.state.posts)), _ids(all));
    });

    test('gagal boleh dicuba lagi tanpa kehilangan tempat', () async {
      var down = true;
      final all = [for (var i = 0; i < 9; i++) _post('$i', hoursAgo: i + 1)];
      final ok = server(all);
      final older = OlderPosts(({from, required limit, authors = const []}) =>
          down
              ? Future.error(StateError('x'))
              : ok(from: from, limit: limit, authors: authors));
      await older.more(after: all[2], limit: 4);
      expect(older.state.failed, isTrue);
      expect(older.state.done, isFalse);
      down = false;
      await older.more(after: all[2], limit: 4);
      expect(older.state.failed, isFalse);
      expect(_ids(older.state.posts), ['2', '3', '4', '5']);
    });

    test('jawapan lambat selepas senarai dimuat semula diabaikan', () async {
      final all = [for (var i = 0; i < 9; i++) _post('$i', hoursAgo: i + 1)];
      final older = OlderPosts(server(all));
      final slow = older.more(after: all[2], limit: 4);
      older.reset();
      await slow;
      expect(older.state.posts, isEmpty);
      expect(older.state.busy, isFalse);
    });

    test('beberapa strim ikutan digabung selepas semuanya menjawab', () async {
      final merged = await mergePostStreams([
        Stream.value([_post('a', hoursAgo: 1), _post('c', hoursAgo: 3)]),
        Stream.value([_post('b', hoursAgo: 2)]),
      ]).toList().timeout(const Duration(seconds: 1), onTimeout: () => []);
      expect(merged.isEmpty || _ids(merged.last).join() == 'abc', isTrue);
      final first = await mergePostStreams([
        Stream.value([_post('a', hoursAgo: 1), _post('c', hoursAgo: 3)]),
        Stream.value([_post('b', hoursAgo: 2)]),
      ]).first;
      expect(_ids(first), ['a', 'b', 'c']);
      expect(
          mergePostStreams([
            Stream.value([_post('a')]),
            Stream<List<FeedPostData>>.error(StateError('x')),
          ]).first,
          throwsStateError);
    });
  });

  group('balasan kepada komen', () {
    FeedPostData c(String id, [String? parent]) => FeedPostData(id: id, data: {
          if (parent != null) 'parentCommentId': parent,
        });
    String show(List<FeedPostData> comments) => [
          for (final b in commentTree(comments))
            '${b.root.id}(${[
              for (final r in b.replies)
                r.to == null ? r.comment.id : '${r.comment.id}>${r.to!.id}'
            ].join(' ')})'
        ].join(' ');

    test('satu tahap, dengan siapa yang dijawab', () {
      expect(show([c('1'), c('2'), c('3', '1'), c('4', '3'), c('5', '1')]),
          '1(3 4>3 5) 2()');
    });

    test('induk yang tiada atau rekod berpusing tidak menyorok komen', () {
      expect(show([c('1', 'hilang'), c('2', '1')]), '1(2)');
      expect(show([c('1', '1')]), '1()');
      expect(show([c('1', '2'), c('2', '1')]), '1() 2()');
    });
  });

  group('kedai yang dimaksudkan', () {
    CheckinPlace shop(String name, String address, [double lat = 3.1]) =>
        CheckinPlace(
            name: name,
            address: address,
            provider: 'makanmana',
            lat: lat,
            lng: 101.6);
    final found = [
      shop('ZUS Coffee', 'Jalan Satu, Shah Alam', 3.1),
      shop('ZUS Coffee', 'Jalan Dua, Puncak Alam', 3.2),
      shop('Zus Coffee Lab', 'Jalan Tiga'),
    ];

    test('nama yang dikongsi memerlukan alamat yang sepadan', () {
      CheckinPlace? pick(String name, String area) =>
          sameShop(found, name: name, area: area);
      expect(pick('ZUS Coffee', 'Jalan Dua, Puncak Alam')?.lat, 3.2);
      expect(pick('zus coffee', 'Jalan Dua, Pun')?.lat, 3.2,
          reason: 'pelayan memotong alamat pada 60 aksara');
      expect(pick('ZUS Coffee', ''), isNull);
      expect(pick('ZUS Coffee Lab', '')?.address, 'Jalan Tiga');
      expect(pick('ZUS Coffee', 'Jalan Empat'), isNull);
      expect(pick('Kedai Lain', 'Jalan Satu, Shah Alam'), isNull);
    });

    FeedPostData about(String name, String area) =>
        _post('$name$area', more: {'placeName': name, 'areaLabel': area});
    const here = (latitude: 3.1, longitude: 101.6);

    test('setiap kedai dicari sekali, dan yang jauh tidak dikira', () async {
      var calls = 0;
      final places = ThreadPlaces((name, near, {required everywhere}) async {
        calls++;
        expect(everywhere, name == 'Zus Coffee Lab');
        return found;
      });
      final posts = [
        about('ZUS Coffee', 'Jalan Satu, Shah Alam'),
        about('ZUS Coffee', 'Jalan Satu, Shah Alam'),
        about('ZUS Coffee', 'Jalan Dua, Puncak Alam'),
        about('Zus Coffee Lab', ''),
        about('Tiada', 'Entah'),
        _post('tanpa kedai'),
      ];
      await places.locate(posts, here);
      expect(calls, 4);
      final s = places.state;
      expect(s.distanceOf(posts[0].data, here), closeTo(0, .01));
      expect(s.distanceOf(posts[2].data, here), closeTo(11.1, .2));
      expect(s.distanceOf(posts[4].data, here), isNull);
      expect(s.distanceOf(posts[5].data, here), isNull);
      expect(posts.every((p) => s.knows(p.data)), isTrue);
      expect(s.distanceOf(posts[2].data, (latitude: 3.0, longitude: 101.6)),
          isNull,
          reason: 'lebih 15 km');
      await places.locate(posts, here);
      expect(calls, 4);
      await places.locate(posts, (latitude: 3.5, longitude: 101.6));
      expect(calls, 8, reason: 'pengguna sudah berpindah jauh');
    });

    test('kegagalan dilaporkan dan boleh dicuba lagi', () async {
      var down = true;
      final places = ThreadPlaces((name, near, {required everywhere}) async {
        if (down) throw StateError('x');
        return found;
      });
      final posts = [about('ZUS Coffee', 'Jalan Satu, Shah Alam')];
      await places.locate(posts, here);
      expect(places.state.failed, isTrue);
      expect(places.state.knows(posts.single.data), isFalse);
      down = false;
      await places.locate(posts, here);
      expect(places.state.failed, isFalse);
      expect(places.state.distanceOf(posts.single.data, here), isNotNull);
    });

    test('kedai yang sudah dijumpai muncul sebelum yang lambat', () async {
      final slow = Completer<List<CheckinPlace>>();
      final places = ThreadPlaces((name, near, {required everywhere}) =>
          name == 'ZUS Coffee' ? Future.value(found) : slow.future);
      final fast = about('ZUS Coffee', 'Jalan Satu, Shah Alam');
      final done = places.locate([about('Lambat', 'X'), fast], here);
      await Future<void>.delayed(Duration.zero);
      expect(places.state.busy, isTrue);
      expect(places.state.distanceOf(fast.data, here), isNotNull);
      slow.complete(const []);
      await done;
      expect(places.state.busy, isFalse);
      expect(places.state.distanceOf(fast.data, here), isNotNull);
    });

    test('lebih banyak kedai daripada satu pusingan masih selesai', () async {
      final places =
          ThreadPlaces((name, near, {required everywhere}) async => const []);
      final posts = [for (var i = 0; i < 60; i++) about('Kedai $i', 'A')];
      for (var i = 0; i < 3; i++) {
        await places.locate(posts, here);
      }
      expect(posts.every((p) => places.state.knows(p.data)), isTrue);
    });
  });

  group('notifikasi', () {
    String? to(String type, String? link, [String? id = 'p1']) =>
        NotificationDestinationResolver.resolve(
            type: type, destinationId: id, deepLink: link);

    test('pautan umum pelayan dibawa ke siaran yang dimaksudkan', () {
      expect(to('social_comment', '/social'), '/social/post/p1');
      expect(to('social_reply', '/social'), '/social/post/p1');
      expect(to('social_comment', '/social', null), '/social');
      expect(to('social_comment', '/social/post/p9'), '/social/post/p9');
      expect(to('group_invite', '/social?tab=groups'), '/social?tab=groups');
      expect(to('social_follow', '/social', 'u1'), '/social',
          reason: 'ID itu ialah pengguna, bukan siaran');
    });
  });
}
