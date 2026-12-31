// Badge: tiga kategori (Pemula, Pertengahan, Legend) dengan KPI sendiri.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/constants/app_constants.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/own_data/shop_submission.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/saved_places/own_my_shops.dart';
import 'package:makan_mana/core/services/app_prefs.dart';
import 'package:makan_mana/core/widgets/food_badge.dart';
import 'package:makan_mana/features/badges/badge_board.dart';
import 'package:makan_mana/features/badges/badge_catalog.dart';
import 'package:makan_mana/features/badges/badge_counts.dart';
import 'package:makan_mana/features/badges/badge_nudges.dart';
import 'package:makan_mana/features/badges/badge_screen.dart';
import 'package:makan_mana/features/badges/badge_watcher.dart';
import 'package:makan_mana/features/badges/badge_widgets.dart';
import 'package:makan_mana/features/groups/wall_cards.dart';
import 'package:makan_mana/features/groups/wall_share.dart';
import 'package:makan_mana/features/saved_places/saved_places_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);

String _token(String uid) =>
    'x.${base64Url.encode(utf8.encode(jsonEncode({'sub': uid})))}.y';

/// Peraturan yang sama seperti own_data_badges_v1: kiraan tidak pernah turun,
/// peringkat yang dicapai kekal, dan paling banyak tiga badge ditunjuk.
class _Server {
  final done = <String, Map<BadgeArt, int>>{};
  final seen = <String, Map<BadgeArt, int>>{};
  final shown = <String, List<BadgeArt>>{};
  final asked = <Map<String, dynamic>>[];
  final hold = <Completer<void>>[];
  int status = 200;

  int _level(String uid, BadgeArt a) =>
      kBadgeGoals[a]!.where((g) => g <= (done[uid]?[a] ?? 0)).length;

  late final client = MockClient((r) async {
    final uid = jsonDecode(utf8.decode(
            base64Url.decode(r.headers['authorization']!.split('.')[1])))['sub']
        as String;
    final body = jsonDecode(r.body) as Map<String, dynamic>;
    expect(body.remove('about'), 'badges');
    final answer = await reply(uid, body);
    return http.Response(answer == null ? '{}' : jsonEncode(answer),
        answer == null ? status : 200);
  });

  Future<Map<String, dynamic>?> reply(
      String uid, Map<String, dynamic> body) async {
    asked.add(body);
    if (hold.isNotEmpty) await hold.removeAt(0).future;
    if (status != 200) return null;
    final item = body['item'] as Map<String, dynamic>;
    switch (body['action']) {
      case 'sync':
        (item['counts'] as Map?)?.forEach((id, n) {
          final art = BadgeWords.read(id)!, mine = done[uid] ??= {};
          if ((n as int) > (mine[art] ?? 0)) mine[art] = n;
        });
      case 'seen':
        seen[uid] = {for (final a in BadgeArt.values) a: _level(uid, a)};
      case 'show':
        shown[uid] = [
          for (final id in item['badges'] as List) BadgeWords.read(id)!
        ];
      case 'of':
        final who = item['id'] as String;
        return {
          'badges': [
            for (final a in shown[who] ?? const <BadgeArt>[])
              {'id': a.name, 'level': _level(who, a)},
            {'id': 'badgeMasaDepan', 'level': 2},
          ],
        };
    }
    return {
      'badges': [
        for (final a in BadgeArt.values)
          {
            'id': a.name,
            'goals': kBadgeGoals[a],
            'done': done[uid]?[a] ?? 0,
            'reached': [
              for (var i = 0; i < _level(uid, a); i++)
                '2027-01-0${i + 1}T04:00:00+00:00'
            ],
            'seen': seen[uid]?[a] ?? 0,
            'shown': switch (shown[uid]?.indexOf(a) ?? -1) {
              -1 => null,
              final i => i + 1,
            },
          },
        {
          'id': 'badgeMasaDepan',
          'goals': [1, 2, 3],
          'done': 0,
          'reached': [],
          'seen': 0,
          'shown': null
        },
      ],
    };
  }

  List<Object?> get actions => [for (final a in asked) a['action']];
  List<Map> get counts => [
        for (final a in asked)
          if (a['action'] == 'sync' && (a['item'] as Map)['counts'] != null)
            (a['item'] as Map)['counts'] as Map
      ];
}

/// Tanpa HTTP: strim rangkaian tidak bergerak di bawah jam ujian widget.
class _Direct extends OwnMyShops {
  _Direct() : super(_on, _server.client, () async => null);

  @override
  Future<Map<String, dynamic>> badges(String uid, String action,
          [Map<String, Object?> item = const {}]) async =>
      await _server.reply(uid, {'action': action, 'item': item}) ??
      (throw const ShopException(ShopProblem.tryAgain));
}

late SharedPreferences _prefs;
late _Server _server;
final _uid = StateProvider<String>((ref) => 'aku');

/// Apa yang telefon akan kira, dan sumber mana yang diminta.
Map<BadgeArt, int> _facts = {};
final _read = <Set<BadgeSource>>[];

List<Override> _overrides({OwnMyShops? Function(Ref ref)? own}) => [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
      ownMyShopsProvider.overrideWith(own ??
          (ref) => OwnMyShops(_on, _server.client,
              () async => _token(ref.read(currentUidProvider)))),
      badgeFactsProvider.overrideWithValue((uid, sources) async {
        _read.add(sources);
        return {
          for (final s in sources)
            for (final a in s.arts)
              if (_facts[a] case final n?) a: n
        };
      }),
    ];

ProviderContainer _container() {
  final c = ProviderContainer(overrides: _overrides());
  addTearDown(c.dispose);
  c.listen(badgeBoardProvider, (_, __) {});
  return c;
}

Future<void> _settle([int turns = 60]) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  String lang = 'ms',
  double width = 390,
  double scale = 1,
  bool dark = false,
  bool own = true,
}) async {
  tester.view
    ..physicalSize = Size(width, 860)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Widget page(String name) => Scaffold(body: Text('halaman $name'));
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: _overrides(own: (_) => own ? _Direct() : null),
    child: MaterialApp.router(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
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
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      routerConfig: GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => home),
        GoRoute(path: RoutePaths.badges, builder: (_, __) => page('badge')),
        GoRoute(path: RoutePaths.login, builder: (_, __) => page('masuk')),
        GoRoute(path: '/lain', builder: (_, __) => page('lain')),
      ]),
    ),
  ));
  await tester.pump(); // GoRouter membuka halaman pertama selepas bingkai ini.
}

String _t(String key, [String lang = 'ms']) =>
    AppLocalizations(Locale(lang)).t(key);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
    _server = _Server();
    _facts = {};
    _read.clear();
  });

  group('KPI', () {
    test('sama dengan angka dalam pangkalan data', () {
      final sql = [
        for (final name in const [
          '20270106100000_own_data_badges',
          '20270107100000_own_data_special_badge',
        ])
          File('supabase/migrations/$name.sql').readAsStringSync(),
      ].join();
      final rows =
          RegExp(r"\('(\w+)',(\d+),'\{([\d,]+)\}'\)").allMatches(sql).toList();
      expect(rows, hasLength(BadgeArt.values.length));
      for (final m in rows) {
        final art = BadgeWords.read(m[1]);
        expect(art, isNotNull, reason: m[1]);
        expect(art!.index + 1, int.parse(m[2]!), reason: m[1]);
        expect(kBadgeGoals[art], m[3]!.split(',').map(int.parse), reason: m[1]);
      }
    });

    test('setiap badge ada KPI, nama dan cara dalam empat bahasa', () {
      for (final art in BadgeArt.values) {
        final goals = kBadgeGoals[art]!;
        expect(goals, hasLength(art == BadgeArt.sifuSeribu ? 1 : 3));
        expect(goals.first, greaterThan(0));
        expect(goals, [...goals]..sort());
        expect(goals.toSet(), hasLength(goals.length));
        for (final lang in ['ms', 'en', 'zh', 'ta']) {
          final words = AppLocalizations.valuesForTesting(Locale(lang));
          for (final key in [art.nameKey, art.howKey, art.unitKey]) {
            expect(words[key], isNotEmpty, reason: '$lang $key');
          }
        }
      }
    });

    test('tiada gambar atau emoji babi dalam app', () {
      final pig = RegExp('Icons\\.savings|piggy|🐷|🐖|🐽|🥓', unicode: true);
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        expect(pig.hasMatch(file.readAsStringSync()), isFalse,
            reason: file.path);
      }
    });
  });

  group('kiraan', () {
    // Waktu Malaysia ialah UTC+8.
    Timestamp my(int day, int hour, [int minute = 0]) =>
        Timestamp.fromDate(DateTime.utc(2027, 3, day, hour, minute)
            .subtract(const Duration(hours: 8)));
    Map<String, dynamic> visit(String shop, Timestamp at) =>
        {'type': 'checkin', 'placeId': shop, 'createdAt': at};

    test('check-in malam dan pagi ikut waktu Malaysia, sekali sehari', () {
      final got = countPosts('aku', [
        visit('a', my(1, 0)),
        visit('b', my(1, 4, 59)), // malam yang sama
        visit('a', my(2, 3)),
        visit('c', my(1, 5)),
        visit('c', my(1, 8, 59)), // pagi yang sama
        visit('d', my(3, 9)),
        visit('e', my(3, 23, 59)),
        {...visit('z', my(4, 1)), 'status': 'deleted'},
        {'type': 'status', 'createdAt': my(5, 1), 'placeId': 'y'},
      ], {
        'a',
        'pernah'
      });
      expect(got[BadgeArt.kelawarMakan], 2);
      expect(got[BadgeArt.ayamBerkokok], 1);
      expect(got[BadgeArt.kakiMakan], 6); // a b c d e pernah
    });

    test('kedai tanpa id dikira ikut namanya, bukan dua kali', () {
      final got = countPosts('aku', [
        {'type': 'checkin', 'placeName': 'Warung Kak Ros'},
        {'type': 'checkin', 'placeName': ' warung kak ros '},
        {'type': 'checkin'},
      ], const {});
      expect(got[BadgeArt.kakiMakan], 1);
      expect(got[BadgeArt.kelawarMakan], 0);
    });

    test('suka sendiri tidak dikira, dan gambar dikira setiap siaran', () {
      final got = countPosts('aku', [
        {
          'likedBy': ['aku', 'b', 'c', 'c'],
          'imageUrls': ['x', 'y']
        },
        {
          'likedBy': ['aku'],
          'imageUrl': 'x'
        },
        {'imageUrl': '', 'imageUrls': <String>[]},
        {'likedBy': 'rosak'},
      ], const {});
      expect(got[BadgeArt.kataOrangSedap], 2);
      expect(got[BadgeArt.kameraDulu], 2);
    });

    test('komen: siaran orang lain sahaja, sekali setiap siaran', () {
      expect(
          countCommentedPosts([
            (post: 'p1', data: {}),
            (post: 'p1', data: {}),
            (post: 'p2', data: {'status': 'active'}),
            (post: 'p3', data: {'status': 'deleted'}),
            (post: 'saya', data: {}),
          ], {
            'saya'
          }),
          2);
    });

    test('bil dan belanja', () {
      expect(
          countSettledBills([
            {
              'status': 'settled',
              'participants': [{}, {}]
            },
            {
              'status': 'settled',
              'participants': [{}]
            },
            {
              'status': 'open',
              'participants': [{}, {}]
            },
          ]),
          1);
      expect(
          countSpendingDays([
            {'dateKey': '2027-03-01'},
            {'dateKey': '2027-03-01'},
            {'dateKey': '2027-03-02'},
            {},
          ]),
          2);
    });
  });

  group('papan', () {
    test('memaparkan yang disimpan dahulu, kemudian mengira semuanya',
        () async {
      _server.done['aku'] = {BadgeArt.kakiMakan: 4};
      _facts = {BadgeArt.kakiMakan: 5, BadgeArt.kameraDulu: 1};
      final c = _container();
      final first = await c.read(badgeBoardProvider.future);
      expect(first![BadgeArt.kakiMakan].done, 4);
      expect(first.reachedAt(1), 0);
      await _settle();
      final board = c.read(badgeBoardProvider).value!;
      expect(board[BadgeArt.kakiMakan].level, 1);
      expect(board[BadgeArt.kameraDulu].done, 1);
      expect(board.fresh.single.art, BadgeArt.kakiMakan);
      expect(_server.counts.single, {'kakiMakan': 5, 'kameraDulu': 1});
      expect(_read.single, BadgeSource.values.toSet());
      // Hari yang sama: tidak dibaca semula.
      final again = _container();
      await again.read(badgeBoardProvider.future);
      await _settle();
      expect(_read, hasLength(1));
    });

    test('badge yang sudah Legend tidak dibaca lagi', () async {
      _server.done['aku'] = {
        BadgeArt.jimatBijak: 100,
        BadgeArt.kakiMakan: 100,
        BadgeArt.lidahJujur: 50,
      };
      final c = _container();
      await c.read(badgeBoardProvider.future);
      await _settle();
      expect(_read.single, isNot(contains(BadgeSource.spending)));
      expect(_read.single, contains(BadgeSource.posts));
      // Lidah Jujur sudah Legend, jadi ulasan lama tidak dikira lagi; badge
      // khas masih dikejar dan dikira oleh pelayan sendiri.
      expect(_read.single, isNot(contains(BadgeSource.reviews)));
      expect(_read.single, contains(BadgeSource.own));
    });

    test('leretan spin tidak hilang jika rangkaian gagal', () async {
      final prefs = AppPrefs(_prefs);
      await prefs.setBadgesCountedAt('aku', DateTime.now());
      await prefs.setSpinLikesFor('aku', 5);
      final c = _container();
      await c.read(badgeBoardProvider.future);
      final notifier = c.read(badgeBoardProvider.notifier);
      _server.status = 503;
      await notifier.recount({BadgeSource.spins});
      expect(prefs.spinLikesFor('aku'), 5);
      expect(c.read(badgeBoardProvider).value![BadgeArt.ikutTakdir].done, 0);
      _server.status = 200;
      await notifier.recount({BadgeSource.spins});
      expect(prefs.spinLikesFor('aku'), 0);
      expect(c.read(badgeBoardProvider).value![BadgeArt.ikutTakdir].level, 1);
      await prefs.setSpinLikesFor('aku', 1);
      await notifier.recount({BadgeSource.spins});
      expect(c.read(badgeBoardProvider).value![BadgeArt.ikutTakdir].done, 6);
    });

    test('jawapan pertama yang lambat tidak menimpa kiraan baharu', () async {
      await AppPrefs(_prefs).setBadgesCountedAt('aku', DateTime.now());
      _facts = {BadgeArt.kakiMakan: 30};
      final gate = Completer<void>();
      _server.hold.add(gate);
      final c = _container();
      final count =
          c.read(badgeBoardProvider.notifier).recount({BadgeSource.posts});
      await _settle();
      gate.complete();
      await count;
      await _settle();
      expect(c.read(badgeBoardProvider).value![BadgeArt.kakiMakan].done, 30);
    });

    test('permulaan yang gagal dibaiki oleh kiraan seterusnya', () async {
      await AppPrefs(_prefs).setBadgesCountedAt('aku', DateTime.now());
      _facts = {BadgeArt.kakiMakan: 30};
      _server.status = 503;
      final c = _container();
      await expectLater(c.read(badgeBoardProvider.future), throwsA(anything));
      _server.status = 200;
      await c.read(badgeBoardProvider.notifier).recount({BadgeSource.posts});
      expect(c.read(badgeBoardProvider).value![BadgeArt.kakiMakan].done, 30);
    });

    test('jawapan untuk akaun lama tidak masuk akaun baharu', () async {
      await AppPrefs(_prefs).setBadgesCountedAt('aku', DateTime.now());
      await AppPrefs(_prefs).setBadgesCountedAt('dia', DateTime.now());
      _facts = {BadgeArt.kakiMakan: 30};
      final c = _container();
      await c.read(badgeBoardProvider.future);
      final gate = Completer<void>();
      _server.hold.add(gate);
      final slow =
          c.read(badgeBoardProvider.notifier).recount({BadgeSource.posts});
      await _settle();
      c.read(_uid.notifier).state = 'dia';
      await c.read(badgeBoardProvider.future);
      gate.complete();
      await slow;
      await _settle();
      expect(c.read(badgeBoardProvider).value![BadgeArt.kakiMakan].done, 0);
      c.read(_uid.notifier).state = '';
      expect(await c.read(badgeBoardProvider.future), isNull);
    });

    test('ucapan sekali sahaja, dan paling hampir dicapai', () async {
      await AppPrefs(_prefs).setBadgesCountedAt('aku', DateTime.now());
      _server.done['aku'] = {BadgeArt.kakiMakan: 6, BadgeArt.jimatBijak: 6};
      final c = _container();
      final board = await c.read(badgeBoardProvider.future);
      expect(board!.nearest!.art, BadgeArt.jimatBijak);
      expect(board.fresh, hasLength(1));
      await c.read(badgeBoardProvider.notifier).celebrated();
      await c.read(badgeBoardProvider.notifier).celebrated();
      expect(c.read(badgeBoardProvider).value!.fresh, isEmpty);
      expect(_server.actions.where((a) => a == 'seen'), hasLength(1));
      expect(
          (await _container().read(badgeBoardProvider.future))!.fresh, isEmpty);
    });

    test('badge yang ditunjuk: sendiri dan orang lain', () async {
      await AppPrefs(_prefs).setBadgesCountedAt('aku', DateTime.now());
      _server.done['aku'] = {BadgeArt.kakiMakan: 30};
      _server.done['dia'] = {BadgeArt.jimatBijak: 100};
      _server.shown['dia'] = [BadgeArt.jimatBijak];
      final c = _container();
      await c.read(badgeBoardProvider.future);
      await c.read(badgeBoardProvider.notifier).show([BadgeArt.kakiMakan]);
      c.listen(shownBadgesProvider('aku'), (_, __) {});
      c.listen(shownBadgesProvider('dia'), (_, __) {});
      expect(await c.read(shownBadgesProvider('aku').future),
          [(art: BadgeArt.kakiMakan, level: 2)]);
      expect(await c.read(shownBadgesProvider('dia').future),
          [(art: BadgeArt.jimatBijak, level: 3)]);
      expect(_server.asked.last['item'], {'id': 'dia'});
    });
  });

  group('halaman', () {
    setUp(() => AppPrefs(_prefs).setBadgesCountedAt('aku', DateTime.now()));

    testWidgets('tiga kategori dengan KPI setiap badge', (tester) async {
      _server.done['aku'] = {BadgeArt.kakiMakan: 26, BadgeArt.jimatBijak: 3};
      _server.seen['aku'] = {BadgeArt.kakiMakan: 2};
      await _pump(tester, const BadgeScreen());
      await tester.pumpAndSettle();
      for (final (level, count) in [
        (1, '1 / 12'),
        (2, '1 / 12'),
        (3, '0 / 12')
      ]) {
        final tab = find.byKey(Key('badge-level-$level'));
        expect(
            find.descendant(
                of: tab, matching: find.text(_t(badgeLevelKey(level)))),
            findsOneWidget);
        expect(find.descendant(of: tab, matching: find.text(count)),
            findsOneWidget);
      }
      Finder on(BadgeArt art, String text) => find.descendant(
          of: find.byKey(Key('badge-${art.name}')), matching: find.text(text));
      expect(find.byType(FoodBadge, skipOffstage: false), findsWidgets);
      expect(on(BadgeArt.kakiMakan, '5 kedai'), findsOneWidget);
      await tester.tap(find.byKey(const Key('badge-level-3')));
      await tester.pumpAndSettle();
      expect(on(BadgeArt.kakiMakan, '26 / 100 kedai'), findsOneWidget);
      await tester.scrollUntilVisible(
          find.byKey(const Key('badge-jimatBijak')), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      expect(on(BadgeArt.jimatBijak, '3 / 100 hari'), findsOneWidget);
    });

    testWidgets('butiran menunjuk KPI ketiga-tiga peringkat', (tester) async {
      _server.done['aku'] = {
        for (final a in BadgeArt.values.take(4)) a: kBadgeGoals[a]!.first
      };
      _server.seen['aku'] = {for (final a in BadgeArt.values) a: 3};
      _server.shown['aku'] = BadgeArt.values.take(3).toList();
      await _pump(tester, const BadgeScreen());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('badge-kakiMakan')));
      await tester.pumpAndSettle();
      for (final goal in ['5', '25', '100']) {
        expect(find.text(goal), findsOneWidget);
      }
      expect(find.text(_t('badgeHowKakiMakan')), findsOneWidget);
      expect(
          tester
              .widget<SwitchListTile>(find.byKey(const Key('badge-show')))
              .value,
          isTrue);
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
      // Yang keempat: beritahu had tiga, jangan buang pilihan lama.
      final fourth = find.byKey(Key('badge-${BadgeArt.values[3].name}'));
      await tester.ensureVisible(fourth);
      await tester.pumpAndSettle();
      await tester.tap(fourth);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('badge-show')));
      await tester.tap(find.byKey(const Key('badge-show')));
      await tester.pumpAndSettle();
      expect(find.text(_t('badgeShowFull')), findsOneWidget);
      expect(_server.actions, isNot(contains('show')));
    });

    testWidgets('badge khas 1,000 ulasan: satu KPI, di luar tiga kategori',
        (tester) async {
      _server.done['aku'] = {BadgeArt.sifuSeribu: 640};
      await _pump(tester, const BadgeScreen());
      await tester.pumpAndSettle();
      final card = find.byKey(const Key('badge-sifuSeribu'));
      Finder on(String text) =>
          find.descendant(of: card, matching: find.text(text));
      expect(card, findsOneWidget);
      expect(on(_t('badgeSpecialTitle')), findsOneWidget);
      expect(on('640 / 1,000 ulasan'), findsOneWidget);
      expect(find.text('0 / 12'), findsNWidgets(3));
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text(_t('badgeHowSifuSeribu')), findsOneWidget);
      expect(find.text('1,000'), findsOneWidget);
      expect(find.text(_t('badgeSpecial')), findsOneWidget);
      expect(find.byKey(const Key('badge-show')), findsNothing);

      // Dicapai: ucapan, kad emas bertarikh, dan boleh ditunjuk.
      _server.done['aku'] = {BadgeArt.sifuSeribu: 1000};
      await _pump(tester, const BadgeScreen());
      await tester.pumpAndSettle();
      expect(find.text('Khas · 1,000 ulasan'), findsOneWidget);
      expect(
          tester
              .widget<FoodBadge>(find.descendant(
                  of: find.byType(Dialog), matching: find.byType(FoodBadge)))
              .tier,
          BadgeTier.khas);
      await tester.tap(find.text(_t('badgeClose')));
      await tester.pumpAndSettle();
      expect(on('640 / 1,000 ulasan'), findsNothing);
      expect(
          find.descendant(of: card, matching: find.byIcon(Icons.check_circle)),
          findsOneWidget);
      expect(find.text('0 / 12'), findsNWidgets(3));
      await tester.tap(card);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('badge-show')));
      await tester.tap(find.byKey(const Key('badge-show')));
      await tester.pumpAndSettle();
      expect(_server.shown['aku'], [BadgeArt.sifuSeribu]);
    });

    testWidgets('gagal menyimpan pilihan diberitahu', (tester) async {
      _server.done['aku'] = {BadgeArt.kakiMakan: 5};
      _server.seen['aku'] = {BadgeArt.kakiMakan: 1};
      await _pump(tester, const BadgeScreen());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('badge-kakiMakan')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('badge-show')));
      _server.status = 503;
      await tester.tap(find.byKey(const Key('badge-show')));
      await tester.pumpAndSettle();
      expect(find.text(_t('badgeShowFailed')), findsOneWidget);
      _server.status = 200;
      await tester.tap(find.byKey(const Key('badge-show')));
      await tester.pumpAndSettle();
      expect(find.text(_t('badgeShowFailed')), findsNothing);
      expect(_server.shown['aku'], [BadgeArt.kakiMakan]);
    });

    testWidgets('tetamu diminta log masuk; ralat boleh dicuba lagi',
        (tester) async {
      _server.status = 503;
      await _pump(tester, const BadgeScreen());
      await tester.pumpAndSettle();
      expect(find.text(_t('badgeFailed')), findsOneWidget);
      _server.status = 200;
      await tester.tap(find.text(_t('retryAction')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('badge-kakiMakan')), findsOneWidget);
      ProviderScope.containerOf(tester.element(find.byType(BadgeScreen)))
          .read(_uid.notifier)
          .state = '';
      await tester.pumpAndSettle();
      expect(find.text(_t('badgeSignIn')), findsOneWidget);
      await tester.tap(find.text(_t('login')));
      await tester.pumpAndSettle();
      expect(find.text('halaman masuk'), findsOneWidget);
    });

    testWidgets('muat dalam semua bahasa, saiz dan mod gelap', (tester) async {
      _server.done['aku'] = {
        for (final (i, a) in BadgeArt.values.indexed)
          a: kBadgeGoals[a]![i % a.levels] - i % 2
      };
      for (final lang in ['ms', 'en', 'zh', 'ta']) {
        for (final (width, scale) in [
          (320.0, 1.0),
          (360.0, 1.3),
          (412.0, 1.0)
        ]) {
          _server.seen['aku'] = {};
          await _pump(tester, const BadgeScreen(),
              lang: lang, width: width, scale: scale, dark: width == 360);
          await tester.pumpAndSettle();
          // Ucapan beberapa badge sekali gus.
          expect(find.byType(Dialog), findsOneWidget);
          await tester.tap(find.text(_t('badgeClose', lang)));
          await tester.pumpAndSettle();
          for (final level in [3, 1]) {
            await tester.tap(find.byKey(Key('badge-level-$level')));
            await tester.pumpAndSettle();
          }
          for (final art in [
            BadgeArt.sifuSeribu,
            BadgeArt.kakiMakan,
            BadgeArt.kataOrangSedap
          ]) {
            final tile = find.byKey(Key('badge-${art.name}'));
            await tester.scrollUntilVisible(tile, 200,
                scrollable: find.byType(Scrollable).first);
            await tester.ensureVisible(tile);
            await tester.pumpAndSettle();
            await tester.tap(tile);
            await tester.pumpAndSettle();
            expect(find.text(_t(art.howKey, lang)), findsOneWidget);
            await tester.tapAt(const Offset(150, 10));
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull,
              reason: '$lang ${width.toInt()}@$scale');
        }
      }
    });
  });

  group('ucapan', () {
    setUp(() => AppPrefs(_prefs).setBadgesCountedAt('aku', DateTime.now()));

    testWidgets('keluar selepas perbuatan, hanya di tab utama', (tester) async {
      await _pump(
          tester, const BadgeWatcher(child: Scaffold(body: Text('utama'))));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      final home = tester.element(find.text('utama'));
      final container = ProviderScope.containerOf(home);
      unawaited(GoRouter.of(home).push('/lain'));
      await tester.pumpAndSettle();
      _facts = {BadgeArt.kelawarMakan: 1};
      container.read(badgeNudgesProvider).add(const {BadgeSource.posts});
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(_read.single, {BadgeSource.posts});
      expect(find.byType(Dialog), findsNothing);
      GoRouter.of(tester.element(find.text('halaman lain'))).pop();
      await tester.pumpAndSettle();
      expect(find.text(_t('badgeNew')), findsOneWidget);
      expect(find.text('Kelawar Makan'), findsOneWidget);
      expect(find.text('Pemula · 1 malam'), findsOneWidget);
      await tester.tap(find.text(_t('badgeClose')));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(_server.actions.where((a) => a == 'seen'), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('beberapa badge sekali gus membawa ke halaman badge',
        (tester) async {
      _server.done['aku'] = {BadgeArt.kakiMakan: 5, BadgeArt.kelawarMakan: 5};
      await _pump(
          tester, const BadgeWatcher(child: Scaffold(body: Text('utama'))));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.byType(BadgePicture), findsNWidgets(2));
      await tester.tap(find.byKey(const Key('badge-new-all')));
      await tester.pumpAndSettle();
      expect(find.text('halaman badge'), findsOneWidget);
    });

    testWidgets('menunggu orang habis menaip', (tester) async {
      _server.done['aku'] = {BadgeArt.kakiMakan: 5};
      await _pump(
          tester, const BadgeWatcher(child: Scaffold(body: TextField())));
      await tester.tap(find.byType(TextField));
      await tester.pump(const Duration(seconds: 6));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byType(Dialog), findsNothing);
      FocusManager.instance.primaryFocus!.unfocus();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Kaki Makan'), findsOneWidget);
    });

    testWidgets('tidak berbuat apa-apa apabila data sendiri dimatikan',
        (tester) async {
      await _pump(
          tester, const BadgeWatcher(child: Scaffold(body: Text('utama'))),
          own: false);
      await tester.pump(const Duration(seconds: 10));
      expect(_server.asked, isEmpty);
      expect(find.text('utama'), findsOneWidget);
    });
  });

  group('profil dan dinding', () {
    setUp(() => AppPrefs(_prefs).setBadgesCountedAt('aku', DateTime.now()));

    testWidgets('orang lain hanya nampak badge yang dipilih', (tester) async {
      _server.done['dia'] = {BadgeArt.kakiMakan: 25, BadgeArt.jimatBijak: 7};
      await _pump(
          tester, const Scaffold(body: ProfileBadges(uid: 'dia', isMe: false)));
      await tester.pumpAndSettle();
      expect(find.byType(FoodBadge), findsNothing);
      _server.shown['dia'] = [BadgeArt.kakiMakan];
      await _pump(
          tester, const Scaffold(body: ProfileBadges(uid: 'dia', isMe: false)));
      await tester.pumpAndSettle();
      expect(find.byType(FoodBadge), findsOneWidget);
      expect(find.text('Kaki Makan'), findsOneWidget);
      expect(find.byKey(const Key('profile-badges')), findsNothing);
    });

    testWidgets('profil sendiri membawa ke halaman badge', (tester) async {
      await _pump(
          tester, const Scaffold(body: ProfileBadges(uid: 'aku', isMe: true)));
      await tester.pumpAndSettle();
      expect(find.text(_t('badgeChoose')), findsOneWidget);
      await tester.tap(find.byKey(const Key('profile-badges')));
      await tester.pumpAndSettle();
      expect(find.text('halaman badge'), findsOneWidget);
    });

    test('kad badge pergi dan balik; yang tidak dikenali ditolak', () {
      final sent = WallShare.badge(BadgeArt.jimatBijak, 3,
          name: 'Jimat Bijak', levelName: 'Legend');
      final got = WallShare.read(sent.toPayload())!;
      expect(got.kind, WallKind.badge);
      expect(got.badge, (art: BadgeArt.jimatBijak, level: 3));
      for (final bad in [
        'jimatBijak',
        'jimatBijak-0',
        'jimatBijak-4',
        'x-1',
        'jimatBijak-1-2',
        'sifuSeribu-2'
      ]) {
        expect(
            WallShare.read(
                {'card': 'badge', 'cardId': bad, 'headline': 'Palsu'}),
            isNull,
            reason: bad);
      }
    });

    testWidgets('kad badge ditulis dalam bahasa pembaca', (tester) async {
      final share = WallShare.badge(BadgeArt.kelawarMakan, 3,
          name: 'Nama palsu', levelName: 'Palsu');
      for (final lang in ['ms', 'en', 'zh', 'ta']) {
        await _pump(
            tester,
            Scaffold(
                body: SingleChildScrollView(child: WallCard(share: share))),
            lang: lang,
            width: 320,
            scale: 1.3);
        await tester.pumpAndSettle();
        expect(find.text(_t('badgeNameKelawarMakan', lang)), findsOneWidget);
        expect(find.textContaining(_t('badgeLevel3', lang)), findsWidgets);
        expect(find.textContaining('alsu'), findsNothing);
        expect(tester.takeException(), isNull, reason: lang);
      }
    });
  });
}
