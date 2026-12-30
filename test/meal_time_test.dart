// Kategori "Sarapan", "Tengah hari" dan "Tengah malam": bacaan pelayan, senarai yang jujur tentang waktu,
// pilihan kawasan, jubin di Home dan penapis di peta.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/localization/own_data_strings.dart';
import 'package:makan_mana/app/router.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/constants/app_constants.dart';
import 'package:makan_mana/core/own_data/meal_places.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/explore/own_data/own_data_areas.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/home/home_screen.dart';
import 'package:makan_mana/features/meal_time/meal_places_screen.dart';
import 'package:makan_mana/features/shop_hours/shop_hours_panel.dart';
import 'package:makan_mana/features/suggestions/suggestion_repository.dart';
import 'package:makan_mana/models/places_outcome.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'own_data_fixtures.dart';
import 'own_data_map_screen_test.dart' show MapProbe, mount;

const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);
const _off = OwnDataSettings(enabled: false, origin: '', publishableKey: '');
const _hours = [
  [
    [1080, 1560]
  ],
  null, null, null, null, null, null, //
];

Map<String, Object?> _row(String id, String evidence,
        {Object? hours, int total = 1, int day = 0}) =>
    {
      ...ownRow(id),
      'review_state': 'source',
      'evidence': evidence,
      'day': day,
      'hours': hours,
      'distance_m': 120.5,
      'total': total,
    };

class _Server {
  _Server(this.answer);
  final Object? Function(Map<String, dynamic> body) answer;
  final asked = <Map<String, dynamic>>[];
  int status = 200;
  late final client = MockClient((r) async {
    if (r.url.path.endsWith('own_data_hours_v1')) {
      return http.Response('[]', 200);
    }
    expect(r.url.path, '/rest/v1/rpc/own_data_meal_v1');
    expect(r.headers.containsKey('authorization'), isFalse);
    asked.add(jsonDecode(r.body) as Map<String, dynamic>);
    return http.Response(jsonEncode(answer(asked.last)), status,
        headers: {'content-type': 'application/json; charset=utf-8'});
  });
  MealPlacesRepository get repository => MealPlacesRepository(_on, client);
}

/// Sambungan yang bertindak seperti telefon: `close` membatalkan permintaan
/// yang belum dijawab.
class _Wire extends http.BaseClient {
  _Wire(this.server);
  final http.Client server;
  final waiting = <Completer<void>>[];
  bool closed = false;

  void answer() {
    for (final w in waiting) {
      if (!w.isCompleted) w.complete();
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (closed) throw http.ClientException('Client is already closed.');
    final gate = Completer<void>();
    waiting.add(gate);
    await gate.future;
    return server.send(request);
  }

  @override
  void close() {
    closed = true;
    for (final w in waiting) {
      if (!w.isCompleted) {
        w.completeError(http.ClientException('Connection closed'));
      }
    }
  }
}

/// Senarai kedai; jalur cip di atasnya juga boleh ditatal, ke sisi.
final _mainList = find
    .descendant(
        of: find.byKey(const Key('meal-list')), matching: find.byType(Scrollable))
    .first;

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

  Widget app(Widget home, List<Override> overrides,
          {Locale locale = const Locale('ms'), double scale = 1}) =>
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          // Isnin 28 Dis 2026, 11 malam waktu Malaysia.
          shopHoursClockProvider
              .overrideWithValue(() => DateTime.utc(2026, 12, 28, 15)),
          ...overrides,
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          locale: locale,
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
            for (final meal in MealTime.values)
              GoRoute(
                  path: '/${meal.name}',
                  builder: (_, __) => MealPlacesScreen(meal: meal)),
          ]),
        ),
      );
  List<Override> night(_Server s, {OwnDataLocationReader? locate}) => [
        ownDataSettingsProvider.overrideWithValue(_on),
        mealPlacesRepositoryProvider.overrideWithValue(s.repository),
        shopHoursRepositoryProvider
            .overrideWith((ref) => throw StateError('x')),
        ownDataLocationReaderProvider.overrideWithValue(
            locate ?? () async => (latitude: 3.13951, longitude: 101.68974)),
      ];

  test('reads a page and never sends an exact position', () async {
    final s = _Server((_) => [
          _row('src-A', 'hours', hours: _hours, total: 7),
          _row('src-B', 'type', total: 7),
        ]);
    final page = await s.repository.near(MealTime.lunch, 3.139512, 101.689741,
        radiusKm: 10, offset: 5, confirmedOnly: true);
    expect(s.asked.single, {
      'p_meal': 'lunch',
      'p_lat': 3.14,
      'p_lng': 101.69,
      'p_radius_m': 10000,
      'p_limit': 50,
      'p_offset': 5,
      'p_confirmed': true,
    });
    expect(page.total, 7);
    expect(page.places.map((p) => p.evidence),
        [MealEvidence.hours, MealEvidence.type]);
    expect(page.places.first.days!.first, [(open: 1080, close: 1560)]);
    expect(page.places.last.days, isNull);
  });

  test('a wrong answer is a problem, not an empty list', () async {
    for (final rows in <Object?>[
      {},
      [_row('src-A', 'maybe')],
      [_row('src-A', 'hours')],
      [_row('src-A', 'hours', hours: _hours, day: 1)],
      [_row('src-A', 'type', day: 7)],
      [_row('src-A', 'type')..remove('total')],
      [_row('src-A', 'hours', hours: [])],
    ]) {
      expect(
          _Server((_) => rows)
              .repository
              .near(MealTime.night, 3, 101, radiusKm: 5),
          throwsA(isA<OwnDataException>()),
          reason: '$rows');
    }
    final down = _Server((_) => [])..status = 500;
    expect(down.repository.near(MealTime.night, 3, 101, radiusKm: 5),
        throwsA(isA<OwnDataException>()));
  });

  testWidgets('known hours and guesses are told apart', (t) async {
    final s = _Server((_) => [
          _row('src-A', 'type', total: 3),
          _row('src-B', 'hours', hours: _hours, total: 3),
          _row('src-C', 'name', total: 3),
        ]);
    await t.pumpWidget(
        app(const MealPlacesScreen(meal: MealTime.night), night(s)));
    await _settle(t);
    expect(find.text('3 kedai dalam 10 km dari lokasi saya'), findsOneWidget);
    final ms = OwnDataStrings.ms;
    expect(find.text(ms['nightByType']!), findsOneWidget);
    await t.scrollUntilVisible(find.textContaining('Malam ini: '), 200,
        scrollable: _mainList);
    expect(find.textContaining('Malam ini: 6:00'), findsOneWidget);
    await t.scrollUntilVisible(find.text(ms['nightByName']!), 200,
        scrollable: _mainList);
    expect(find.byKey(const Key('meal-more')), findsNothing);
  });

  testWidgets('breakfast and lunch say which day the hours are for', (t) async {
    // Isnin 28 Dis 2026, 11 malam waktu Malaysia: sarapan seterusnya Selasa.
    final s = _Server((_) => [
          _row('src-A', 'hours', hours: _hours, total: 4),
          _row('src-B', 'hours',
              hours: [null, ..._hours.take(6)], day: 1, total: 4),
          _row('src-C', 'type', total: 4),
          _row('src-D', 'name', total: 4),
        ]);
    final ms = OwnDataStrings.ms;
    for (final meal in [MealTime.breakfast, MealTime.lunch]) {
      await t.pumpWidget(
          app(MealPlacesScreen(key: ValueKey(meal), meal: meal), night(s)));
      await _settle(t);
      expect(s.asked.last['p_meal'], meal.name);
      expect(find.text(ms['${meal.name}Title']!), findsOneWidget);
      expect(find.text(ms['${meal.name}Intro']!), findsOneWidget);
      for (final text in [
        find.textContaining('Hari ini: 6:00'),
        find.textContaining('Esok: 6:00'),
        find.text(ms['${meal.name}ByType']!),
        find.text(ms['${meal.name}ByName']!),
      ]) {
        await t.scrollUntilVisible(text, 200,
        scrollable: _mainList);
      }
      expect(find.textContaining('Malam ini'), findsNothing);
      await t.pumpWidget(const SizedBox());
    }
  });

  // Semua ujian lain menggantikan repositori, jadi tiada yang nampak sambungan
  // sebenar ditutup sebelum pelayan sempat menjawab.
  testWidgets('the real connection stays open until the server answers',
      (t) async {
    final s = _Server((_) => [{..._row('src-A', 'type'), 'display_name': 'Gerai Pak Abu'}]);
    final wire = _Wire(s.client);
    await http.runWithClient(() async {
      await t.pumpWidget(app(const MealPlacesScreen(meal: MealTime.night), [
        ownDataSettingsProvider.overrideWithValue(_on),
        ownDataLocationReaderProvider.overrideWithValue(
            () async => (latitude: 3.13951, longitude: 101.68974)),
      ]));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(wire.waiting, hasLength(1));
      wire.answer();
      await _settle(t);
      expect(find.text('Gerai Pak Abu'), findsOneWidget);
      expect(find.byKey(const Key('meal-retry')), findsNothing);
      expect(wire.closed, isFalse);
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      expect(wire.closed, isTrue, reason: 'ditutup apabila halaman ditutup');
    }, () => wire);
  });

  testWidgets('filters, distance and more pages', (t) async {
    final s = _Server((body) => [
          for (var i = 0; i < 2; i++)
            _row('src-${body['p_offset']}-$i', 'type', total: 4)
        ]);
    await t.pumpWidget(
        app(const MealPlacesScreen(meal: MealTime.night), night(s)));
    await _settle(t);
    await t.scrollUntilVisible(find.byKey(const Key('meal-more')), 300,
        scrollable: _mainList);
    await t.ensureVisible(find.byKey(const Key('meal-more')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('meal-more')));
    await _settle(t);
    expect(s.asked.last['p_offset'], 2);
    expect(find.byKey(const Key('meal-more')), findsNothing);
    await t.drag(find.byKey(const Key('meal-list')), const Offset(0, 2000));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('meal-confirmed')));
    await _settle(t);
    expect((s.asked.last['p_confirmed'], s.asked.last['p_offset']), (true, 0));
    await t.tap(find.byKey(const ValueKey('meal-radius-25')));
    await _settle(t);
    expect(s.asked.last['p_radius_m'], 25000);
  });

  testWidgets('no location: choose a town in any state', (t) async {
    final s = _Server((_) => [_row('src-A', 'type')]);
    await t.pumpWidget(app(const MealPlacesScreen(meal: MealTime.night),
        night(s, locate: () async => null)));
    await _settle(t);
    expect(find.byKey(const Key('meal-no-location')), findsOneWidget);
    expect(s.asked, isEmpty);
    await t.tap(find.byKey(const Key('meal-area')));
    await t.pumpAndSettle();
    // Tiada kunci teks yang terlepas ("nightPickArea" pernah dipaparkan begitu).
    expect(find.text('Pilih kawasan'), findsWidgets);
    final state = find.byKey(const ValueKey('own-area-state-Kelantan'));
    final list = find
        .descendant(
            of: find.byKey(const Key('own-area-sheet')),
            matching: find.byType(Scrollable))
        .first;
    await t.scrollUntilVisible(state, 200, scrollable: list);
    await t.pumpAndSettle();
    await t.tap(state);
    await t.pumpAndSettle();
    final town = find.byKey(const ValueKey('own-area-pick-Kota Bharu'));
    await t.scrollUntilVisible(town, 100, scrollable: list);
    await t.pumpAndSettle();
    await t.tap(town);
    await _settle(t);
    expect(s.asked.single['p_lat'], closeTo(6.12, .05));
    expect(find.textContaining('dari Kota Bharu'), findsOneWidget);
  });

  testWidgets('a town chosen while GPS is slow is not replaced', (t) async {
    final gps = Completer<({double latitude, double longitude})?>();
    final s = _Server((_) => [_row('src-A', 'type')]);
    await t.pumpWidget(app(const MealPlacesScreen(meal: MealTime.night),
        night(s, locate: () => gps.future)));
    await t.pump(const Duration(milliseconds: 50));
    Future<void> frames() async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.tap(find.byKey(const Key('meal-area')));
    await frames();
    await t.tap(find.byKey(const ValueKey('own-area-pick-Shah Alam')));
    await frames();
    gps.complete((latitude: 5.0, longitude: 103.0));
    await _settle(t);
    expect(s.asked, hasLength(1));
    expect(s.asked.single['p_lat'], closeTo(3.07, .05));
  });

  testWidgets('empty and failed are different, and failure can be retried',
      (t) async {
    final s = _Server((_) => []);
    await t.pumpWidget(
        app(const MealPlacesScreen(meal: MealTime.night), night(s)));
    await _settle(t);
    expect(
        find.textContaining('Tiada kedai ditemui dalam 10 km'), findsOneWidget);
    s.status = 500;
    await t.tap(find.byKey(const ValueKey('meal-radius-5')));
    await _settle(t);
    expect(find.byKey(const Key('meal-count')), findsNothing);
    s.status = 200;
    await t.tap(find.byKey(const Key('meal-retry')));
    await _settle(t);
    expect(find.textContaining('dalam 5 km'), findsOneWidget);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('fits a small phone with large text: $locale', (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final s = _Server((_) => [
            _row('src-A', 'hours', hours: _hours, total: 2),
            _row('src-B', 'name', total: 2),
          ]);
      for (final meal in MealTime.values) {
        await t.pumpWidget(app(
            MealPlacesScreen(key: ValueKey(meal), meal: meal), night(s),
            locale: locale, scale: 1.6));
        await _settle(t);
        expect(t.takeException(), isNull, reason: meal.name);
      }
      await t.tap(find.byKey(const Key('meal-area')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }

  test('every string exists in four languages', () {
    for (final m in [OwnDataStrings.en, OwnDataStrings.zh, OwnDataStrings.ta]) {
      expect(m.keys.toSet(), OwnDataStrings.ms.keys.toSet());
      for (final k in ['mealCount', 'mealEmpty']) {
        expect(m[k], allOf(contains('{km}'), contains('{area}')));
      }
    }
  });

  test('towns are listed once, inside their states', () {
    // (selatan, utara, barat, timur) setiap negeri, dibundarkan ke luar.
    const inside = {
      'Kuala Lumpur': (3.0, 3.3, 101.6, 101.8),
      'Selangor': (2.6, 3.9, 100.8, 102.0),
      'Putrajaya': (2.85, 3.0, 101.6, 101.8),
      'Negeri Sembilan': (2.4, 3.3, 101.7, 102.8),
      'Melaka': (2.0, 2.6, 101.9, 102.6),
      'Johor': (1.2, 2.9, 102.4, 104.4),
      'Pahang': (2.4, 4.8, 101.3, 103.7),
      'Terengganu': (3.9, 5.95, 102.4, 103.7),
      'Kelantan': (4.5, 6.3, 101.3, 102.7),
      'Perak': (3.6, 5.95, 100.3, 101.8),
      'Pulau Pinang': (5.1, 5.6, 100.1, 100.6),
      'Kedah': (5.05, 6.6, 99.6, 101.2),
      'Perlis': (6.2, 6.8, 100.1, 100.4),
      'Sabah': (4.0, 7.4, 115.2, 119.4),
      'Sarawak': (0.8, 5.1, 109.5, 115.7),
    };
    expect(ownDataAreasByState.keys, inside.keys);
    final all = ownDataAreasByState.values.expand((a) => a).toList();
    expect(all.length, greaterThan(200));
    expect(all.map((a) => a.$1).toSet(), hasLength(all.length));
    for (final MapEntry(key: state, value: areas)
        in ownDataAreasByState.entries) {
      final (south, north, west, east) = inside[state]!;
      expect(areas, isNotEmpty);
      for (final a in areas) {
        expect(a.$2, inInclusiveRange(south, north), reason: '$state ${a.$1}');
        expect(a.$3, inInclusiveRange(west, east), reason: '$state ${a.$1}');
      }
    }
  });

  test('a town is found the way people type it', () {
    List<String> names(String typed) =>
        [for (final (_, a) in searchOwnDataAreas(typed)) a.$1];
    for (final (typed, first) in const [
      ('johor bahru', 'Johor Bahru'),
      ('JB', 'Johor Bahru'),
      ('georgetown', 'George Town'),
      ('sg petani', 'Sungai Petani'),
      ('air keroh', 'Ayer Keroh'),
      ('tanjong tokong', 'Tanjung Tokong'),
      ('tanjung karang', 'Tanjong Karang'),
      ('taman tun', 'TTDI'),
      ('bukit bin', 'Bukit Bintang'),
      ('kk', 'Kota Kinabalu'),
      ('manjung', 'Sitiawan / Seri Manjung'),
    ]) {
      expect(names(typed).first, first, reason: typed);
    }
    expect(names('cheras'), ['Cheras (KL)', 'Cheras (Selangor)']);
    expect(names('langkawi'), ['Kuah (Langkawi)', 'Pantai Cenang (Langkawi)']);
    expect(names('penang').length, ownDataAreasByState['Pulau Pinang']!.length);
    expect(names('pinang'), names('penang'));
    expect(names('kl').length,
        greaterThanOrEqualTo(ownDataAreasByState['Kuala Lumpur']!.length));
    expect(names('zzz'), isEmpty);
    expect(names('  '), isEmpty);
    expect(ownDataStateNear(5.41, 100.33), 'Pulau Pinang');
    expect(ownDataStateNear(1.49, 103.74), 'Johor');
    expect(ownDataStateNear(1.55, 110.34), 'Sarawak');
    expect(ownDataStateNear(3.15, 101.71), 'Kuala Lumpur');
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.4),
    (Size(412, 892), 1.0),
  ]) {
    testWidgets('typing finds a town, at ${size.width} x$scale', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      OwnDataArea? got;
      await t.pumpWidget(app(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    got = await pickOwnDataArea(context, near: (5.41, 100.33)),
                child: const Text('buka'),
              ),
            ),
          ),
          const [],
          scale: scale));
      await t.pumpAndSettle();
      await t.tap(find.text('buka'));
      await t.pumpAndSettle();
      // Negeri di sekitar anda di atas dan sudah terbuka.
      expect(find.byKey(const ValueKey('own-area-pick-George Town')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('own-area-pick-Shah Alam')), findsNothing);
      await t.enterText(find.byKey(const Key('own-area-search')), 'zzz');
      await t.pumpAndSettle();
      expect(find.text('Tiada dalam senarai. Cuba pekan yang berdekatan.'),
          findsOneWidget);
      await t.enterText(find.byKey(const Key('own-area-search')), 'skudai');
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Johor'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('own-area-found-Skudai')));
      await t.pumpAndSettle();
      expect(got!.$1, 'Skudai');
    });
  }

  test('every text the app asks for by name exists', () {
    final asked = RegExp(r"\bt\(\s*'([A-Za-z][A-Za-z0-9_]+)'\s*\)");
    final missing = {
      for (final f in Directory('lib').listSync(recursive: true))
        // app_localizations.dart hanya menyebut t('kunci') dalam ulasannya.
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('app_localizations.dart'))
          for (final m in asked.allMatches(f.readAsStringSync()))
            if (!AppLocalizations.hasKey(m[1]!)) '${m[1]} (${f.path})',
    };
    expect(missing, isEmpty);
  });

  group('Home', () {
    Future<void> pump(WidgetTester t, OwnDataSettings settings) async {
      t.view.physicalSize = const Size(412, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final s = _Server((_) => []);
      await t.pumpWidget(app(const HomeScreen(), [
        ...night(s),
        ownDataSettingsProvider.overrideWithValue(settings),
        homeSuggestionProvider
            .overrideWith((ref) => Completer<HomeSuggestion>().future),
        nearbyPlacesProvider
            .overrideWith((ref) => Completer<PlacesOutcome>().future),
      ]));
      await t.pump(const Duration(milliseconds: 500));
    }

    for (final (meal, label) in [
      (MealTime.breakfast, 'Sarapan'),
      (MealTime.lunch, 'Tengah hari'),
      (MealTime.night, 'Tengah malam'),
    ]) {
      testWidgets('the tile opens the list: $label', (t) async {
        await pump(t, _on);
        final tile = find.byKey(Key('home-${meal.name}'));
        expect(find.descendant(of: tile, matching: find.text(label)),
            findsOneWidget);
        await t.tap(tile);
        await t.pump(const Duration(milliseconds: 100));
        await t.pump(const Duration(seconds: 1));
        expect(t.widget<MealPlacesScreen>(find.byType(MealPlacesScreen)).meal,
            meal);
      });
    }

    testWidgets('no tile while own data is off', (t) async {
      await pump(t, _off);
      for (final meal in MealTime.values) {
        expect(find.byKey(Key('home-${meal.name}')), findsNothing);
      }
    });
  });

  testWidgets('the app itself has a route for each meal', (t) async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final routes = {
      for (final r in c.read(routerProvider).configuration.routes)
        if (r is GoRoute) r.path: r,
    };
    await t.pumpWidget(const SizedBox());
    final context = t.element(find.byType(SizedBox));
    for (final (meal, path) in [
      (MealTime.breakfast, RoutePaths.breakfast),
      (MealTime.lunch, RoutePaths.lunch),
      (MealTime.night, RoutePaths.night),
    ]) {
      final state = GoRouterState(c.read(routerProvider).configuration,
          uri: Uri.parse(path),
          matchedLocation: path,
          fullPath: path,
          pathParameters: const {},
          pageKey: ValueKey(path));
      final screen = routes[path]!.builder!(context, state);
      expect((screen as MealPlacesScreen).meal, meal);
    }
  });

  testWidgets('one map filter at a time is sent and explained', (t) async {
    final r = FakeOwnDataRepository();
    await mount(t, r, MapProbe());
    final en = OwnDataStrings.en;
    Future<void> tap(MealTime meal) async {
      final chip = find.byKey(Key('own-data-${meal.name}-filter'));
      await t.ensureVisible(chip);
      await t.tap(chip);
      await t.pumpAndSettle();
    }

    await tap(MealTime.night);
    expect(find.text(en['nightMapNote']!), findsOneWidget);
    await tap(MealTime.lunch);
    expect(find.text(en['nightMapNote']!), findsNothing);
    expect(find.text(en['lunchMapNote']!), findsOneWidget);
    expect(r.filtersUsed.last, const OwnDataAreaFilters(meal: MealTime.lunch));
    await tap(MealTime.lunch);
    expect(find.text(en['lunchMapNote']!), findsNothing);
  });

  test('p_meal is sent only when chosen', () async {
    final bodies = <Map<String, dynamic>>[];
    final repo = HttpOwnDataRepository(_on, MockClient((r) async {
      bodies.add(jsonDecode(r.body) as Map<String, dynamic>);
      return http.Response('[]', 200);
    }));
    await repo.area(ownBounds,
        filters: const OwnDataAreaFilters(meal: MealTime.breakfast));
    await repo.area(ownBounds, filters: const OwnDataAreaFilters(term: 'a'));
    expect(bodies.first['p_meal'], 'breakfast');
    expect(bodies.last.containsKey('p_meal'), isFalse);
  });
}
