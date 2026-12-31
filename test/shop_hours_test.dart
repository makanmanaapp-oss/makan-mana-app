// Waktu kedai yang diisi pengguna: model, penghantaran, paparan dan borang.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/localization/shop_hours_strings.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/own_data/shop_hours.dart';
import 'package:makan_mana/core/own_data/shop_hours_repository.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/explore/own_data/own_place_card.dart';
import 'package:makan_mana/features/place_cards/place_card_primitives.dart';
import 'package:makan_mana/features/restaurant/canonical/canonical_restaurant_detail_screen.dart';
import 'package:makan_mana/features/restaurant/canonical/restaurant_detail_flags.dart';
import 'package:makan_mana/features/restaurant/restaurant_detail_screen.dart';
import 'package:makan_mana/features/shop_hours/shop_hours_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'own_data_fixtures.dart';

const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);

Map<String, Object?> _row(List<Object?> hours,
        {String id = 'src-A', String origin = 'community', int answers = 2}) =>
    {
      'place_id': id,
      'hours': hours,
      'origin': origin,
      'answers': answers,
      'updated_at': '2026-12-26T00:00:00Z',
    };
List<Object?> _week(Object? day) => List.filled(7, day);
ShopHours _hours(List<Object?> days) => ShopHours.fromJson(
    jsonDecode(jsonEncode(_row(days))) as Map<String, dynamic>);

/// Waktu Malaysia; 28 Dis 2026 ialah hari Isnin.
DateTime _my(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 12, day, hour - 8, minute);

class _Server {
  _Server({this.rows = const []});
  List<Object?> rows;
  int readStatus = 200, sendStatus = 200;
  final sent = <http.Request>[];
  late final client = MockClient((r) async {
    if (r.url.path == '/functions/v1/kedai-saya') {
      sent.add(r);
      final item = (jsonDecode(r.body) as Map)['item'] as Map;
      return http.Response(
          jsonEncode(_row(_week(null), id: '${item['id']}', answers: 1)),
          sendStatus);
    }
    expect(r.url.path, '/rest/v1/rpc/own_data_hours_v1');
    expect(r.headers.containsKey('authorization'), isFalse);
    return http.Response(jsonEncode(rows), readStatus);
  });
}

/// Beri masa kepada jawapan pelayan (strim) sebelum menunggu animasi habis.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 20));
  }
  await t.pumpAndSettle();
}

void main() {
  late SharedPreferences prefs;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('model', () {
    test('open, closed and next opening, in Malaysian time', () {
      final h = _hours([
        [], // Isnin tutup
        [
          [600, 840],
          [1020, 1320]
        ],
        [
          [1080, 1560]
        ], // Rabu 18:00–02:00
        [],
        null,
        [
          [0, 1440]
        ],
        [],
      ]);
      expect(h.at(_my(28, 12)), (state: ShopState.closed, time: 600, day: 1));
      expect(h.at(_my(29, 9)), (state: ShopState.closed, time: 600, day: 1));
      expect(h.at(_my(29, 10)), (state: ShopState.open, time: 840, day: 1));
      expect(h.at(_my(29, 14)), (state: ShopState.closed, time: 1020, day: 1));
      expect(h.at(_my(29, 22)), (state: ShopState.closed, time: 1080, day: 2));
      expect(h.at(_my(30, 23)), (state: ShopState.open, time: 120, day: 2));
      // Khamis 01:59 masih buka dari malam Rabu; 02:00 tutup, Jumaat tidak pasti.
      expect(h.at(_my(31, 1, 59)), (state: ShopState.open, time: 120, day: 3));
      expect(
          h.at(_my(31, 2)), (state: ShopState.closed, time: null, day: null));
      expect(h.at(_my(25, 12)).state, ShopState.unknown);
      expect(h.at(_my(26, 12)), (state: ShopState.open, time: null, day: 5));
    });

    test('odd rows are refused', () {
      for (final days in [
        [],
        _week('x'),
        _week([1]),
        _week([
          [600]
        ]),
        _week([
          [600, 600]
        ]),
        _week([
          [-1, 5]
        ]),
        _week([
          [1440, 1500]
        ]),
        _week([
          [0, 1441]
        ]),
        _week([
          ['a', 'b']
        ]),
      ]) {
        expect(() => _hours(days), throwsA(isA<OwnDataException>()),
            reason: '$days');
      }
      expect(() => ShopHours.fromJson(_row(_week([]), origin: 'google')),
          throwsA(isA<OwnDataException>()));
    });

    test('text exists in all four languages', () {
      for (final m in [
        ShopHoursStrings.en,
        ShopHoursStrings.zh,
        ShopHoursStrings.ta
      ]) {
        expect(m.keys.toSet(), ShopHoursStrings.ms.keys.toSet());
      }
      for (final locale in AppLocalizations.supportedLocales) {
        for (final key in ShopHoursStrings.ms.keys) {
          expect(AppLocalizations(locale).t(key), isNot(key));
        }
      }
    });
  });

  group('repository', () {
    test('sends the answer with the person’s own sign-in', () async {
      final s = _Server();
      final repo = ShopHoursRepository(_on, s.client, () async => 'bukti');
      final saved = await repo.submit('src-A', [
        [],
        ...List.filled(6, const [(open: 1080, close: 1560)])
      ]);
      expect(saved.answers, 1);
      final r = s.sent.single;
      expect(r.headers['authorization'], 'Bearer bukti');
      expect(r.headers['apikey'], _on.publishableKey);
      expect(jsonDecode(r.body), {
        'about': 'facts',
        'action': 'hours',
        'item': {
          'id': 'src-A',
          'hours': [
            [],
            ...List.filled(6, [
              [1080, 1560]
            ])
          ],
        },
      });
    });

    test('guests send nothing; server refusals are told apart', () async {
      final s = _Server();
      Future<void> fails(
              Future<String?> Function() token, ShopHoursProblem problem) =>
          expectLater(
              ShopHoursRepository(_on, s.client, token)
                  .submit('src-A', List.filled(7, const [])),
              throwsA(isA<ShopHoursException>()
                  .having((e) => e.problem, 'problem', problem)));
      await fails(() async => null, ShopHoursProblem.signIn);
      await fails(() async => throw StateError('x'), ShopHoursProblem.tryAgain);
      expect(s.sent, isEmpty);
      for (final (status, problem) in [
        (401, ShopHoursProblem.signIn),
        (403, ShopHoursProblem.blocked),
        (404, ShopHoursProblem.unavailable),
        (429, ShopHoursProblem.limit),
        (503, ShopHoursProblem.tryAgain),
      ]) {
        s.sendStatus = status;
        await fails(() async => 'bukti', problem);
      }
    });
  });

  Widget host(Widget child, _Server server,
          {String uid = 'u1',
          String language = 'ms',
          double scale = 1,
          List<Override> more = const []}) =>
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          ownDataSettingsProvider.overrideWithValue(_on),
          currentUidProvider.overrideWithValue(uid),
          shopHoursClockProvider.overrideWithValue(() => _my(28, 12)),
          shopHoursRepositoryProvider.overrideWith((ref) =>
              ShopHoursRepository(_on, server.client, () async => 'bukti')),
          ...more,
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, app) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: app!,
          ),
          home: child,
        ),
      );
  Widget panel({bool closedForNow = false}) => Scaffold(
        body: SingleChildScrollView(
          child: ShopHoursPanel(
              placeId: 'src-A',
              placeName: 'Kedai Ujian',
              closedForNow: closedForNow),
        ),
      );
  Future<void> pump(WidgetTester t, Widget w,
      {Size size = const Size(360, 780)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(w);
    await _settle(t);
  }

  String now(WidgetTester t) =>
      t.widget<Text>(find.byKey(const Key('shop-hours-now'))).data!;

  group('panel', () {
    testWidgets('no answers, then one that is not agreed yet', (t) async {
      final s = _Server();
      await pump(t, host(panel(), s));
      expect(now(t), 'Waktu operasi belum tersedia.');
      expect(find.byKey(const Key('shop-hours-waiting')), findsNothing);
      s.rows = [_row(_week(null), answers: 1)];
      await pump(t, host(KeyedSubtree(key: UniqueKey(), child: panel()), s));
      ProviderScope.containerOf(t.element(find.byType(ShopHoursPanel)))
          .invalidate(shopHoursProvider('src-A'));
      await _settle(t);
      expect(now(t), 'Waktu operasi belum tersedia.');
      expect(find.textContaining('1 orang sudah menjawab'), findsOneWidget);
    });

    testWidgets('agreed hours, and who they came from', (t) async {
      final s = _Server(rows: [
        _row([
          [
            [600, 1320]
          ],
          ...List.filled(6, [])
        ])
      ]);
      await pump(t, host(panel(), s, language: 'en'));
      expect(now(t), 'Usually open now · until 10:00 PM');
      expect(find.textContaining('From MakanMana users'), findsOneWidget);
      await t.tap(find.text('See all days'));
      await _settle(t);
      expect(find.text('10:00 AM – 10:00 PM'), findsOneWidget);
      expect(find.text('Closed'), findsNWidgets(6));
    });

    testWidgets('Malay afternoons are written PTG, not P/M', (t) async {
      final s = _Server(rows: [
        _row([
          [
            [600, 1320]
          ],
          ...List.filled(6, [])
        ])
      ]);
      await pump(t, host(panel(), s));
      expect(now(t), contains('10:00 PTG'));
      expect(find.textContaining('P/M'), findsNothing);
    });

    testWidgets('hours from the shop’s website say so, in every language',
        (t) async {
      for (final (language, text) in [
        ('ms', 'Dari laman rasmi kedai atau pusat beli-belahnya'),
        ('en', 'From the official website of the shop or its mall'),
        ('zh', '来自店家或所在商场的官网'),
        ('ta', 'அதிகாரப்பூர்வ தளத்திலிருந்து'),
      ]) {
        final s = _Server(rows: [
          _row(
              _week([
                [600, 1320]
              ]),
              origin: 'website',
              answers: 0)
        ]);
        await pump(
            t,
            host(KeyedSubtree(key: ValueKey(language), child: panel()), s,
                language: language));
        expect(find.textContaining(text), findsOneWidget, reason: language);
        expect(find.byKey(const Key('shop-hours-fill')), findsOneWidget);
      }
    });

    testWidgets('hours from OpenStreetMap never claim to be the shop’s own',
        (t) async {
      for (final language in ['ms', 'en', 'zh', 'ta']) {
        final s = _Server(rows: [
          _row(
              _week([
                [600, 1320]
              ]),
              origin: 'openstreetmap',
              answers: 0)
        ]);
        await pump(
            t,
            host(KeyedSubtree(key: ValueKey(language), child: panel()), s,
                language: language));
        expect(find.textContaining('OpenStreetMap'), findsOneWidget,
            reason: language);
      }
    });

    testWidgets('a temporarily closed shop is never called open', (t) async {
      final s = _Server(rows: [
        _row(_week([
          [0, 1440]
        ]))
      ]);
      await pump(t, host(panel(closedForNow: true), s));
      expect(now(t), 'Ditutup sementara');
    });

    testWidgets('an outage can be retried', (t) async {
      final s = _Server()..readStatus = 500;
      await pump(t, host(panel(), s));
      expect(now(t), 'Waktu operasi tidak dapat dimuatkan.');
      expect(find.byKey(const Key('shop-hours-fill')), findsNothing);
      s.readStatus = 200;
      await t.tap(find.byKey(const Key('shop-hours-retry')));
      await _settle(t);
      expect(now(t), 'Waktu operasi belum tersedia.');
    });

    testWidgets('a guest is asked to sign in', (t) async {
      final s = _Server();
      await pump(t, host(panel(), s, uid: ''));
      await t.tap(find.byKey(const Key('shop-hours-fill')));
      await t.pump();
      expect(find.text('Log masuk dahulu untuk mengisi waktu kedai.'),
          findsOneWidget);
      expect(find.byKey(const Key('hours-send')), findsNothing);
    });
  });

  group('form', () {
    Future<void> tap(WidgetTester t, String key) async {
      await t.ensureVisible(find.byKey(Key(key)));
      await _settle(t);
      await t.tap(find.byKey(Key(key)));
      await _settle(t);
    }

    Future<void> choose(WidgetTester t, String field, String text) async {
      final f = find.byWidgetPredicate((w) =>
          w is DropdownButtonFormField<int> && '${w.key}'.contains(field));
      await t.ensureVisible(f);
      await t.tap(f);
      await _settle(t);
      final menu = find.byType(Scrollable).last;
      final item = find.descendant(of: menu, matching: find.text(text));
      await t.drag(menu, const Offset(0, 5000)); // Mula dari atas senarai.
      await _settle(t);
      await t.scrollUntilVisible(item, 100, scrollable: menu);
      await _settle(t);
      await t.tap(item);
      await _settle(t);
    }

    bool enabled(WidgetTester t, String key) =>
        t.widget<ButtonStyleButton>(find.byKey(Key(key))).enabled;

    testWidgets('nothing is filled in for the person', (t) async {
      final s = _Server();
      await pump(t, host(panel(), s));
      await tap(t, 'shop-hours-fill');
      expect(enabled(t, 'hours-send'), isFalse);
      expect(enabled(t, 'hours-apply'), isFalse);
      expect(find.text('Tidak pasti'), findsNWidgets(7));
      await tap(t, 'hours-every-day');
      expect(enabled(t, 'hours-send'), isFalse, reason: 'no time chosen');
    });

    testWidgets('different days, past midnight, then sent', (t) async {
      final s = _Server();
      await pump(t, host(panel(), s, language: 'en'));
      await tap(t, 'shop-hours-fill');
      await tap(t, 'hours-every-day');
      await choose(t, 'hours-open', '6:00 PM');
      await choose(t, 'hours-close', '2:00 AM (next day)');
      await tap(t, 'hours-apply');
      expect(find.text('6:00 PM – 2:00 AM'), findsNWidgets(7));
      // Isnin tutup, dihantar terus tanpa menekan "guna".
      await tap(t, 'hours-day-0');
      await tap(t, 'hours-kind-closed');
      s.rows = [_row(_week(null), answers: 1)];
      await tap(t, 'hours-send');
      expect(jsonDecode(s.sent.single.body), {
        'about': 'facts',
        'action': 'hours',
        'item': {
          'id': 'src-A',
          'hours': [
            [],
            ...List.filled(6, [
              [1080, 1560]
            ])
          ],
        },
      });
      expect(find.byKey(const Key('hours-send')), findsNothing);
      expect(find.byKey(const Key('shop-hours-thanks')), findsOneWidget);
      expect(find.byKey(const Key('shop-hours-waiting')), findsOneWidget);
    });

    testWidgets('moving the opening time keeps the closing time valid',
        (t) async {
      final s = _Server();
      await pump(t, host(panel(), s, language: 'en'));
      await tap(t, 'shop-hours-fill');
      await tap(t, 'hours-day-6');
      await choose(t, 'hours-open', '8:00 AM');
      await choose(t, 'hours-close', '10:00 AM');
      await choose(t, 'hours-open', '11:00 AM');
      await tap(t, 'hours-send');
      expect((jsonDecode(s.sent.single.body) as Map)['item']['hours'][6], [
        [660, 2040]
      ]);
    });

    testWidgets('a refusal keeps the answer on screen', (t) async {
      final s = _Server()..sendStatus = 429;
      await pump(t, host(panel(), s));
      await tap(t, 'shop-hours-fill');
      await tap(t, 'hours-every-day');
      await tap(t, 'hours-kind-allDay');
      await tap(t, 'hours-send');
      expect(find.textContaining('Cuba lagi esok'), findsOneWidget);
      expect(find.text('24 jam'), findsNWidgets(8));
      expect(enabled(t, 'hours-send'), isTrue);
    });

    for (final language in ['ms', 'en', 'zh', 'ta']) {
      testWidgets('fits a small phone with large text: $language', (t) async {
        final s = _Server(rows: [
          _row(_week([
            [600, 840],
            [1020, 1560]
          ]))
        ]);
        await pump(t, host(panel(), s, language: language, scale: 1.3),
            size: const Size(320, 640));
        await t.tap(find.byKey(const Key('shop-hours-week')));
        await _settle(t);
        await tap(t, 'shop-hours-fill');
        expect(t.takeException(), isNull);
      });
    }
  });

  group('shop pages', () {
    final server = _Server(rows: [
      _row(_week([
        [600, 1320]
      ]))
    ]);
    Widget detail() => host(
          const RestaurantDetailScreen(placeId: 'src-A'),
          server,
          more: [
            ownDataRepositoryProvider.overrideWithValue(FakeOwnDataRepository()
              ..onDetail = (id) async => ownSource(id)),
          ],
        );
    tearDown(
        () => RestaurantDetailFlags.canonicalRestaurantDetailEnabled = false);

    testWidgets('map details', (t) async {
      await pump(
          t,
          host(
              Scaffold(
                  body: SingleChildScrollView(
                      child: OwnPlaceDetailContent(place: ownSource()))),
              server));
      expect(now(t), startsWith('Biasanya buka sekarang'));
    });

    testWidgets('details page', (t) async {
      await pump(t, detail());
      expect(now(t), startsWith('Biasanya buka sekarang'));
      expect(find.text('Waktu belum disahkan'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('details page with the merchant sections', (t) async {
      RestaurantDetailFlags.canonicalRestaurantDetailEnabled = true;
      await pump(t, detail());
      expect(find.byType(CanonicalRestaurantDetailScreen), findsOneWidget);
      expect(find.textContaining('Belum disahkan'), findsWidgets);
      await t.scrollUntilVisible(
          find.byKey(const Key('shop-hours-panel'), skipOffstage: false), 200,
          scrollable: find.byType(Scrollable).first);
      expect(now(t), startsWith('Biasanya buka sekarang'));
      expect(find.byType(PlaceStatusChip), findsNothing);
      expect(t.takeException(), isNull);
    });
  });
}
