// V18 — Restaurant Detail on the PRODUCTION route regains Info | Menu | Komen.
//
// Release builds never enable the canonical detail flag (debug+QA only), so
// production always renders the legacy route. Before V18 that route was one
// long scroll with no Info/Menu/Komen at all. These tests pump the REAL
// RestaurantDetailScreen with the flag OFF (exactly what a release build does)
// and prove the three sections exist, switch, stay truthful, and that every
// function the production screen already had is still there.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/widgets/location_preview_card.dart';
import 'package:makan_mana/features/restaurant/canonical/canonical_restaurant_detail_screen.dart';
import 'package:makan_mana/features/restaurant/canonical/restaurant_detail_flags.dart';
import 'package:makan_mana/features/restaurant/canonical/restaurant_detail_view_model.dart';
import 'package:makan_mana/features/restaurant/restaurant_detail_screen.dart';
import 'package:makan_mana/models/place_summary.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _ms(String k) => AppLocalizations(const Locale('ms')).t(k);

const _placeId = 'ChIJ-v18-place';

PlaceSummary _place({
  List<String> reasons = const ['withinBudget', 'nearYou'],
}) =>
    PlaceSummary(
      placeId: _placeId,
      name: 'Restoran Pelita Ipoh',
      cuisine: 'Mamak',
      emoji: '🍛',
      rating: 4.3,
      userRatingCount: 88,
      priceLevel: 2,
      distanceKm: 1.4,
      isOpen: true,
      address: 'Jalan Sultan Idris Shah, 30000 Ipoh',
      matchScore: 91,
      matchReasonKeys: reasons,
      priceEstimate: 'RM10 - RM15',
    );

final _reviewAina = <String, dynamic>{
  'displayName': 'Aina',
  'rating': 5,
  'text': 'Roti canai rangup, kuah dal sedap.',
  'source': 'checkin',
};

Future<SharedPreferences> _prefs({Duration? checkedInAgo}) async {
  SharedPreferences.setMockInitialValues({
    if (checkedInAgo != null)
      'checkin_$_placeId':
          DateTime.now().subtract(checkedInAgo).toIso8601String(),
  });
  return SharedPreferences.getInstance();
}

Widget _app(
  Widget home,
  SharedPreferences prefs, {
  PlaceSummary? place,
  List<Map<String, dynamic>> reviews = const [],
  bool dark = false,
  double width = 412,
  double scale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      currentSuggestionProvider.overrideWith((ref) => place ?? _place()),
      placeReviewsProvider.overrideWith((ref, id) => Stream.value(reviews)),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('ms'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 920),
          textScaler: TextScaler.linear(scale),
        ),
        child: home,
      ),
    ),
  );
}

Future<void> _pump(WidgetTester t, Widget w) async {
  await t.pumpWidget(w);
  await t.pump();
  await t.pump(const Duration(milliseconds: 200));
}

Future<void> _openTab(WidgetTester t, String key) async {
  final tab = find.byKey(Key(key));
  // On a small screen / large text the pinned tab bar starts below the fold
  // and is not built yet — scroll the page up the way a user would.
  for (var i = 0; i < 6 && tab.evaluate().isEmpty; i++) {
    await t.drag(find.byType(NestedScrollView), const Offset(0, -300));
    await t.pumpAndSettle();
  }
  await t.ensureVisible(tab);
  await t.tap(tab);
  await t.pumpAndSettle();
}

int _tabIndex(WidgetTester t) => DefaultTabController.of(
        t.element(find.byKey(const Key('restaurant-detail-tabs'))))
    .index;

void main() {
  setUp(RestaurantDetailFlags.resetToSafeDefault);
  tearDown(RestaurantDetailFlags.resetToSafeDefault);

  const detail = RestaurantDetailScreen(placeId: _placeId);

  group('A/B — production route exposes Info | Menu | Komen', () {
    testWidgets('release flag is OFF and the three tabs exist in order',
        (t) async {
      expect(RestaurantDetailFlags.canonicalRestaurantDetailEnabled, isFalse);
      await _pump(t, _app(detail, await _prefs()));
      expect(t.takeException(), isNull);
      final labels =
          t.widgetList<Tab>(find.byType(Tab)).map((tab) => tab.text).toList();
      expect(labels, ['Info', 'Menu', 'Komen']);
      expect(_tabIndex(t), CanonicalRestaurantDetailBody.infoTabIndex,
          reason: 'Info is the default tab');
      expect(find.byKey(const Key('restaurant-profile-tab')), findsOneWidget);
    });

    testWidgets('selecting each section changes the content, repeatedly',
        (t) async {
      await _pump(t, _app(detail, await _prefs()));
      for (var round = 0; round < 2; round++) {
        await _openTab(t, 'tab-menu');
        expect(_tabIndex(t), CanonicalRestaurantDetailBody.menuTabIndex);
        expect(find.byKey(const Key('restaurant-menu-tab')), findsOneWidget);

        await _openTab(t, 'tab-reviews');
        expect(_tabIndex(t), CanonicalRestaurantDetailBody.commentsTabIndex);
        expect(find.byKey(const Key('restaurant-reviews-tab')), findsOneWidget);

        await _openTab(t, 'tab-profile');
        expect(_tabIndex(t), CanonicalRestaurantDetailBody.infoTabIndex);
        expect(find.byKey(const Key('restaurant-profile-tab')), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    });
  });

  group('C/D/M — Info is real and truthful', () {
    testWidgets('Info shows the recommendation reason, hours and location',
        (t) async {
      await _pump(t, _app(detail, await _prefs()));
      // M — "Mengapa ia sesuai untuk anda" is kept, at the top of Info.
      expect(find.byKey(const Key('restaurant-why-fits')), findsOneWidget);
      expect(find.text(_ms('whyFits')), findsOneWidget);
      expect(find.text(_ms('withinBudget')), findsOneWidget);
      // C — real metadata the app actually has.
      expect(find.byType(LocationPreviewCard), findsOneWidget);
      expect(find.text('Jalan Sultan Idris Shah, 30000 Ipoh'), findsWidgets);
      expect(find.text('Mamak'), findsWidgets);
    });

    testWidgets('open status is stated ONCE, never contradicted in Info',
        (t) async {
      // The header's evidence-based "Buka sekarang" stays; without a real
      // schedule the Info tab must not add "waktu operasi belum disahkan"
      // under it (canonical_hours_honesty_test, same rule).
      await _pump(t, _app(detail, await _prefs()));
      expect(find.text(_ms('openNow')), findsOneWidget);
      expect(find.text(_ms('hoursTitle')), findsNothing);
      expect(find.text(_ms('hoursUnknown')), findsNothing);
    });

    testWidgets('a REAL schedule still shows in Info', (t) async {
      await _pump(
        t,
        _app(
          Scaffold(
            body: CanonicalRestaurantDetailBody(
              vm: RestaurantDetailViewModel(
                placeId: _placeId,
                title: 'Restoran Pelita Ipoh',
                sourceMode: CardSourceMode.live,
                gallery: const DetailGallery(images: []),
                businessState: CardBusinessState.active,
                hours: const DetailHours(
                  model: CardHoursModel.unknown,
                  todayLabel: '07:00–22:00',
                ),
                rating: const CardRatingModel(rating: 4.3),
                price: CardPriceModel.unknown,
                location: const LocationInfo(address: 'Jalan Sultan Idris Shah'),
              ),
              header: const SizedBox(height: 40, child: Text('HEADER')),
              omitHoursWithoutSchedule: true,
            ),
          ),
          await _prefs(),
        ),
      );
      expect(find.text(_ms('hoursTitle')), findsOneWidget);
      expect(find.textContaining('07:00–22:00'), findsOneWidget);
    });

    testWidgets('no reason, no invented reason section', (t) async {
      await _pump(t,
          _app(detail, await _prefs(), place: _place(reasons: const [])));
      expect(find.byKey(const Key('restaurant-why-fits')), findsNothing);
      expect(find.text(_ms('whyFits')), findsNothing);
    });

    testWidgets('missing phone/website is NOT fabricated', (t) async {
      await _pump(t, _app(detail, await _prefs()));
      // The production summary has no phone or website: no call/website
      // button, only the existing truthful "unavailable" row.
      expect(find.byIcon(Icons.call_outlined), findsNothing);
      expect(find.byIcon(Icons.public_outlined), findsNothing);
      expect(find.text(_ms('contactUnavailable')), findsOneWidget);
    });
  });

  group('E/F/J — Menu', () {
    testWidgets('no menu data: clean truthful empty state, no fake item',
        (t) async {
      await _pump(t, _app(detail, await _prefs()));
      await _openTab(t, 'tab-menu');
      expect(find.byKey(const Key('restaurant-menu-empty')), findsOneWidget);
      expect(find.text(_ms('emptyMenuTitle')), findsOneWidget);
      expect(find.byIcon(Icons.mode_comment_outlined), findsNothing);
    });

    RestaurantDetailViewModel menuVm() => RestaurantDetailViewModel(
          placeId: _placeId,
          title: 'Restoran Pelita Ipoh',
          sourceMode: CardSourceMode.live,
          gallery: const DetailGallery(images: []),
          businessState: CardBusinessState.active,
          hours: const DetailHours(model: CardHoursModel.unknown),
          rating: const CardRatingModel(rating: 4.3),
          price: CardPriceModel.unknown,
          location: const LocationInfo(address: 'Jalan Sultan Idris Shah'),
          menuItems: const [
            DetailMenuItem(
                id: 'm-roti',
                section: 'makanan',
                name: 'Roti Canai',
                price: 1.8),
            DetailMenuItem(
                id: 'm-teh',
                section: 'minuman',
                name: 'Teh Tarik',
                price: 2.5),
          ],
          actions: const DetailActionConfig(canRate: true),
        );

    Widget body({void Function(DetailMenuItem)? onComments}) => Scaffold(
          body: CanonicalRestaurantDetailBody(
            vm: menuVm(),
            header: const SizedBox(height: 40, child: Text('HEADER')),
            showProfileActions: false,
            onOpenMenuItemComments: onComments,
          ),
        );

    testWidgets('menu data renders with the per-item Komen affordance',
        (t) async {
      DetailMenuItem? opened;
      await _pump(
          t, _app(body(onComments: (item) => opened = item), await _prefs()));
      await _openTab(t, 'tab-menu');
      expect(find.text('Roti Canai'), findsOneWidget);
      expect(find.text('Teh Tarik'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('restaurant-menu-comments-m-roti')));
      expect(opened?.id, 'm-roti');
    });

    testWidgets('no proven canonical identity: no comment target offered',
        (t) async {
      await _pump(t, _app(body(), await _prefs()));
      await _openTab(t, 'tab-menu');
      expect(find.text('Roti Canai'), findsOneWidget);
      expect(find.byKey(const ValueKey('restaurant-menu-comments-m-roti')),
          findsNothing);
    });
  });

  group('G/H/I — Komen', () {
    testWidgets('MakanMana community comments render', (t) async {
      await _pump(t, _app(detail, await _prefs(), reviews: [_reviewAina]));
      await _openTab(t, 'tab-reviews');
      expect(find.byKey(const Key('restaurant-community-reviews')),
          findsOneWidget);
      expect(find.text('Aina'), findsOneWidget);
      expect(find.text('Roti canai rangup, kuah dal sedap.'), findsOneWidget);
    });

    testWidgets('no comments: empty state', (t) async {
      await _pump(t, _app(detail, await _prefs()));
      await _openTab(t, 'tab-reviews');
      expect(find.byKey(const Key('restaurant-community-reviews-empty')),
          findsOneWidget);
      expect(find.text(_ms('noMakanManaReviews')), findsOneWidget);
    });

    Future<Finder> writeEntry(WidgetTester t, {Duration? checkedInAgo}) async {
      await _pump(t, _app(detail, await _prefs(checkedInAgo: checkedInAgo)));
      await _openTab(t, 'tab-reviews');
      return find.byKey(const Key('restaurant-write-review'));
    }

    testWidgets('not checked in: no write entry (server would reject it)',
        (t) async {
      expect(await writeEntry(t), findsNothing);
    });

    testWidgets('checked in 3 min ago: still no write entry (>= 5 min)',
        (t) async {
      expect(await writeEntry(t, checkedInAgo: const Duration(minutes: 3)),
          findsNothing);
    });

    testWidgets('checked in 10 min ago: write entry enabled', (t) async {
      final entry =
          await writeEntry(t, checkedInAgo: const Duration(minutes: 10));
      expect(entry, findsOneWidget);
      expect(t.widget<ButtonStyleButton>(entry).onPressed, isNotNull);
    });
  });

  group('K/L — existing actions preserved', () {
    testWidgets('maps, save, share and the location card remain', (t) async {
      await _pump(t, _app(detail, await _prefs()));
      for (final key in const [
        'openMap',
        'save',
        'share',
        'checkinAction',
        'deliveryRate',
        'logSpendToWallet',
      ]) {
        expect(find.byTooltip(_ms(key)), findsOneWidget, reason: key);
      }
      // "Buka Peta" on the location card inside Info.
      expect(
          find.descendant(
              of: find.byType(LocationPreviewCard),
              matching: find.text(_ms('openMap'))),
          findsOneWidget);
      // The canonical compact action grid is NOT duplicated under the header.
      expect(find.byKey(const ValueKey('detail-action-maps')), findsNothing);
    });

    testWidgets('no Follow strip in production', (t) async {
      await _pump(t, _app(detail, await _prefs()));
      expect(find.byKey(const Key('restaurant-engagement-strip')), findsNothing);
    });

    test('production route wires no merchant promotion, Follow or menu '
        'analytics (merchant ecosystem stays on HOLD)', () {
      final src = File('lib/features/restaurant/restaurant_detail_screen.dart')
          .readAsStringSync()
          .replaceAll('\r\n', '\n');
      final start = src.indexOf('future: demoMode ? null : _canonicalFuture()');
      final end = src.indexOf('Widget _legacyHeader(');
      expect(start, greaterThan(0));
      expect(end, greaterThan(start));
      final production = src.substring(start, end);
      for (final forbidden in const [
        'promotions:',
        'onPromotionsShown',
        'engagement:',
        'RestaurantFollowButton',
        'onMenuTabOpened',
        'menuItemViewed',
        'menuOpened',
        'cmsCanonicalPlaceId',
      ]) {
        expect(production.contains(forbidden), isFalse, reason: forbidden);
      }
    });
  });

  group('N — small Android screens', () {
    for (final dark in const [false, true]) {
      testWidgets('360dp x1.3 ${dark ? 'Dark' : 'Bright'}: all tabs, no overflow',
          (t) async {
        await t.binding.setSurfaceSize(const Size(360, 780));
        addTearDown(() => t.binding.setSurfaceSize(null));
        await _pump(
            t,
            _app(detail, await _prefs(),
                reviews: [_reviewAina], dark: dark, width: 360, scale: 1.3));
        expect(t.takeException(), isNull);
        for (final tab in const ['tab-menu', 'tab-reviews', 'tab-profile']) {
          await _openTab(t, tab);
          expect(t.takeException(), isNull, reason: tab);
        }
      });
    }
  });

  testWidgets('O — Android back leaves Restaurant Detail', (t) async {
    final prefs = await _prefs();
    await _pump(
      t,
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => detail),
                ),
                child: const Text('open-detail'),
              ),
            ),
          ),
        ),
        prefs,
      ),
    );
    await t.tap(find.text('open-detail'));
    await t.pumpAndSettle();
    expect(find.byType(RestaurantDetailScreen), findsOneWidget);
    await _openTab(t, 'tab-menu'); // back must work from any tab

    // The exact message Android's system back sends to Flutter.
    await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
      (_) {},
    );
    await t.pumpAndSettle();
    expect(find.byType(RestaurantDetailScreen), findsNothing);
    expect(find.text('open-detail'), findsOneWidget);
  });
}
