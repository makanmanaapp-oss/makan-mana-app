// Threads pada pelayan sendiri: simpanan dalam ingatan, servis, pemberitahuan
// dan pembersih gambar. Peraturan pelayan diuji dalam own-data/test/threads.sql.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/own_data/shop_submission.dart';
import 'package:makan_mana/core/services/clean_photo.dart';
import 'package:makan_mana/features/notifications/notification_model.dart';
import 'package:makan_mana/features/notifications/notification_providers.dart';
import 'package:makan_mana/features/social/own/own_social_service.dart';
import 'package:makan_mana/features/social/own/own_threads.dart';
import 'package:makan_mana/features/social/own/reported_threads_screen.dart';
import 'package:makan_mana/features/social/social_providers.dart';

import 'support/makanmana_golden_fonts.dart';

typedef _Json = Map<String, dynamic>;

_Json _post(String id, {String by = 'dia', _Json more = const {}}) => {
      'id': id,
      'authorUid': by,
      'displayName': 'Nama $by',
      'username': null,
      'photoUrl': null,
      'text': 'Siaran $id',
      'imageUrls': <String>[],
      'imageUrl': null,
      'postType': 'food_post',
      'visibility': 'public',
      'status': 'active',
      'createdAt': '2026-12-31T10:00:00.123456+00:00',
      'editedAt': null,
      'likeCount': 0,
      'likedBy': <String>[],
      ...more,
    };

_Json _person(String uid, [_Json more = const {}]) => {
      'uid': uid,
      'displayName': 'Nama $uid',
      'username': uid,
      'photoUrl': null,
      'followersCount': 0,
      ...more,
    };

/// Pelayan tiruan: satu jawapan bagi setiap tindakan, dan catatan panggilan.
class _Server {
  final calls = <(String, _Json)>[];
  final answers = <String, FutureOr<_Json> Function(_Json)>{
    'start': (_) => {
          'people': [_person('saya')],
          'following': <String>[],
          'blocked': <String>[],
          'muted': <String>[],
          'saved': <String>[],
          'bring': false,
        },
  };

  Future<_Json> ask(String action,
      [Map<String, Object?> item = const {}]) async {
    calls.add((action, jsonDecode(jsonEncode(item)) as _Json));
    final answer = answers[action];
    if (answer == null) throw const ShopException(ShopProblem.tryAgain);
    return jsonDecode(jsonEncode(await answer(item))) as _Json;
  }

  List<_Json> of(String action) => [
        for (final (name, item) in calls)
          if (name == action) item,
      ];
}

void main() {
  late _Server server;
  late DateTime now;
  late OwnThreads threads;

  OwnThreads make({
    Map<String, Object?> Function()? newcomer,
    Future<String?> Function()? check,
  }) =>
      OwnThreads(
        uid: 'saya',
        ask: server.ask,
        photos: 'https://x.supabase.co/storage/v1/object/public/threads',
        newcomer: newcomer ?? () => const {},
        check: check ?? () async => null,
        now: () => now,
      );

  setUp(() {
    server = _Server();
    now = DateTime(2027);
    groupPostIds.clear();
    threads = make();
  });
  tearDown(() => threads.dispose());

  void feed(List<_Json> posts,
          {List<_Json> also = const [], bool full = false}) =>
      server.answers['feed'] = (_) => {
            'posts': posts,
            'also': also,
            'people': [_person('dia')],
            'full': full,
          };

  test('siaran dalam bentuk yang dibaca kad: masa, gambar, pengarang',
      () async {
    feed([
      _post('a', more: {
        'imageUrls': ['u/1.jpg', 'https://lama.test/2.jpg'],
        'imageUrl': 'u/1.jpg',
      }),
    ]);
    final post = (await threads.public().first).single;
    expect(post.id, 'a');
    expect(post.data['createdAt'],
        Timestamp.fromDate(DateTime.utc(2026, 12, 31, 10, 0, 0, 123, 456)));
    expect(post.data['imageUrls'], [
      'https://x.supabase.co/storage/v1/object/public/threads/u/1.jpg',
      'https://lama.test/2.jpg',
    ]);
    expect(post.data.containsKey('editedAt'), isFalse);
    // Orang dalam jawapan itu tidak ditanya sekali lagi.
    expect((await threads.profile('dia').first).displayName, 'Nama dia');
    expect(server.calls, hasLength(1));
  });

  test('satu suka mengubah kad itu di semua skrin, yang lain kekal', () async {
    feed([_post('a'), _post('b')]);
    server.answers['like'] = (item) => {
          'posts': [
            _post('a', more: {
              'likeCount': item['on'] == true ? 1 : 0,
              'likedBy': [if (item['on'] == true) 'saya'],
            }),
          ],
        };
    final public = <List<FeedPostData>>[], top = <List<FeedPostData>>[];
    final subs = [
      threads.public().listen(public.add),
      threads.top().listen(top.add),
    ];
    await pumpEventQueue();
    final results = await Future.wait([threads.like('a'), threads.like('a')]);
    expect(results, [true, false], reason: 'suka kemudian batal');
    await pumpEventQueue();
    expect([for (final c in server.of('like')) c['on']], [true, false]);
    expect(
        [for (final list in public) list.first.data['likeCount']], [0, 1, 0]);
    expect(top.last.first.data['likeCount'], 0);
    expect(identical(public.first[1], public.last[1]), isTrue);
    for (final s in subs) {
      await s.cancel();
    }
  });

  test('suka yang ditolak tidak mengubah apa-apa dan tidak menyekat', () async {
    feed([_post('a')]);
    await threads.public().first;
    await expectLater(threads.like('a'), throwsA(isA<ShopException>()));
    server.answers['like'] = (_) => {
          'posts': [
            _post('a', more: {
              'likeCount': 1,
              'likedBy': ['saya'],
            }),
          ],
        };
    expect(await threads.like('a'), isTrue);
  });

  test('ralat hanya jika tiada apa-apa untuk ditunjuk', () async {
    await expectLater(threads.public().first, throwsA(isA<ShopException>()));
    feed([_post('a')]);
    expect(await threads.public().first, hasLength(1));
    server.answers.remove('feed');
    now = now.add(const Duration(minutes: 5));
    final seen = <Object>[];
    final sub = threads.public().listen(seen.add, onError: seen.add);
    await pumpEventQueue();
    expect(seen, hasLength(1));
    expect(seen.single, isA<List<FeedPostData>>());
    await sub.cancel();
  });

  test('banyak kad bertanya sekali sahaja', () async {
    server.answers['people'] = (item) => {
          'people': [
            for (final id in item['ids']! as List)
              if (id != 'tiada') _person(id as String),
          ],
        };
    server.answers['post'] = (item) => {
          'posts': [
            for (final id in item['ids']! as List)
              if (id != 'padam') _post(id as String),
          ],
          'also': <_Json>[],
          'people': <_Json>[],
        };
    final people = await Future.wait([
      for (final id in ['a', 'b', 'tiada']) threads.profile(id).first
    ]);
    expect([for (final p in people) p.exists], [true, true, false]);
    final posts = await Future.wait([
      for (final id in ['x', 'y', 'padam']) threads.post(id).first
    ]);
    expect([for (final p in posts) p?.id], ['x', 'y', null]);
    expect(server.of('people'), [
      {
        'ids': ['a', 'b', 'tiada']
      }
    ]);
    expect(server.of('post'), [
      {
        'ids': ['x', 'y', 'padam']
      }
    ]);
  });

  test('ikut: butang, bilangan pengikut dan suapan orang yang diikut',
      () async {
    feed([]);
    server.answers['follow'] = (item) => {
          'people': [
            _person('dia', {'followersCount': item['on'] == true ? 1 : 0}),
          ],
          'following': [if (item['on'] == true) 'dia'],
          'blocked': <String>[],
          'muted': <String>[],
          'saved': <String>[],
        };
    final mine = <Set<String>>[], feeds = <int>[], counts = <int>[];
    server.answers['people'] = (_) => {
          'people': [_person('dia')],
        };
    final subs = [
      threads.mine().listen((m) => mine.add(m.following)),
      threads.following().listen((posts) => feeds.add(posts.length)),
      threads.profile('dia').listen((p) => counts.add(p.followersCount)),
    ];
    await pumpEventQueue();
    server.answers['feed'] = (_) => {
          'posts': [_post('a')],
          'people': [
            _person('dia', {'followersCount': 1})
          ],
          'full': false,
        };
    await threads.follow('dia', true);
    await pumpEventQueue();
    expect(mine, [
      <String>{},
      {'dia'}
    ]);
    expect(feeds, [0, 1]);
    expect(counts, [0, 1]);
    await threads.follow('dia', false);
    await pumpEventQueue();
    expect(mine.last, isEmpty);
    for (final s in subs) {
      await s.cancel();
    }
  });

  test('siaran baharu muncul terus; yang dipadam hilang terus', () async {
    feed([_post('a')]);
    server.answers['write'] = (_) => {
          'posts': [_post('baru', by: 'saya')],
          'also': <_Json>[],
          'people': <_Json>[],
        };
    server.answers['remove'] = (_) => {'removed': true};
    final ids = <String>[];
    final sub = threads
        .public()
        .listen((posts) => ids.add(posts.map((p) => p.id).join(',')));
    await pumpEventQueue();
    expect(await threads.write({'text': 'Hai'}), 'baru');
    await threads.remove('a');
    await pumpEventQueue();
    expect(ids, ['a', 'baru,a', 'baru']);
    expect(await threads.post('a').first, isNull);
    await sub.cancel();
  });

  test('komen: dihantar, disunting, dipadam, dan seterusnya', () async {
    _Json comment(String id, [String text = 'Sedap']) => {
          'id': id,
          'postId': 'a',
          'authorUid': 'saya',
          'text': text,
          'status': 'active',
          'createdAt': '2026-12-31T11:00:00.000001Z',
        };
    server.answers['comments'] = (item) => {
          'posts': [
            _post('a', more: {'commentCount': 1})
          ],
          'comments': [comment(item.containsKey('after') ? 'k9' : 'k1')],
          'people': <_Json>[],
        };
    server.answers['comment'] = (item) => {
          'comment': comment('k2', item['text']! as String),
          'posts': [
            _post('a', more: {'commentCount': 2})
          ],
        };
    server.answers['edit_comment'] =
        (item) => {'comment': comment('k2', item['text']! as String)};
    server.answers['remove_comment'] = (_) => {
          'posts': [
            _post('a', more: {'commentCount': 1})
          ],
        };
    final seen = <String>[];
    final sub = threads.comments('a').listen((all) =>
        seen.add(all.map((c) => '${c.id}:${c.data['text']}').join(' ')));
    await pumpEventQueue();
    expect((await threads.post('a').first)!.data['commentCount'], 1,
        reason: 'kiraan pada kad sama dengan senarai komen');
    await threads.comment('a', 'Betul', parent: 'k1');
    expect(server.of('comment').single,
        {'id': 'a', 'text': 'Betul', 'parent': 'k1'});
    await threads.editComment('k2', 'Betul sangat');
    await threads.removeComment('k2');
    await pumpEventQueue();
    expect(seen, [
      'k1:Sedap',
      'k1:Sedap k2:Betul',
      'k1:Sedap k2:Betul sangat',
      'k1:Sedap',
    ]);
    final last = Timestamp.fromDate(DateTime.utc(2026, 12, 31, 11, 0, 0, 0, 1));
    expect((await threads.laterComments('a', last)).single.id, 'k9');
    expect(server.of('comments').last['after'], '2026-12-31T11:00:00.000001Z');
    await sub.cancel();
  });

  test('siaran lama: halaman seterusnya bermula pada masa yang tepat',
      () async {
    feed([_post('a')], full: true);
    final page = await threads.older(limit: 1);
    expect(page.posts.single.id, 'a');
    expect(page.next, page.posts.single.data['createdAt']);
    // Semua siaran pada saat yang sama: berhenti, bukan berpusing selamanya.
    expect((await threads.older(from: page.next, limit: 1)).next, isNull);
    expect(server.of('feed').last, {
      'kind': 'public',
      'limit': 1,
      'before': '2026-12-31T10:00:00.123456Z',
    });
  });

  test('sekat membuang siarannya dari skrin dengan segera', () async {
    feed([_post('a'), _post('b', by: 'lain')]);
    server.answers['block'] = (_) => {
          'people': <_Json>[],
          'following': <String>[],
          'blocked': ['dia'],
          'muted': <String>[],
          'saved': <String>[],
        };
    final ids = <String>[];
    final sub = threads
        .public()
        .listen((posts) => ids.add(posts.map((p) => p.id).join(',')));
    await pumpEventQueue();
    await threads.block('dia', true);
    await pumpEventQueue();
    expect(ids, ['a,b', 'b']);
    await sub.cancel();
  });

  test('siaran lama dibawa sekali, kemudian skrin dibaca semula', () async {
    final start = server.answers['start']!;
    server.answers['start'] = (item) async =>
        {...await start(item), 'bring': !item.containsKey('name')};
    server.answers['bring'] = (_) {
      feed([_post('lama')]);
      return {'brought': true};
    };
    feed([]);
    threads = make(
        newcomer: () => {'name': 'Aina', 'photo': null},
        check: () async => 'bukti');
    final ids = <String>[];
    final subs = [
      threads.mine().listen((_) {}),
      threads
          .public()
          .listen((posts) => ids.add(posts.map((p) => p.id).join(','))),
    ];
    await pumpEventQueue();
    expect(server.of('bring'), [
      {'check': 'bukti'}
    ]);
    expect(server.of('start'), [
      <String, dynamic>{},
      {'name': 'Aina', 'photo': null},
      <String, dynamic>{},
    ]);
    expect(ids, ['', 'lama']);
    for (final s in subs) {
      await s.cancel();
    }
  });

  test('pelayan lama tidak menjawab: Threads tetap berjalan', () async {
    final start = server.answers['start']!;
    server.answers['start'] =
        (item) async => {...await start(item), 'bring': true};
    threads = make(newcomer: () => {'name': 'Aina'});
    final sub = threads.mine().listen((_) {});
    await pumpEventQueue();
    expect(server.of('bring'), hasLength(1));
    expect(server.of('start').last, {'name': 'Aina'});
    await threads.refresh();
    expect(server.of('bring'), hasLength(1), reason: 'sekali setiap sesi');
    await sub.cancel();
  });

  test('dibuka semula: hanya yang dipapar dan sudah lama dibaca lagi',
      () async {
    feed([_post('a')]);
    await threads.top().first;
    final sub = threads.public().listen((_) {});
    await pumpEventQueue();
    await threads.refresh(olderThan: const Duration(minutes: 1));
    expect(server.of('feed'), hasLength(2));
    now = now.add(const Duration(minutes: 2));
    await threads.refresh(olderThan: const Duration(minutes: 1));
    expect([for (final f in server.of('feed')) f['kind']],
        ['top', 'public', 'public']);
    await sub.cancel();
  });

  test('membuka profil demi profil tidak membaca semula senarai ikutan',
      () async {
    await threads.mine().first;
    now = now.add(const Duration(minutes: 1));
    await threads.mine().first;
    expect(server.of('start'), hasLength(1));
    now = now.add(const Duration(minutes: 5));
    await threads.mine().first;
    await pumpEventQueue();
    expect(server.of('start'), hasLength(2));
  });

  test('jawapan yang bukan bentuk kita ialah kegagalan, bukan ranap', () async {
    feed([
      {'id': 5}
    ]);
    await expectLater(threads.public().first, throwsA(isA<ShopException>()));
  });

  group('pemberitahuan', () {
    setUp(() {
      server.answers['notices'] = (_) => {
            'people': [_person('dia')],
            'notices': [
              {
                'id': 'like:a:dia',
                'kind': 'like',
                'actor': 'dia',
                'post_id': 'a',
                'at': '2026-12-31T12:00:00Z',
                'seen': false,
              },
              {
                'id': 'follow:dia',
                'kind': 'follow',
                'actor': 'dia',
                'post_id': null,
                'at': '2026-12-31T09:00:00Z',
                'seen': false,
              },
            ],
          };
    });

    MakanNotification old(String id, _Json more) =>
        MakanNotification.fromMap(id, {
          'createdAt': DateTime.utc(2026, 12, 31, 10),
          ...more,
        });

    test('bersama yang lain, tanpa peristiwa yang sama dua kali', () async {
      final others = Stream.value([
        old('f1', {
          'type': 'social_reaction',
          'actorUid': 'dia',
          'entityId': 'a',
        }),
        old('f2', {'type': 'group_invite'}),
      ]);
      final list = await withThreadNotices(others, threads.notices())
          .firstWhere((l) => l.length == 3);
      expect([for (final n in list) n.id],
          ['threads:like:a:dia', 'f2', 'threads:follow:dia']);
      expect(list.first.type, MakanNotificationType.socialReaction);
      expect(list.first.titleKey, 'notificationSocialReactionTitle');
      expect(list.last.entityId, 'dia');
    });

    test('satu sumber yang gagal tidak menyembunyikan yang satu lagi',
        () async {
      expect(
          await withThreadNotices(Stream.error('x'), threads.notices()).first,
          hasLength(2));
      server.answers.remove('notices');
      threads = make();
      expect(
          await withThreadNotices(
                  Stream.value([old('f2', {})]), threads.notices())
              .first,
          hasLength(1));
      await expectLater(
          withThreadNotices(Stream.error('x'), threads.notices()).first,
          throwsA(anything));
    });

    test('dibaca satu, kemudian semuanya', () async {
      server.answers['seen'] = (_) => {'seen': true};
      final repo = NotificationRepository(
          uid: 'saya', firebaseReady: false, threads: threads);
      await threads.notices().first;
      await repo.markRead('threads:like:a:dia');
      expect([for (final n in await threads.notices().first) n.seen],
          [true, false]);
      await repo.markAllRead(['threads:follow:dia', 'f2']);
      await pumpEventQueue();
      expect(server.of('seen'), [
        {'id': 'like:a:dia'},
        <String, dynamic>{},
      ]);
      expect([for (final n in await threads.notices().first) n.seen],
          [true, true]);
    });
  });

  group('servis', () {
    late OwnSocialService service;
    late List<(int, String)> kept;
    setUp(() {
      kept = [];
      service = OwnSocialService(threads, (bytes, type) async {
        kept.add((bytes.length, type));
        return 'u/${kept.length}.jpg';
      }, firebaseReady: false);
      server.answers['write'] = (_) => {
            'posts': [_post('baru', by: 'saya')],
          };
      server.answers['report'] = (_) => {'reported': true};
    });

    test('gambar dahulu, kemudian siaran dengan tempatnya', () async {
      final dir = await Directory.systemTemp.createTemp('own_threads');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/a.jpg')..writeAsBytesSync(_jpeg());
      final steps = <String>[];
      expect(
          await service.createPost(
            uid: 'saya',
            text: 'Nasi lemak',
            images: [file, file],
            onUploadProgress: (done, total) => steps.add('$done/$total'),
            postType: 'checkin',
            placeName: 'Kedai Ali',
            checkinPlace: const {'placeId': 'src-1', 'name': 'Kedai Ali'},
            userRating: 4,
          ),
          'baru');
      expect(steps, ['1/2', '2/2']);
      expect(kept.first.$2, 'image/jpeg');
      expect(server.of('write').single, {
        'text': 'Nasi lemak',
        'postType': 'checkin',
        'visibility': 'public',
        'photos': ['u/1.jpg', 'u/2.jpg'],
        'place': {'id': 'src-1', 'name': 'Kedai Ali'},
        'userRating': 4,
      });
    });

    test('fail yang bukan gambar tidak dihantar', () async {
      await expectLater(
          service.keepPhoto(Uint8List.fromList(utf8.encode('<svg/>'))),
          throwsA(isA<ShopException>()));
      expect(kept, isEmpty);
    });

    test('laporan sampai kepada jenis yang betul', () async {
      await service.reportContent(targetType: 'post', targetId: 'a');
      await service.reportContent(
          targetType: 'comment',
          targetId: 'k1',
          reason: 'feed_posts/a/comments/k1');
      await service.reportContent(targetType: 'user', targetUid: 'dia');
      expect([for (final r in server.of('report')) '${r['kind']} ${r['id']}'],
          ['post a', 'comment k1', 'person dia']);
    });

    test('siaran grup tidak pergi ke sini', () async {
      groupPostIds.add('g1');
      await expectLater(service.toggleLike('g1'), throwsA(anything));
      await expectLater(
          service.addComment(postId: 'g1', text: 'Hai', author: const {}),
          throwsA(anything));
      expect(server.calls, isEmpty);
    });

    test('sebab penolakan yang jujur', () {
      expect(threadsProblemKey(const ShopException(ShopProblem.limit)),
          'threadsLimit');
      expect(threadsProblemKey(StateError('x'), 'imageUploadFailed'),
          'imageUploadFailed');
    });
  });

  test('profil sendiri menindih rekod akaun, tetapi bukan pelannya', () async {
    server.answers['people'] = (_) => {
          'people': [
            _person('saya', {'photoUrl': 'u/muka.jpg'})
          ],
        };
    final doc = await withOwnProfile(
            Stream.value({'plan': 'pro', 'displayName': 'Lama'}),
            threads.profile('saya'))
        .firstWhere((d) => d?['displayName'] != 'Lama');
    expect(doc, containsPair('plan', 'pro'));
    expect(doc, containsPair('displayName', 'Nama saya'));
    expect(doc!['photoUrl'], endsWith('/threads/u/muka.jpg'));
  });

  group('laporan kepada pentadbir', () {
    Future<void> pump(WidgetTester tester, String lang) async {
      tester.view
        ..physicalSize = const Size(320, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [ownThreadsProvider.overrideWithValue(threads)],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: Locale(lang),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: const ReportedThreadsScreen(),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('disemak satu demi satu, tanpa melimpah', (tester) async {
      await tester.runAsync(loadMakanManaGoldenFonts);
      _Json report(String kind, String id) => {
            'kind': kind,
            'id': id,
            'post_id': kind == 'person' ? null : 'a',
            'author': 'Muhammad Kumaravel bin Nurhaliza',
            'text': kind == 'person' ? '' : 'Siaran yang panjang ' * 8,
            'photos': <String>[],
            'hidden': kind == 'post',
            'reports': 3,
            'reasons': ['Spam', 'Meniru orang lain'],
          };
      server.answers['waiting'] = (_) => {
            'waiting': [
              report('post', 'a'),
              report('comment', 'k1'),
              report('person', 'dia'),
            ],
          };
      server.answers['decide'] = (_) => {
            'done': true,
          };
      for (final lang in ['ms', 'en', 'zh', 'ta']) {
        await pump(tester, lang);
      }
      await tester.tap(find.byKey(const ValueKey('reported-hide-dia')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reported-show-a')));
      await tester.pumpAndSettle();
      expect(server.of('decide'), [
        {'kind': 'person', 'id': 'dia', 'show': false},
        {'kind': 'post', 'id': 'a', 'show': true},
      ]);
    });
  });

  group('gambar tanpa maklumat tersembunyi', () {
    Future<(int, int)> size(Uint8List bytes) async {
      final image =
          (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
      return (image.width, image.height);
    }

    bool has(Uint8List bytes, String secret) =>
        latin1.decode(bytes).contains(secret);

    testWidgets('JPEG: lokasi dan ulasan hilang, arah putaran kekal',
        (tester) async {
      final dirty = _jpeg(turn: 6, secret: 'LOKASI-SAYA');
      expect(has(dirty, 'LOKASI-SAYA'), isTrue);
      final clean = cleanPhoto(dirty)!;
      expect(has(clean, 'LOKASI-SAYA'), isFalse);
      expect(photoType(clean), 'image/jpeg');
      // Gambar 3x2 yang diputar 90 darjah dibaca sebagai 2x3.
      await tester.runAsync(() async {
        expect(await size(dirty), (2, 3));
        expect(await size(clean), (2, 3));
        expect(await size(cleanPhoto(_jpeg())!), (3, 2));
      });
    });

    testWidgets('PNG dan WebP', (tester) async {
      final webp = File('assets/images/shop_types/kopi.webp').readAsBytesSync();
      final extra = BytesBuilder()
        ..add(webp)
        ..add(ascii.encode('EXIF'))
        ..add([11, 0, 0, 0])
        ..add(ascii.encode('LOKASI-SAYA'))
        ..addByte(0);
      final dirty = extra.toBytes();
      ByteData.sublistView(dirty).setUint32(4, dirty.length - 8, Endian.little);
      final clean = cleanPhoto(dirty)!;
      expect(has(clean, 'LOKASI-SAYA'), isFalse);
      await tester.runAsync(() async {
        expect(await size(clean), await size(webp));
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawPaint(ui.Paint());
        final image = await recorder.endRecording().toImage(4, 5);
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!
            .buffer
            .asUint8List();
        final text = utf8.encode('Comment\u0000LOKASI-SAYA');
        final tagged = (BytesBuilder()
              ..add(png.sublist(0, 33))
              ..add([0, 0, 0, text.length])
              ..add(ascii.encode('tEXt'))
              ..add(text)
              ..add([0, 0, 0, 0])
              ..add(png.sublist(33)))
            .toBytes();
        final cleaned = cleanPhoto(tagged)!;
        expect(cleaned, png);
        expect(await size(cleaned), (4, 5));
      });
    });

    test('fail terputus atau jenis lain ditolak', () {
      final jpeg = _jpeg();
      expect(cleanPhoto(jpeg.sublist(0, jpeg.length - 30)), isNull);
      expect(cleanPhoto(Uint8List.fromList([0xff, 0xd8, 0xff])), isNull);
      expect(cleanPhoto(Uint8List(0)), isNull);
      expect(cleanPhoto(Uint8List.fromList(ascii.encode('GIF89a..........'))),
          isNull);
    });
  });
}

/// Gambar JPEG sebenar 3x2, dengan EXIF dan ulasan jika diminta.
Uint8List _jpeg({int? turn, String? secret}) {
  final plain = base64Decode(_plainJpeg);
  Uint8List part(int kind, List<int> body) => Uint8List.fromList([
        0xff, kind, (body.length + 2) >> 8, (body.length + 2) & 255, ...body, //
      ]);
  return Uint8List.fromList([
    ...plain.sublist(0, 2),
    if (turn != null)
      ...part(0xe1, [
        ...ascii.encode('Exif'), 0, 0, //
        0x49, 0x49, 42, 0, 8, 0, 0, 0, 1, 0, // satu medan, little-endian
        0x12, 1, 3, 0, 1, 0, 0, 0, turn, 0, 0, 0, 0, 0, 0, 0,
        ...ascii.encode(secret ?? ''),
      ]),
    if (secret != null) ...part(0xfe, ascii.encode(secret)),
    ...plain.sublist(2),
    if (secret != null) ...ascii.encode(secret),
  ]);
}

const _plainJpeg =
    '/9j/4AAQSkZJRgABAQAAAAAAAAD/2wBDAA0JCgsKCA0LCgsODg0PEyAVExISEyccHhcgLikx'
    'MC4pLSwzOko+MzZGNywtQFdBRkxOUlNSMj5aYVpQYEpRUk//2wBDAQ4ODhMREyYVFSZPNS01'
    'T09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0//wAAR'
    'CAACAAMDASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAb/xAAaEAEAAQUAAAAAAAAA'
    'AAAAAAAAAQIDE1OS/8QAFAEBAAAAAAAAAAAAAAAAAAAABf/EABQRAQAAAAAAAAAAAAAAAAAA'
    'AAD/2gAMAwEAAhEDEQA/AIbPe219SAYPP//Z';
