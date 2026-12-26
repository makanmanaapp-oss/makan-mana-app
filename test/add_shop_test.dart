// "Tambah kedai": hantaran, kiriman sendiri dan kelulusan pentadbir.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/app/localization/add_shop_strings.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/own_data/shop_submission.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/add_shop/add_shop_providers.dart';
import 'package:makan_mana/features/add_shop/add_shop_screen.dart';
import 'package:makan_mana/features/add_shop/review_shops_screen.dart';
import 'package:makan_mana/features/add_shop/shop_pin_map.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'own_data_fixtures.dart';
import 'own_data_map_screen_test.dart' show MapProbe, mount;

const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);
const _id = '00000000-0000-4000-8000-000000000001';

Map<String, Object?> _mine(
        {bool admin = false,
        int pending = 0,
        List<Object?> shops = const []}) =>
    {'admin': admin, 'pending': pending, 'shops': shops};
Map<String, Object?> _shop(int n,
        {Object? hours, List<Object?> near = const []}) =>
    {
      'id': _id.replaceRange(35, 36, '$n'),
      'name': 'Gerai $n',
      'category': 'Burger',
      'address': 'Depan Petronas',
      'area': 'Puncak Alam',
      'state': 'Selangor',
      'lat': 3.229,
      'lng': 101.425,
      'hours': hours,
      'created_at': '2026-12-26T00:00:00Z',
      'near': near,
    };

class _Server {
  final asked = <Map<String, dynamic>>[];
  int status = 200;
  Object? submit = {'status': 'sent'};
  Map<String, Object?> mine = _mine();
  Map<String, Object?> queue = {'pending': 0, 'shops': <Object?>[]};

  late final client = MockClient((r) async {
    expect(r.url.path, '/functions/v1/tambah-kedai');
    expect(r.headers['authorization'], 'Bearer bukti');
    final body = jsonDecode(r.body) as Map<String, dynamic>;
    asked.add(body);
    final read = body['action'] == 'mine' || body['action'] == 'queue';
    return http.Response(
      jsonEncode(switch (body['action']) {
        'mine' => mine,
        'queue' => queue,
        'submit' => submit,
        _ => {'status': 'ok'},
      }),
      read ? 200 : status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
  ShopSubmissionRepository get repository =>
      ShopSubmissionRepository(_on, client, () async => 'bukti');
  Iterable<Map<String, dynamic>> actions(String name) =>
      asked.where((b) => b['action'] == name);
}

/// Peta palsu: ujian menggerakkannya sendiri melalui [view].
class _Map {
  OwnDataMapView? view;
  bool fails = false;
  Widget build(BuildContext context, OwnDataMapView v) {
    final first = view == null;
    view = v;
    if (first) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        v.onStatus(ready: !fails, failed: fails);
        if (!fails) v.onViewport(const OwnDataBounds(3.1, 3.18, 101.6, 101.7));
      });
    }
    return const ColoredBox(color: Color(0xffeeeeee));
  }

  void moveTo(double lat, double lng) => view!.onViewport(
      OwnDataBounds(lat - .002, lat + .002, lng - .002, lng + .002));
}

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

  Future<void> pump(
    WidgetTester t,
    Widget screen,
    _Server server,
    _Map map, {
    String uid = 'u1',
    String language = 'ms',
    double scale = 1,
    Size size = const Size(360, 780),
    ShopPin? gps,
    FakeOwnDataRepository? shops,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUidProvider.overrideWithValue(uid),
        ownDataSettingsProvider.overrideWithValue(_on),
        ownDataRepositoryProvider
            .overrideWithValue(shops ?? FakeOwnDataRepository()),
        ownDataMapBuilderProvider.overrideWithValue(map.build),
        ownDataLocationReaderProvider.overrideWithValue(() async => gps),
        shopSubmissionRepositoryProvider
            .overrideWith((ref) => server.repository),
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
        home: screen,
      ),
    ));
    await _settle(t);
  }

  Finder key(String k) => find.byKey(Key(k));
  final list = find.descendant(
      of: key('add-shop-list'), matching: find.byType(Scrollable));
  Future<void> show(WidgetTester t, Finder f) async {
    await t.scrollUntilVisible(f, 120, scrollable: list.first);
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await _settle(t);
  }

  Future<void> fill(WidgetTester t, {String name = 'Burger Abang'}) async {
    await show(t, key('add-shop-name'));
    await t.enterText(key('add-shop-name'), name);
    await show(t, find.byKey(const ValueKey('add-shop-kind-Burger')));
    await tap(t, find.byKey(const ValueKey('add-shop-kind-Burger')));
  }

  bool canSend(WidgetTester t) =>
      t.widget<ButtonStyleButton>(key('add-shop-send')).onPressed != null;
  String where(WidgetTester t) => t.widget<Text>(key('add-shop-where')).data!;

  test('text exists in all four languages; types match the database', () {
    for (final m in [AddShopStrings.en, AddShopStrings.zh, AddShopStrings.ta]) {
      expect(m.keys.toList(), AddShopStrings.ms.keys.toList());
    }
    final sql = File('supabase/migrations/20261231100000_own_data_add_shop.sql')
        .readAsStringSync();
    final kinds = RegExp(r"\('([^']+)','[^']+',(?:true|false)\)")
        .allMatches(sql)
        .map((m) => m.group(1));
    expect(kinds.toSet(), shopKinds.toSet());
    expect(shopKinds.toSet(), hasLength(shopKinds.length));
  });

  group('repository', () {
    test('guests ask nothing; refusals are told apart', () async {
      final s = _Server();
      Future<void> fails(Future<Object?> Function() f, ShopProblem p) =>
          expectLater(
              f,
              throwsA(
                  isA<ShopException>().having((e) => e.problem, 'problem', p)));
      final guest = ShopSubmissionRepository(_on, s.client, () async => null);
      await fails(guest.mine, ShopProblem.signIn);
      expect(s.asked, isEmpty);
      Future<Object?> send() => s.repository.submit(
          name: 'A B', category: 'Gerai', at: (latitude: 3, longitude: 101));
      for (final (status, problem) in [
        (400, ShopProblem.invalid),
        (401, ShopProblem.signIn),
        (403, ShopProblem.blocked),
        (429, ShopProblem.limit),
        (503, ShopProblem.tryAgain),
      ]) {
        s.status = status;
        await fails(send, problem);
      }
      for (final (status, problem) in [
        (403, ShopProblem.notAdmin),
        (404, ShopProblem.unavailable),
        (409, ShopProblem.exists),
      ]) {
        s.status = status;
        await fails(() => s.repository.approve(_id).then((_) => 0), problem);
      }
      s
        ..status = 200
        ..submit = {'status': 'entah'};
      await fails(send, ShopProblem.tryAgain);
    });
  });

  group('form', () {
    testWidgets('from the phone’s position to a sent shop', (t) async {
      final s = _Server(), map = _Map();
      final shops = FakeOwnDataRepository()
        ..onArea = (b, _, __) async => OwnDataPage([
              OwnDataPlace.fromJson({
                ...ownRow('src-A'),
                'display_name': 'Nasi Lemak Sebelah',
                'latitude': 3.2292,
                'longitude': 101.4252,
              }),
            ], null);
      await pump(t, const AddShopScreen(), s, map,
          gps: (latitude: 3.229, longitude: 101.425), shops: shops);
      expect(map.view!.focus!.zoom, 17);
      expect(map.view!.focus!.latitude, 3.229);
      // Kuala Lumpur dari jauh bukan jawapan.
      expect(where(t), contains('Zum masuk'));
      expect(shops.calls, isEmpty);
      map.moveTo(3.229, 101.425);
      await _settle(t);
      expect(where(t), contains('Gerakkan peta'));
      expect(t.widget<Text>(key('add-shop-near')).data,
          'Sudah ada berdekatan: Nasi Lemak Sebelah');

      await fill(t);
      await show(t, key('add-shop-address'));
      await t.enterText(key('add-shop-address'), ' Depan Petronas ');
      await show(t, key('add-shop-hours'));
      await tap(t, key('add-shop-hours'));
      await tap(t, key('hours-day-4'));
      await tap(t, key('hours-kind-allDay'));
      await tap(t, find.text('Guna waktu ini'));
      expect(find.text('24 jam'), findsOneWidget);
      await show(t, key('add-shop-send'));
      expect(canSend(t), isTrue);
      await tap(t, key('add-shop-send'));

      expect(s.actions('submit').single['shop'], {
        'name': 'Burger Abang',
        'category': 'Burger',
        'lat': closeTo(3.229, 1e-9),
        'lng': closeTo(101.425, 1e-9),
        'address': 'Depan Petronas',
        'hours': [
          null, null, null, null, //
          [
            [0, 1440]
          ],
          null, null,
        ],
      });
      expect(find.textContaining('selepas disemak'), findsOneWidget);
      expect(s.actions('mine'), hasLength(2)); // Kiriman saya dimuat semula.

      // Kedai seterusnya bermula kosong.
      map.view = null;
      await tap(t, key('add-shop-another'));
      await show(t, key('add-shop-send'));
      expect(canSend(t), isFalse);
      expect(key('add-shop-need'), findsOneWidget);
    });

    testWidgets('zooming out again takes the place away', (t) async {
      final map = _Map();
      await pump(
          t,
          const AddShopScreen(start: (latitude: 3.2, longitude: 101.4)),
          _Server(),
          map);
      expect(map.view!.focus!.longitude, 101.4);
      map.moveTo(3.2, 101.4);
      await _settle(t);
      await fill(t);
      await show(t, key('add-shop-send'));
      expect(canSend(t), isTrue);
      // Menatal ke bawah dan ke atas semula tidak membuang peta atau pinnya.
      final before = t.state(find.byType(ShopPinMap));
      await tap(t, key('add-shop-locate'));
      expect(t.state(find.byType(ShopPinMap)), same(before));
      expect(canSend(t), isTrue);
      map.view!.onViewport(const OwnDataBounds(3.1, 3.3, 101.3, 101.5));
      await _settle(t);
      expect(canSend(t), isFalse);
    });

    testWidgets('a shop already in the app is named, and nothing is lost',
        (t) async {
      final s = _Server()
        ..submit = {
          'status': 'exists',
          'place': {'place_id': 'src-A', 'name': 'BURGER ABANG', 'metres': 40},
        };
      final map = _Map();
      await pump(
          t,
          const AddShopScreen(start: (latitude: 3.2, longitude: 101.4)),
          s,
          map);
      map.moveTo(3.2, 101.4);
      await _settle(t);
      await fill(t);
      await show(t, key('add-shop-send'));
      await tap(t, key('add-shop-send'));
      expect(t.widget<Text>(key('add-shop-problem')).data,
          'BURGER ABANG sudah ada dalam app, 40 m dari pin anda.');
      expect(canSend(t), isTrue);
      s.status = 503;
      await tap(t, key('add-shop-send'));
      expect(t.widget<Text>(key('add-shop-problem')).data,
          'Tidak dapat dihantar. Cuba lagi.');
      expect(canSend(t), isTrue);
    });

    testWidgets('guests are asked to sign in and nothing is sent', (t) async {
      final s = _Server(), map = _Map();
      await pump(t,
          const AddShopScreen(start: (latitude: 3.2, longitude: 101.4)), s, map,
          uid: '');
      map.moveTo(3.2, 101.4);
      await _settle(t);
      await fill(t);
      await show(t, key('add-shop-send'));
      expect(canSend(t), isFalse);
      expect(t.widget<Text>(key('add-shop-problem')).data,
          'Log masuk dahulu untuk menambah kedai.');
      expect(key('add-shop-mine'), findsNothing);
      expect(s.asked, isEmpty);
    });

    testWidgets('without a map the phone’s position is used', (t) async {
      final map = _Map()..fails = true;
      await pump(t, const AddShopScreen(), _Server(), map,
          gps: (latitude: 3.5, longitude: 101.5));
      await tap(t, key('add-shop-locate'));
      expect(where(t), contains('lokasi telefon'));
      await fill(t);
      await show(t, key('add-shop-send'));
      expect(canSend(t), isTrue);
    });

    testWidgets('my submissions say what happened to each', (t) async {
      Map<String, Object?> sent(String id, String status, [String? reason]) => {
            'id': id,
            'name': 'Kedai $id',
            'category': 'Gerai',
            'area': 'Klang',
            'status': status,
            'reason': reason,
            'created_at': '2026-12-26T00:00:00Z',
          };
      final s = _Server()
        ..mine = _mine(shops: [
          sent('1', 'pending'),
          sent('2', 'approved'),
          sent('3', 'rejected', 'not_found'),
        ]);
      await pump(t, const AddShopScreen(), s, _Map());
      expect(key('add-shop-review'), findsNothing); // Bukan pentadbir.
      await tap(t, key('add-shop-mine'));
      for (final text in [
        'Menunggu semakan',
        'Sudah dipaparkan',
        'Kedai tidak ditemui atau sudah tutup'
      ]) {
        expect(find.textContaining(text), findsOneWidget);
      }
    });
  });

  group('review', () {
    testWidgets('an admin gets there from the form', (t) async {
      final s = _Server()
        ..mine = _mine(admin: true, pending: 2)
        ..queue = {
          'pending': 2,
          'shops': [_shop(1), _shop(2)],
        };
      await pump(t, const AddShopScreen(), s, _Map());
      expect(find.text('2 kedai menunggu kelulusan anda'), findsOneWidget);
      await tap(t, key('add-shop-review'));
      expect(find.byType(ReviewShopsScreen), findsOneWidget);
      expect(find.text('Gerai 1'), findsOneWidget);
    });

    testWidgets('approve, undo, and reject with a reason', (t) async {
      final s = _Server()
        ..queue = {
          'pending': 2,
          'shops': [
            _shop(1, near: [
              {'name': 'Gerai Satu', 'metres': 12}
            ], hours: [
              [
                [1080, 1560]
              ],
              null, null, null, null, null, null, //
            ]),
            _shop(2),
          ],
        };
      final map = _Map();
      await pump(t, const ReviewShopsScreen(), s, map);
      expect(find.text('Sudah ada dalam 150 m: Gerai Satu (12 m)'),
          findsOneWidget);
      expect(find.text('Isnin'), findsOneWidget);
      expect(find.text('Selasa'), findsNothing);

      final one = '${_shop(1)['id']}', two = '${_shop(2)['id']}';
      await tap(t, find.byKey(ValueKey('review-map-$one')));
      expect(map.view!.selectedId, 'baharu-$one');
      expect(map.view!.focus!.latitude, 3.229);
      expect(key('add-shop-pin'), findsNothing);
      await t.tapAt(const Offset(10, 10));
      await _settle(t);

      await tap(t, find.byKey(ValueKey('review-approve-$one')));
      expect(s.actions('decide').last,
          {'action': 'decide', 'id': one, 'decision': 'approve'});
      expect(find.text('Gerai 1'), findsNothing);
      expect(find.text('1 kedai menunggu kelulusan anda'), findsOneWidget);
      await t.tap(find.text('Buat asal'));
      await _settle(t);
      expect(s.actions('decide').last['decision'], 'undo');
      expect(find.text('Gerai 1'), findsOneWidget);

      await tap(t, find.byKey(ValueKey('review-reject-$two')));
      s.queue = {
        'pending': 1,
        'shops': [_shop(1)]
      };
      await t.tap(find.byKey(const ValueKey('review-reason-wrong')));
      await _settle(t);
      expect(s.actions('decide').last, {
        'action': 'decide',
        'id': two,
        'decision': 'reject',
        'reason': 'wrong'
      });
      expect(find.text('Gerai 2'), findsNothing);
    });

    testWidgets('a refusal keeps the shop on the list', (t) async {
      final s = _Server()
        ..status = 409
        ..queue = {
          'pending': 1,
          'shops': [_shop(1)],
        };
      await pump(t, const ReviewShopsScreen(), s, _Map());
      await tap(t, find.byKey(ValueKey('review-approve-${_shop(1)['id']}')));
      expect(find.textContaining('sudah ada di situ'), findsOneWidget);
      expect(find.text('Gerai 1'), findsOneWidget);
    });
  });

  testWidgets('every language fits a small phone with large text', (t) async {
    for (final language in ['ms', 'en', 'zh', 'ta']) {
      final s = _Server()
        ..mine = _mine(admin: true, pending: 3)
        ..queue = {
          'pending': 1,
          'shops': [_shop(1)],
        };
      final map = _Map();
      await pump(t, const AddShopScreen(), s, map,
          language: language, scale: 2, size: const Size(320, 568));
      map.moveTo(3.2, 101.4);
      await _settle(t);
      await show(t, key('add-shop-send'));
      expect(t.takeException(), isNull, reason: language);
      await pump(t, const ReviewShopsScreen(), s, _Map(),
          language: language, scale: 2, size: const Size(320, 568));
      expect(t.takeException(), isNull, reason: language);
    }
  });

  testWidgets('the map offers it, starting where one is looking', (t) async {
    final probe = MapProbe();
    await mount(t, FakeOwnDataRepository(), probe, locale: const Locale('ms'));
    final button = find.byKey(const Key('own-data-add'));
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    await _settle(t);
    // Peta masih jauh: mula di lokasi telefon.
    expect(t.widget<AddShopScreen>(find.byType(AddShopScreen)).start, isNull);
  });
}
