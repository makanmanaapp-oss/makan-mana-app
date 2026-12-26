// Kedai Supabase di luar peta: Home, cadangan, butiran dan check-in.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/services/cloud_suggestion_service.dart';
import 'package:makan_mana/core/utils/shop_labels.dart';
import 'package:makan_mana/features/explore/explore_screen.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/home/home_screen.dart';
import 'package:makan_mana/features/notifications/notification_providers.dart';
import 'package:makan_mana/features/place_cards/place_card_adapter.dart';
import 'package:makan_mana/features/restaurant/restaurant_detail_screen.dart';
import 'package:makan_mana/features/suggestions/suggestion_repository.dart';
import 'package:makan_mana/features/suggestions/suggestion_screen.dart';
import 'package:makan_mana/models/daily_usage.dart';
import 'package:makan_mana/models/place_summary.dart';
import 'package:makan_mana/models/places_outcome.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'own_data_fixtures.dart';

const _label = 'Belum disahkan';
const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://example.supabase.co',
  publishableKey: 'sb_publishable_test',
);

/// Seperti jawapan pelayan untuk kedai yang belum disemak.
PlaceSummary _shop([String id = 'src-A', String name = 'Kedai Sumber']) =>
    PlaceSummary.fromMap({
      'placeId': id,
      'name': name,
      'cuisine': 'Kafe',
      'rating': 0,
      'userRatingCount': 0,
      'priceLevel': 0,
      'distanceKm': 0.4,
      'isOpen': true,
      'address': 'Jalan Ujian, Shah Alam',
      'matchScore': 70,
      'matchReasonKeys': ['nearLocation'],
      'negativeSignals': ['price_estimated', 'hours_unverified'],
      'halalStatus': 'unknown',
    });

void main() {
  late SharedPreferences prefs;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Widget host(Widget child, List<Override> overrides,
          {Size size = const Size(412, 892), double scale = 1}) =>
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          ownDataSettingsProvider.overrideWithValue(_on),
          ...overrides,
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ms'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: MediaQuery(
            data:
                MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
            child: child,
          ),
        ),
      );
  Future<void> pump(WidgetTester t, Widget w,
      {Size size = const Size(412, 892)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(w);
    await t.pump(const Duration(milliseconds: 120));
    await t.pump(const Duration(milliseconds: 400));
  }

  test('own data picks the Supabase functions; the old app keeps the old ones',
      () {
    const names = ['getSuggestions', 'nextSuggestion', 'getNearbyPlaces'];
    String name(bool own, String n) =>
        CloudSuggestionService(firebaseReady: false, ownData: own)
            .shopFunction(n);
    expect([for (final n in names) name(false, n)], names);
    expect([for (final n in names) name(true, n)],
        ['getSuggestionsOwn', 'nextSuggestionOwn', 'getNearbyPlacesOwn']);
    for (final enabled in [true, false]) {
      final c = ProviderContainer(overrides: [
        ownDataSettingsProvider.overrideWithValue(OwnDataSettings(
            enabled: enabled, origin: _on.origin, publishableKey: _on.publishableKey)),
      ]);
      addTearDown(c.dispose);
      expect(c.read(cloudSuggestionServiceProvider).ownData, enabled);
    }
  });

  test('the label leads the line, and only for unverified shops', () {
    final l = AppLocalizations(const Locale('ms'));
    expect(shopTypeLabel(l, _shop()), '$_label · Kafe');
    expect(shopTypeLabel(l, _shop('CCM-1')), 'Kafe');
    expect(withShopStatus(l, 'src-A', ''), _label);
    expect(withShopStatus(l, null, 'x'), 'x');
    expect(
        placeCardFromSummary(_shop()).warnings.map((w) => w.labelKey),
        contains('ownMapUnverified'));
    final p = placeSummaryFromOwnData(ownSource());
    expect((p.placeId, p.canonicalPlaceId, p.priceLevel, p.rating),
        ('src-A', null, 0, 0));
    expect(placeSummaryFromOwnData(ownPlace()).canonicalPlaceId, 'PLC-A');
  });

  for (final (size, scale) in const [
    (Size(320, 720), 1.2),
    (Size(412, 892), 1.0),
    (Size(412, 892), 1.3),
  ]) {
    testWidgets('Home labels hero and grid at ${size.width} x$scale',
        (t) async {
      await pump(
          t,
          host(const HomeScreen(), [
            homeSuggestionProvider.overrideWith((ref) async => HomeSuggestion(
                primary: _shop('src-H', 'Kedai Pilihan'),
                alternatives: const [],
                source: 'own_supabase')),
            nearbyPlacesProvider.overrideWith((ref) async => PlacesOutcome.ok(
                [_shop('src-1', 'Kedai Satu'), _shop('CCM-2', 'Kedai Dua')])),
            dailyUsageProvider.overrideWith((ref) async => const DailyUsage(
                userId: 'test',
                date: '20260807',
                plan: 'free',
                spinUsed: 1,
                spinLimit: 3)),
            unreadNotificationCountProvider.overrideWithValue(0),
          ], size: size, scale: scale),
          size: size);
      expect(t.takeException(), isNull);
      final scroll = find
          .descendant(
              of: find.byType(HomeScreen), matching: find.byType(Scrollable))
          .first;
      await t.scrollUntilVisible(find.text('Kedai Pilihan'), 150,
          scrollable: scroll);
      expect(find.text(_label), findsOneWidget);
      await t.scrollUntilVisible(find.text('Kedai Satu'), 150,
          scrollable: scroll);
      expect(find.text('$_label · Kafe'), findsOneWidget);
      expect(find.text('Kafe'), findsWidgets);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Explore card carries the label', (t) async {
    await pump(t, host(Scaffold(body: ExplorePlaceCard(place: _shop())), []));
    expect(find.text('$_label · Kafe'), findsOneWidget);
  });

  testWidgets('suggestion screen carries the label', (t) async {
    await pump(
        t,
        host(const SuggestionScreen(),
            [currentSuggestionProvider.overrideWith((ref) => _shop())]));
    expect(find.byKey(const Key('suggestion-unverified')), findsOneWidget);
    expect(find.textContaining('halal-friendly'), findsNothing);
    expect(t.takeException(), isNull);
  });

  group('details opened with only an ID (favourites, notifications, links)', () {
    Future<FakeOwnDataRepository> open(WidgetTester t, String id,
        {Future<OwnDataPlace?> Function(String)? onDetail,
        PlaceSummary? current}) async {
      final repo = FakeOwnDataRepository();
      if (onDetail != null) repo.onDetail = onDetail;
      await pump(
          t,
          host(RestaurantDetailScreen(placeId: id), [
            ownDataRepositoryProvider.overrideWithValue(repo),
            currentSuggestionProvider.overrideWith((ref) => current),
          ]));
      return repo;
    }

    testWidgets('reads that shop from Supabase, not the last suggestion',
        (t) async {
      final repo = await open(t, 'src-A',
          onDetail: (id) async => ownSource(id),
          current: _shop('src-B', 'Kedai Lain'));
      expect(repo.detailCalls, ['src-A']);
      expect(find.textContaining('Synthetic Cafe src-A'), findsWidgets);
      expect(find.text('Kedai Lain'), findsNothing);
      expect(find.text('$_label · cafe'), findsOneWidget);
      expect(find.byKey(const Key('detail-unverified')), findsOneWidget);
      expect(find.byKey(const Key('shop-data-credit')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a reviewed shop has no unverified label', (t) async {
      await open(t, 'PLC-A');
      expect(find.byKey(const Key('detail-unverified')), findsNothing);
      expect(find.byKey(const Key('shop-data-credit')), findsNothing);
      expect(find.textContaining(_label), findsNothing);
    });

    testWidgets('a withdrawn shop says so', (t) async {
      await open(t, 'src-A',
          onDetail: (_) async => null, current: _shop('src-B', 'Kedai Lain'));
      expect(find.text('Kedai Lain'), findsNothing);
      expect(find.text(AppLocalizations(const Locale('ms')).t('detailNotFound')),
          findsOneWidget);
    });

    testWidgets('an outage can be retried', (t) async {
      var down = true;
      final repo = await open(t, 'src-A', onDetail: (id) async {
        if (down) throw const OwnDataException(OwnDataProblem.unavailable);
        return ownSource(id);
      });
      down = false;
      await t.tap(find.byIcon(Icons.refresh));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(repo.detailCalls.length, 2);
      expect(find.textContaining('Synthetic Cafe src-A'), findsWidgets);
    });

    testWidgets('a tapped card needs no second read', (t) async {
      final repo = await open(t, 'src-A', current: _shop());
      expect(repo.detailCalls, isEmpty);
      expect(find.text('Kedai Sumber'), findsWidgets);
    });
  });
}
