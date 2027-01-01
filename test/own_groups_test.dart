// Grup pada pelayan sendiri: simpanan dalam ingatan, servis dan skrinnya.
// test/fixtures/own_groups.json ialah jawapan sebenar own_data_groups_v1 dan
// own_data_threads_v1; peraturan pelayan diuji dalam own-data/test/groups.sql.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart' show User, UserInfo;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/notifications/notification_destination.dart';
import 'package:makan_mana/core/own_data/own_cache.dart';
import 'package:makan_mana/core/own_data/shop_submission.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/groups/group_activity.dart';
import 'package:makan_mana/features/groups/group_hub_screen.dart';
import 'package:makan_mana/features/groups/group_providers.dart';
import 'package:makan_mana/features/groups/invite_members_sheet.dart';
import 'package:makan_mana/features/groups/own/own_groups.dart';
import 'package:makan_mana/features/notifications/notification_providers.dart';
import 'package:makan_mana/features/pro/group_decision_screen.dart';
import 'package:makan_mana/features/social/own/own_social_service.dart';
import 'package:makan_mana/features/social/own/own_threads.dart';
import 'package:makan_mana/features/social/social_providers.dart';
import 'package:makan_mana/features/social/threads/mention_bar.dart';
import 'package:makan_mana/features/tongtong/tongtong_service.dart';
import 'package:makan_mana/repositories/auth_repository.dart';
import 'package:makan_mana/repositories/event_repository.dart';

typedef _Json = Map<String, dynamic>;

final _said =
    jsonDecode(File('test/fixtures/own_groups.json').readAsStringSync())
        as _Json;

_Json _answer(String key) => jsonDecode(jsonEncode(_said[key])) as _Json;

const _geng = 'id-1';

class _Ali implements User {
  @override
  String get uid => 'ali';
  @override
  List<UserInfo> get providerData => const [];
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Auth extends AuthRepository {
  _Auth() : super(firebaseReady: false);
  @override
  User? get currentUser => _Ali();
}

class _Server {
  final calls = <(String, _Json)>[];
  final answers = <String, FutureOr<_Json> Function(_Json)>{};

  Future<_Json> ask(String action,
      [Map<String, Object?> item = const {}]) async {
    final sent = jsonDecode(jsonEncode(item)) as _Json;
    calls.add((action, sent));
    final answer = answers[action];
    if (answer == null) throw const ShopException(ShopProblem.tryAgain);
    return jsonDecode(jsonEncode(await answer(sent))) as _Json;
  }

  List<_Json> of(String action) => [
        for (final (name, item) in calls)
          if (name == action) item,
      ];
}

/// Baris dalam senarai grup saya, dengan kiraan yang hanya ada di situ.
_Json _mine({int polls = 0, int bills = 0, _Json? latest}) => {
      'groups': [
        {
          ...(_answer('ali groups.status')['group'] as _Json),
          'openPolls': polls,
          'openBills': bills,
          'latest': latest,
        },
      ],
      'invites': <Object?>[],
    };

void main() {
  late _Server server, wall;
  late DateTime now;
  late OwnThreads threads;
  late OwnGroups groups;

  setUp(() {
    server = _Server();
    wall = _Server();
    now = DateTime(2027);
    threads = OwnThreads(
        uid: 'ali',
        ask: wall.ask,
        photos: 'https://x.test/threads',
        now: () => now);
    groups = OwnGroups(threads: threads, ask: server.ask, now: () => now);
    server.answers['mine'] = (_) => _mine(polls: 1);
    server.answers['open'] = (_) => _answer('ali groups.status');
    server.answers['bills'] = (_) => {'bills': <Object?>[]};
    wall.answers['feed'] = (_) => _answer('ali threads.feed');
    wall.answers['start'] = (_) => {
          'people': <Object?>[],
          'following': <String>[],
          'blocked': <String>[],
          'muted': <String>[],
          'saved': <String>[],
          'bring': false,
        };
    wall.answers['people'] = (_) => {'people': <Object?>[]};
  });
  tearDown(() {
    groups.dispose();
    threads.dispose();
  });

  group('simpanan', () {
    test('satu jawapan membawa semua grup saya', () async {
      expect(await groups.mine().first, [_geng]);
      expect((await groups.group(_geng).first)!['openPolls'], 1);
      expect(await groups.role(_geng).first, 'owner');
      expect(server.calls, hasLength(1), reason: 'tiada tanya setiap grup');
    });

    test('ahli, status dan undian dibaca sekali walaupun diminta serentak',
        () async {
      final (members, status, polls) = await (
        groups.members(_geng).first,
        groups.status(_geng).first,
        groups.polls(_geng).first,
      ).wait;
      expect([for (final m in members) m['uid']], ['ali', 'ravi', 'siti']);
      expect(status.single['mood'], 'Lapar');
      expect(polls.single['question'], 'Mana?');
      expect(server.of('open'), hasLength(1));
    });

    test('kiraan pada senarai kekal dan ikut apa yang berlaku', () async {
      await groups.mine().first;
      await groups.polls(_geng).first;
      expect((await groups.group(_geng).first)!['openPolls'], 1);
      server.answers['close'] = (_) {
        final poll = _answer('ali groups.vote')['poll'] as _Json;
        return {
          'poll': {...poll, 'status': 'closed'}
        };
      };
      await groups.closePoll('id-5');
      expect((await groups.polls(_geng).first).single['status'], 'closed');
      expect((await groups.group(_geng).first)!['openPolls'], 0);
    });

    test('yang dikosongkan hilang, bukan kekal lama', () async {
      _Json opened(String? words) => {
            ..._answer('ali groups.status'),
            'group': {
              ...(_answer('ali groups.status')['group'] as _Json),
              'pinnedAnnouncement': words,
            },
          };
      server.answers['edit'] = (item) => opened(
          (item['announcement'] as String).isEmpty ? null : 'Jam 8 malam');
      await groups.edit(_geng, {'announcement': 'Jam 8 malam'});
      expect((await groups.group(_geng).first)!['pinnedAnnouncement'],
          'Jam 8 malam');
      await groups.edit(_geng, {'announcement': ''});
      expect(await groups.group(_geng).first,
          isNot(contains('pinnedAnnouncement')));
    });

    test('grup yang tiada atau ditutup ialah null, bukan ralat', () async {
      server.answers['open'] =
          (_) => throw const ShopException(ShopProblem.unavailable);
      expect(await groups.group('lain').first, isNull);
      expect(await groups.members('lain').first, isEmpty);
    });

    test('server tidak menjawab ialah ralat, bukan "tiada grup"', () async {
      server.answers.clear();
      await expectLater(groups.mine().first, throwsA(isA<ShopException>()));
      await expectLater(
          groups.group(_geng).first, throwsA(isA<ShopException>()));
    });

    test('jemputan diterima: grup masuk, jemputan hilang', () async {
      server.answers['mine'] = (_) => _answer('siti groups.mine');
      server.answers['answer'] = (_) => _answer('siti groups.answer');
      final invite = (await groups.invites().first).single;
      expect(invite['inviterName'], 'ALI');
      await groups.answer(invite['id'] as String, accept: true);
      expect(server.of('answer').single, {'id': 'id-2', 'accept': true});
      expect(await groups.invites().first, isEmpty);
      expect(await groups.mine().first, [_geng]);
    });

    test('keluar menutup grup dan dindingnya', () async {
      await groups.mine().first;
      await threads.wall(_geng).first;
      server.answers['leave'] = (_) => {'groups': <Object?>[], 'invites': []};
      await groups.leave(_geng);
      expect(await groups.mine().first, isEmpty);
      expect(await groups.group(_geng).first, isNull);
    });

    test('bil ikut bayaran, dan kiraan pada grup turut berubah', () async {
      server.answers['mine'] = (_) => _mine(bills: 1);
      final bill = _answer('ali groups.bill');
      server.answers['bills'] = (_) => {
            'bills': [bill['bill']]
          };
      server.answers['pay'] = (_) => _answer('siti groups.pay');
      await groups.mine().first;
      final id = (await groups.bills().first).single['id'] as String;
      expect((await groups.bill(id).first)!['status'], 'active');
      await groups.pay(id, 'SITI', 'paid');
      expect((await groups.bills().first).single['status'], 'settled');
      expect((await groups.group(_geng).first)!['openBills'], 0);
    });

    test('baca semula hanya yang sedang dipapar', () async {
      final open = groups.members(_geng).listen((_) {});
      addTearDown(open.cancel);
      final posts = threads.wall(_geng).listen((_) {});
      addTearDown(posts.cancel);
      await pumpEventQueue();
      await groups.refreshGroup(_geng);
      expect(server.of('open'), hasLength(2));
      expect(wall.of('feed'), hasLength(2));
      expect(server.of('bills'), isEmpty);
    });
  });

  group('servis', () {
    late OwnSocialService service;
    setUp(() => service = OwnSocialService(groups, (_, __) async => 'ali/1.jpg',
        firebaseReady: false));

    test('siaran grup membawa grupnya dan muncul pada dinding itu sahaja',
        () async {
      await threads.wall(_geng).first;
      wall.answers['write'] = (_) {
        final post = (_answer('ali threads.feed')['posts'] as List).single;
        return {
          'posts': [
            {...post as _Json, 'id': 'baru', 'authorUid': 'ali'}
          ],
        };
      };
      await service.createPost(
          uid: 'ali', text: 'Jom', visibility: 'public', groupId: _geng);
      expect(wall.of('write').single, containsPair('group', _geng));
      expect([for (final p in await threads.wall(_geng).first) p.id],
          ['baru', 'id-3']);
    });

    test('pautan jemputan boleh disalin dan dikongsi', () async {
      server.answers['link'] = (_) => {
            'token': 'a' * 64,
            'linkId': 'b' * 64,
            'groupId': _geng,
            'expiresAt': '2027-01-08T00:00:00+00:00',
            'maxUses': null,
          };
      final link = await service.createGroupInviteLink(_geng);
      expect(isValidInviteUrl(link['url'] as String?), isTrue);
    });

    test('pautan tamat tempoh dibezakan daripada yang salah', () async {
      server.answers['peek'] = (_) => {'expired': true};
      await expectLater(service.getGroupInviteLinkInfo('x'),
          throwsA(predicate((e) => '$e'.contains('expire'))));
      server.answers['enter'] =
          (_) => throw const ShopException(ShopProblem.unavailable);
      await expectLater(service.joinGroupByInviteLink('x'),
          throwsA(predicate((e) => !'$e'.contains('expire'))));
    });

    test('grup boleh dilaporkan', () async {
      wall.answers['report'] = (_) => {'reported': true};
      await service.reportContent(targetType: 'group', targetId: _geng);
      expect(wall.of('report').single,
          allOf(containsPair('kind', 'group'), containsPair('id', _geng)));
    });
  });

  test('dua ahli bernama sama dapat dibezakan dalam satu bil', () {
    expect(distinctNames(['Foodie', 'Ali', 'Foodie', 'Foodie', 'Foodie 2']),
        ['Foodie', 'Ali', 'Foodie 2', 'Foodie 3', 'Foodie 2 2']);
  });

  test('gambar dan masa dalam bentuk yang dibaca skrin', () {
    expect(
        OwnCache.equal({
          'a': [1]
        }, {
          'a': [1]
        }),
        isTrue);
    expect(OwnCache.equal({'a': null}, {'b': null}), isFalse);
  });

  group('pemberitahuan', () {
    const ms = Locale('ms');
    for (final (kind, route, title) in [
      ('mention', '/social/post/x', 'Anda disebut'),
      ('group_invite', '/social?tab=groups', 'Jemputan grup baharu'),
      ('group_accepted', '/groups/x', 'Jemputan diterima'),
      ('bill', '/tong-tong/x', 'Bil baharu'),
      ('reply', '/social/post/x', null),
    ]) {
      test('$kind membuka $route', () {
        final notice = threadNotice(
            ThreadNotice('n', kind, 'siti', 'x', DateTime(2027), false));
        expect(
            NotificationDestinationResolver.resolve(
                type: notice.rawType, destinationId: notice.entityId),
            route);
        final l = AppLocalizations(ms);
        if (title != null) expect(l.t(notice.titleKey!), title);
        expect(l.t(notice.bodyKey!), isNot(notice.bodyKey));
      });
    }
  });

  group('menaip @nama', () {
    ({int start, String term})? at(String text, [int? cursor]) =>
        mentionAt(TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: cursor ?? text.length)));

    test('hanya perkataan yang sedang ditaip', () {
      expect(at('Jom @si'), (start: 4, term: 'si'));
      expect(at('@si'), (start: 0, term: 'si'));
      expect(at('Jom @s'), isNull, reason: 'terlalu pendek');
      expect(at('Jom @siti '), isNull);
      expect(at('a@b.com'), isNull, reason: 'emel');
      expect(at('@siti dan @al', 3), (start: 0, term: 'si'));
    });
  });

  // ------------------------------------------------------------------ skrin

  Widget app(Widget home) => ProviderScope(
        overrides: [
          firebaseReadyProvider.overrideWithValue(true),
          currentUidProvider.overrideWithValue('ali'),
          authRepositoryProvider.overrideWithValue(_Auth()),
          eventRepositoryProvider
              .overrideWithValue(EventRepository(firebaseReady: false)),
          socialClockProvider
              .overrideWith((ref) => Stream.value(DateTime.now())),
          ownThreadsProvider.overrideWithValue(threads),
          ownGroupsProvider.overrideWithValue(groups),
          socialServiceProvider.overrideWithValue(OwnSocialService(
              groups, (_, __) async => 'ali/1.jpg',
              firebaseReady: false)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ms'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('halaman grup: dinding, undian, dan ia kekal baharu',
      (tester) async {
    await tester.pumpWidget(app(const GroupHubScreen(groupId: _geng)));
    await settle(tester);
    expect(find.text('Geng Makan'), findsOneWidget);
    expect(
        find.textContaining('Jom @ali_1', findRichText: true), findsOneWidget);

    now = now.add(const Duration(seconds: 30));
    final before = wall.of('feed').length;
    await tester.pump(const Duration(seconds: 26));
    await settle(tester);
    expect(wall.of('feed').length, before + 1, reason: 'dibaca semula');

    server.answers['vote'] = (_) => _answer('ali groups.vote');
    await tester.tap(find.text('Undian').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('A'));
    await settle(tester);
    expect(server.of('vote').single, {'id': 'id-5', 'option': 'o0'});

    server.answers['close'] = (_) => {
          'poll': {
            ...(_answer('ali groups.vote')['poll'] as _Json),
            'status': 'closed',
          }
        };
    await tester.tap(find.text('Tutup undian'));
    await settle(tester);
    expect(server.of('close'), isEmpty, reason: 'ditanya dahulu');
    await tester.tap(find.widgetWithText(FilledButton, 'Tutup undian'));
    await settle(tester);
    expect(server.of('close').single, {'id': 'id-5'});
    expect(find.text('Ditutup'), findsWidgets);
    expect(find.text('Tutup undian'), findsNothing);

    // Ditinggalkan: tiada lagi permintaan.
    await tester.pumpWidget(const SizedBox());
    final calls = server.calls.length + wall.calls.length;
    await tester.pump(const Duration(minutes: 2));
    expect(server.calls.length + wall.calls.length, calls);
  });

  testWidgets('undian yang gagal diberitahu', (tester) async {
    await tester.pumpWidget(app(const GroupHubScreen(groupId: _geng)));
    await settle(tester);
    server.answers['vote'] =
        (_) => throw const ShopException(ShopProblem.limit);
    await tester.tap(find.text('Undian').last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('A'));
    await settle(tester);
    expect(find.text('Had untuk hari ini sudah dicapai. Cuba lagi nanti.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('undi dengan kod: kiraan rakan muncul sendiri', (tester) async {
    final session = _answer('ali groups.session');
    server.answers['session'] = (_) => session;
    server.answers['vote'] = (item) => session;
    await tester.pumpWidget(app(const GroupVoteScreen(sessionId: 'id-7')));
    await settle(tester);
    expect(find.text((session['poll'] as _Json)['code'] as String),
        findsOneWidget);
    expect(find.text('0 undian setakat ini'), findsOneWidget);
    for (final option in (session['poll'] as _Json)['options'] as List) {
      if ((option as _Json)['key'] == 'p2') option['votes'] = 1;
    }
    now = now.add(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    expect(find.text('1 undian setakat ini'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cadangan nama mengisi username', (tester) async {
    wall.answers['find'] = (_) => {
          'ids': ['siti', 'ali'],
          'people': _answer('ali groups.status')['people'],
        };
    final text = TextEditingController(text: 'Jom ');
    addTearDown(text.dispose);
    await tester.pumpWidget(app(Scaffold(
        body: Column(children: [
      TextField(controller: text),
      MentionBar(controller: text),
    ]))));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Jom @si');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('@ali_1'), findsNothing, reason: 'bukan diri sendiri');
    await tester.tap(find.text('@siti_1'));
    await tester.pump();
    expect(text.text, 'Jom @siti_1 ');
    expect(find.byType(InkWell), findsNothing);
  });

  test('ringkasan grup datang daripada satu jawapan', () async {
    server.answers['mine'] = (_) => _mine(polls: 2, bills: 1, latest: {
          'type': 'food_post',
          'text': 'Nasi lemak sedap',
          'displayName': 'SITI',
          'createdAt': '2026-12-31T10:00:00+00:00',
        });
    final container = ProviderContainer(overrides: [
      firebaseReadyProvider.overrideWithValue(true),
      currentUidProvider.overrideWithValue('ali'),
      authRepositoryProvider.overrideWithValue(_Auth()),
      ownThreadsProvider.overrideWithValue(threads),
      ownGroupsProvider.overrideWithValue(groups),
    ]);
    addTearDown(container.dispose);
    container.listen(myGroupIdsProvider, (_, __) {});
    await pumpEventQueue();
    final sub = container.listen(groupQuickStatsProvider(_geng), (_, __) {});
    await pumpEventQueue();
    final stats = sub.read();
    expect((stats.activePollCount, stats.unpaidBillCount), (2, 1));
    expect(stats.latestActivityText, contains('SITI'));
    expect(stats.latestPostTime, isNotNull);
    expect(server.calls, hasLength(1));
    expect(container.read(groupProvider(_geng)).value!.name, 'Geng Makan');
  });
}
