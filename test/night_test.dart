// Kategori "Tengah malam": bacaan pelayan, senarai yang jujur tentang waktu,
// pilihan kawasan, jubin di Home dan penapis di peta.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/localization/own_data_strings.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/own_data/night_places.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/explore/own_data/own_data_areas.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/home/home_screen.dart';
import 'package:makan_mana/features/night/night_screen.dart';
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
        {Object? hours, int total = 1}) =>
    {
      ...ownRow(id),
      'review_state': 'source',
      'night_evidence': evidence,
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
    if (r.url.path.endsWith('own_data_hours_v1')) return http.Response('[]', 200);
    expect(r.url.path, '/rest/v1/rpc/own_data_night_v1');
    expect(r.headers.containsKey('authorization'), isFalse);
    asked.add(jsonDecode(r.body) as Map<String, dynamic>);
    return http.Response(jsonEncode(answer(asked.last)), status,
        headers: {'content-type': 'application/json; charset=utf-8'});
  });
  NightPlacesRepository get repository => NightPlacesRepository(_on, client);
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
            GoRoute(path: '/night', builder: (_, __) => const NightScreen()),
          ]),
        ),
      );
  List<Override> night(_Server s, {OwnDataLocationReader? locate}) => [
        ownDataSettingsProvider.overrideWithValue(_on),
        nightPlacesRepositoryProvider.overrideWithValue(s.repository),
        shopHoursRepositoryProvider.overrideWith((ref) => throw StateError('x')),
        ownDataLocationReaderProvider.overrideWithValue(
            locate ?? () async => (latitude: 3.13951, longitude: 101.68974)),
      ];

  test('reads a page and never sends an exact position', () async {
    final s = _Server((_) => [
          _row('src-A', 'hours', hours: _hours, total: 7),
          _row('src-B', 'type', total: 7),
        ]);
    final page = await s.repository
        .near(3.139512, 101.689741, radiusKm: 10, offset: 5, confirmedOnly: true);
    expect(s.asked.single, {
      'p_lat': 3.14,
      'p_lng': 101.69,
      'p_radius_m': 10000,
      'p_limit': 50,
      'p_offset': 5,
      'p_confirmed': true,
    });
    expect(page.total, 7);
    expect(page.places.map((p) => p.evidence),
        [NightEvidence.hours, NightEvidence.type]);
    expect(page.places.first.days!.first, [(open: 1080, close: 1560)]);
    expect(page.places.last.days, isNull);
  });

  test('a wrong answer is a problem, not an empty list', () async {
    for (final rows in <Object?>[
      {},
      [_row('src-A', 'maybe')],
      [_row('src-A', 'hours')],
      [_row('src-A', 'type')..remove('total')],
      [_row('src-A', 'hours', hours: [])],
    ]) {
      expect(_Server((_) => rows).repository.near(3, 101, radiusKm: 5),
          throwsA(isA<OwnDataException>()),
          reason: '$rows');
    }
    final down = _Server((_) => [])..status = 500;
    expect(down.repository.near(3, 101, radiusKm: 5),
        throwsA(isA<OwnDataException>()));
  });

  test('a night belongs to the day it started, Malaysian time', () {
    DateTime my(int day, int hour) => DateTime.utc(2026, 12, day, hour - 8);
    expect(nightDay(my(28, 23)), 0);
    expect(nightDay(my(29, 2)), 0, reason: '2 pagi Selasa masih malam Isnin');
    expect(nightDay(my(29, 6)), 1);
  });

  testWidgets('known hours and guesses are told apart', (t) async {
    final s = _Server((_) => [
          _row('src-A', 'type', total: 3),
          _row('src-B', 'hours', hours: _hours, total: 3),
          _row('src-C', 'name', total: 3),
        ]);
    await t.pumpWidget(app(const NightScreen(), night(s)));
    await _settle(t);
    expect(find.text('3 kedai dalam 10 km dari lokasi saya'), findsOneWidget);
    final ms = OwnDataStrings.ms;
    expect(find.text(ms['nightByType']!), findsOneWidget);
    await t.scrollUntilVisible(find.textContaining('Malam ini: '), 200);
    expect(find.textContaining('Malam ini: 6:00'), findsOneWidget);
    await t.scrollUntilVisible(find.text(ms['nightByName']!), 200);
    expect(find.byKey(const Key('night-more')), findsNothing);
  });

  testWidgets('filters, distance and more pages', (t) async {
    final s = _Server((body) => [
          for (var i = 0; i < 2; i++)
            _row('src-${body['p_offset']}-$i', 'type', total: 4)
        ]);
    await t.pumpWidget(app(const NightScreen(), night(s)));
    await _settle(t);
    await t.scrollUntilVisible(find.byKey(const Key('night-more')), 300);
    await t.tap(find.byKey(const Key('night-more')));
    await _settle(t);
    expect(s.asked.last['p_offset'], 2);
    expect(find.byKey(const Key('night-more')), findsNothing);
    await t.drag(find.byKey(const Key('night-list')), const Offset(0, 2000));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('night-confirmed')));
    await _settle(t);
    expect((s.asked.last['p_confirmed'], s.asked.last['p_offset']), (true, 0));
    await t.tap(find.byKey(const ValueKey('night-radius-25')));
    await _settle(t);
    expect(s.asked.last['p_radius_m'], 25000);
  });

  testWidgets('no location: choose a town in any of the four states',
      (t) async {
    final s = _Server((_) => [_row('src-A', 'type')]);
    await t.pumpWidget(
        app(const NightScreen(), night(s, locate: () async => null)));
    await _settle(t);
    expect(find.byKey(const Key('night-no-location')), findsOneWidget);
    expect(s.asked, isEmpty);
    await t.tap(find.byKey(const Key('night-area')));
    await t.pumpAndSettle();
    final town = find.byKey(const ValueKey('own-area-pick-Kota Bharu'));
    await t.scrollUntilVisible(town, 300,
        scrollable: find.descendant(
            of: find.byKey(const Key('own-area-sheet')),
            matching: find.byType(Scrollable)));
    await t.tap(town);
    await _settle(t);
    expect(s.asked.single['p_lat'], closeTo(6.12, .05));
    expect(find.textContaining('dari Kota Bharu'), findsOneWidget);
  });

  testWidgets('a town chosen while GPS is slow is not replaced', (t) async {
    final gps = Completer<({double latitude, double longitude})?>();
    final s = _Server((_) => [_row('src-A', 'type')]);
    await t.pumpWidget(
        app(const NightScreen(), night(s, locate: () => gps.future)));
    await t.pump(const Duration(milliseconds: 50));
    Future<void> frames() async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.tap(find.byKey(const Key('night-area')));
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
    await t.pumpWidget(app(const NightScreen(), night(s)));
    await _settle(t);
    expect(find.textContaining('Tiada kedai ditemui dalam 10 km'),
        findsOneWidget);
    s.status = 500;
    await t.tap(find.byKey(const ValueKey('night-radius-5')));
    await _settle(t);
    expect(find.byKey(const Key('night-count')), findsNothing);
    s.status = 200;
    await t.tap(find.byKey(const Key('night-retry')));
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
      await t.pumpWidget(
          app(const NightScreen(), night(s), locale: locale, scale: 1.6));
      await _settle(t);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('night-area')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }

  test('every string exists in four languages', () {
    for (final m in [OwnDataStrings.en, OwnDataStrings.zh, OwnDataStrings.ta]) {
      expect(m.keys.toSet(), OwnDataStrings.ms.keys.toSet());
      for (final k in ['nightCount', 'nightEmpty']) {
        expect(m[k], allOf(contains('{km}'), contains('{area}')));
      }
    }
  });

  test('towns are listed once, inside their states', () {
    expect(ownDataAreasByState.keys,
        ['Selangor', 'Negeri Sembilan', 'Terengganu', 'Kelantan']);
    final all = ownDataAreasByState.values.expand((a) => a).toList();
    expect(all.map((a) => a.$1).toSet(), hasLength(all.length));
    for (final a in all) {
      expect(a.$2, inInclusiveRange(2.3, 6.3), reason: a.$1);
      expect(a.$3, inInclusiveRange(100.7, 103.7), reason: a.$1);
    }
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

    testWidgets('the tile opens the list', (t) async {
      await pump(t, _on);
      final tile = find.byKey(const Key('home-night'));
      expect(find.descendant(of: tile, matching: find.text('Tengah malam')),
          findsOneWidget);
      await t.tap(tile);
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(NightScreen), findsOneWidget);
    });

    testWidgets('no tile while own data is off', (t) async {
      await pump(t, _off);
      expect(find.byKey(const Key('home-night')), findsNothing);
    });
  });

  testWidgets('the map filter is sent and explained', (t) async {
    final r = FakeOwnDataRepository();
    await mount(t, r, MapProbe());
    final chip = find.byKey(const Key('own-data-night-filter'));
    await t.ensureVisible(chip);
    await t.tap(chip);
    await t.pumpAndSettle();
    expect(find.text(OwnDataStrings.en['nightMapNote']!), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('own-data-search')));
    await t.tap(find.byKey(const Key('own-data-search')));
    await t.pumpAndSettle();
    expect(r.filtersUsed.last, const OwnDataAreaFilters(night: true));
  });

  test('p_night is sent only when chosen', () async {
    final bodies = <Map<String, dynamic>>[];
    final repo = HttpOwnDataRepository(
        _on,
        MockClient((r) async {
          bodies.add(jsonDecode(r.body) as Map<String, dynamic>);
          return http.Response('[]', 200);
        }));
    await repo.area(ownBounds, filters: const OwnDataAreaFilters(night: true));
    await repo.area(ownBounds, filters: const OwnDataAreaFilters(term: 'a'));
    expect(bodies.first['p_night'], isTrue);
    expect(bodies.last.containsKey('p_night'), isFalse);
  });
}
