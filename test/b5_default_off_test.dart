// B5 DEFAULT-OFF — owner-approved safety patch, 23 Sep 2026.
//
// One switch, `kB5AnalyticsEnabled`, false. It must silence exactly two events,
// `cms_impression` and `cms_cta_tapped`, and nothing else: banners render, CTAs
// navigate, a featured shop opens, and every ordinary event still reaches the
// analytics boundary.
//
// WHERE THE BOUNDARY IS. Events are recorded at `EventRepository.log`, not at
// `EventLogger`. The real `EventLogger` runs, and `EventRepository.log` is the
// ONE place in `lib/` that calls `FirebaseAnalytics` (the structural test at the
// bottom pins that). So "EventRepository.log never received it" means Firestore
// `events` AND Firebase Analytics never received it.
//
// NOT VACUOUS. Every "zero events" case is paired with the same scenario run with
// the switch forced ON in the test scope, which must produce the event. A
// scenario that simply never reached the emitter would fail its control.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/events/b5_analytics.dart';
import 'package:makan_mana/core/events/event_types.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/cms/cms_banner.dart';
import 'package:makan_mana/features/cms/cms_content.dart';
import 'package:makan_mana/features/cms/cms_impression_tracker.dart';
import 'package:makan_mana/models/event_log.dart';
import 'package:makan_mana/repositories/event_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _b5 = {EventType.cmsImpression, EventType.cmsCtaTapped};

/// The analytics boundary, recorded. Nothing is sent anywhere.
class _RecordingRepository extends EventRepository {
  _RecordingRepository() : super(firebaseReady: false);
  final types = <String>[];

  @override
  Future<void> log(EventLog event) async => types.add(event.eventType);

  int count(String type) => types.where((t) => t == type).length;
  Iterable<String> get b5 => types.where(_b5.contains);
}

Map<String, Object?> _editorial({String id = 'ed-1', Map? shop}) => {
      'contentId': id,
      'placement': 'home_top',
      'title': 'Pengumuman MakanMana',
      'subtitle': 'Kandungan editorial biasa',
      'body': '',
      'ctaLabel': 'Lihat',
      'ctaDestination': '/restaurant/cta-target',
      'priority': 1,
      'sponsorship': 'editorial',
      if (shop != null) 'shop': shop,
      if (shop != null) 'shopDestination': '/restaurant/${shop['canonicalPlaceId']}',
      if (shop != null) 'canonicalPlaceId': shop['canonicalPlaceId'],
    };

const _shop = {
  'canonicalPlaceId': 'PLC-B5',
  'name': 'Warung Ujian B5',
  'photoUrl': null,
  'address': 'Shah Alam',
  'rating': 4.2,
  'ratingCount': 10,
};

late SharedPreferences _prefs;

List<Override> _overrides(
  WidgetTester? t,
  _RecordingRepository repo, {
  required bool b5On,
}) =>
    [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      eventRepositoryProvider.overrideWithValue(repo),
      // The control scenario ONLY. Default scope = the real constant.
      if (b5On) b5AnalyticsEnabledProvider.overrideWithValue(true),
      if (t != null)
        cmsImpressionClockProvider.overrideWithValue(
            () => t.binding.clock.now().millisecondsSinceEpoch),
    ];

Future<GoRouter> _pumpRouted(
  WidgetTester t,
  _RecordingRepository repo,
  Widget banner, {
  required bool b5On,
}) async {
  t.view.devicePixelRatio = 2;
  t.view.physicalSize = const Size(360 * 2, 800 * 2);
  addTearDown(t.view.reset);
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, __) => Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 40, 20, 0),
            child: banner,
          ),
        ),
      ),
      GoRoute(
        path: '/restaurant/:id',
        builder: (_, s) =>
            Scaffold(body: Text('ROUTE restaurant ${s.pathParameters['id']}')),
      ),
    ],
  );
  await t.pumpWidget(ProviderScope(
    overrides: _overrides(t, repo, b5On: b5On),
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ms'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    ),
  ));
  await t.pump();
  return router;
}

/// Hold a fully visible banner on screen well past the one-second dwell.
Future<void> _dwell(WidgetTester t) async {
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _src(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

/// Source with `//` and `///` comment text removed, so a word in a comment can
/// neither satisfy nor break a structural assertion.
String _code(String path) => _src(path)
    .split('\n')
    .map((l) => l.replaceFirst(RegExp(r'\s*//.*$'), ''))
    .join('\n');

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('A. the switch', () {
    test('defaults to FALSE, and the provider reads the constant', () {
      expect(kB5AnalyticsEnabled, isFalse);
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(b5AnalyticsEnabledProvider), isFalse);
    });
  });

  group('B + E. editorial banner renders; no cms_impression', () {
    for (final on in [false, true]) {
      testWidgets(on ? 'CONTROL switch ON -> impression recorded'
          : 'switch OFF -> rendered, zero impressions', (t) async {
        final repo = _RecordingRepository();
        final item = CmsContent.fromMap(_editorial())!;
        await _pumpRouted(t, repo, CmsBannerList(items: [item]),
            b5On: on);
        await _dwell(t);

        expect(find.text('Pengumuman MakanMana'), findsOneWidget);
        expect(find.byType(CmsImpressionTracker), findsOneWidget);
        expect(repo.count(EventType.cmsImpression), on ? 1 : 0,
            reason: repo.types.join(','));
        if (!on) expect(repo.b5, isEmpty);
      });
    }
  });

  group('C + F. banner CTA still navigates; no cms_cta_tapped', () {
    for (final on in [false, true]) {
      testWidgets(on ? 'CONTROL switch ON -> cta event recorded'
          : 'switch OFF -> navigates, zero cta events', (t) async {
        final repo = _RecordingRepository();
        final item = CmsContent.fromMap(_editorial())!;
        await _pumpRouted(t, repo, CmsBannerCard(content: item), b5On: on);

        await t.tap(find.text('Lihat'));
        await t.pumpAndSettle();

        expect(find.text('ROUTE restaurant cta-target'), findsOneWidget,
            reason: 'the CTA must navigate whatever the switch says');
        expect(repo.count(EventType.cmsCtaTapped), on ? 1 : 0);
      });
    }
  });

  group('D + F. featured-shop CTA still opens the shop; no cms_cta_tapped', () {
    for (final on in [false, true]) {
      testWidgets(on ? 'CONTROL switch ON -> cta event recorded'
          : 'switch OFF -> shop opens, zero cta events', (t) async {
        final repo = _RecordingRepository();
        final item = CmsContent.fromMap(_editorial(shop: _shop))!;
        expect(item.isFeaturedShop, isTrue);
        await _pumpRouted(t, repo, CmsBannerCard(content: item), b5On: on);

        await t.tap(find.text('Warung Ujian B5').first);
        await t.pumpAndSettle();

        expect(find.text('ROUTE restaurant PLC-B5'), findsOneWidget,
            reason: 'opening a featured shop must not depend on B5');
        expect(repo.count(EventType.cmsCtaTapped), on ? 1 : 0);
      });
    }
  });

  group('G. ordinary events still reach the analytics boundary', () {
    test('app_open, home_view, mood_selected are recorded with B5 OFF', () {
      final repo = _RecordingRepository();
      final c = ProviderContainer(overrides: _overrides(null, repo, b5On: false));
      addTearDown(c.dispose);
      final logger = c.read(eventLoggerProvider);
      logger.logEvent(EventType.appOpen);
      logger.logEvent(EventType.homeView, sourceScreen: 'home');
      logger.logEvent(EventType.moodSelected, metadata: {'mood': 'lapar'});
      expect(repo.types,
          [EventType.appOpen, EventType.homeView, EventType.moodSelected]);
    });

    test('EventLogger itself does NOT filter by name (the guard is at B5 '
        'emitters only)', () {
      // Proves the patch did not become a blanket filter inside EventLogger.
      final repo = _RecordingRepository();
      final c = ProviderContainer(overrides: _overrides(null, repo, b5On: false));
      addTearDown(c.dispose);
      c.read(eventLoggerProvider).logEvent(EventType.promotionImpression);
      expect(repo.types, [EventType.promotionImpression]);
    });
  });

  group('H-L. release scope and disclosure unchanged', () {
    test('H/I/J: only explicit editorial survives the release boundary', () {
      final list = CmsContent.listFromMap([
        {..._editorial(id: 'paid'), 'sponsorship': 'paid'},
        {..._editorial(id: 'none')}..remove('sponsorship'),
        _editorial(id: 'ed'),
      ]);
      expect(list.map((c) => c.contentId), ['ed']);
      expect(kPaidPlacementsReleased, isFalse);
    });

    testWidgets('K: an empty CMS response draws nothing and throws nothing',
        (t) async {
      final repo = _RecordingRepository();
      await _pumpRouted(t, repo,
          CmsBannerList(items: CmsContent.listFromMap(const [])), b5On: false);
      expect(find.byKey(const Key('cms-banner-list')), findsNothing);
      expect(t.takeException(), isNull);
      expect(repo.b5, isEmpty);
    });

    testWidgets('L: the "Tajaan" disclosure is still implemented', (t) async {
      final repo = _RecordingRepository();
      final paid =
          CmsContent.fromMap({..._editorial(), 'sponsorship': 'paid'})!;
      await _pumpRouted(t, repo, CmsBannerCard(content: paid), b5On: false);
      expect(find.byKey(const Key('cms-sponsored-label')), findsOneWidget);
      expect(find.text('Tajaan'), findsOneWidget);
    });
  });

  // ── STRUCTURAL: no unguarded emission path can be added silently ─────────

  group('structural guard', () {
    final libFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.path.replaceAll('\\', '/'))
        .toList();

    // Every way source can name the two events.
    final emission = RegExp(
        r"EventType\.cmsImpression|EventType\.cmsCtaTapped|'cms_impression'|"
        r"'cms_cta_tapped'|" r'"cms_impression"|"cms_cta_tapped"');

    // The ONLY permitted emitters, and the function each one lives in.
    const allowed = {
      'lib/features/cms/cms_impression_tracker.dart': 'void _logImpression(',
      'lib/features/cms/cms_banner.dart': 'void _logCtaTapped(',
      'lib/features/cms/featured_shop_card.dart': 'void openFeaturedShop(',
    };

    test('the two events are named only by the three guarded emitters', () {
      final found = <String, int>{};
      for (final path in libFiles) {
        if (path.endsWith('lib/core/events/event_types.dart')) continue;
        final n = emission.allMatches(_code(path)).length;
        if (n > 0) found[path] = n;
      }
      expect(found, {for (final p in allowed.keys) p: 1},
          reason: 'a NEW cms_impression / cms_cta_tapped emitter was added. '
              'Guard it with b5AnalyticsEnabledProvider and add it here.');
    });

    test('each emission is preceded by the switch INSIDE its own function', () {
      for (final entry in allowed.entries) {
        final src = _code(entry.key);
        final header = src.indexOf(entry.value);
        expect(header, greaterThanOrEqualTo(0), reason: entry.key);
        final emit = src.indexOf(emission, header);
        final guard = src.indexOf('b5AnalyticsEnabledProvider', header);
        expect(guard, greaterThan(header), reason: entry.key);
        expect(guard, lessThan(emit),
            reason: '${entry.key}: the switch must be read before emitting');
        // No other function starts between the guard and the emission.
        final between = src.substring(guard, emit);
        expect(RegExp(r'\n(  )?(void|Future|Widget|static) ').hasMatch(between),
            isFalse,
            reason: '${entry.key}: guard and emission are in different functions');
      }
    });

    test('navigation is never inside the guard (CTA and shop keep working)',
        () {
      final shop = _code('lib/features/cms/featured_shop_card.dart');
      final fn = shop.substring(shop.indexOf('void openFeaturedShop('));
      final guardStart = fn.indexOf('if (ref.read(b5AnalyticsEnabledProvider))');
      final push = fn.indexOf('context.push(shop.destination');
      expect(guardStart, greaterThanOrEqualTo(0));
      expect(push, greaterThan(guardStart));
      // The push is reached after the guard's block closes, not inside it.
      final block = fn.substring(guardStart, push);
      expect('{'.allMatches(block).length, '}'.allMatches(block).length,
          reason: 'context.push must sit outside the B5 block');
      expect(fn.substring(0, push).contains('return;\n  }\n  if (ref.read'),
          isFalse);

      final banner = _code('lib/features/cms/cms_banner.dart');
      final log = banner.substring(banner.indexOf('void _logCtaTapped('),
          banner.indexOf('Future<void> _open('));
      expect(log.contains('context.'), isFalse,
          reason: '_logCtaTapped must only log; _open does the navigating');
      expect(log.contains('launchUrl'), isFalse);
    });

    test('exactly one definition, a plain constant, never overridden in lib/',
        () {
      final defs = libFiles
          .where((p) => _src(p).contains('const bool kB5AnalyticsEnabled'))
          .toList();
      expect(defs, ['lib/core/events/b5_analytics.dart']);
      final def = _code(defs.single);
      expect(def.contains('const bool kB5AnalyticsEnabled = false;'), isTrue);
      expect(def.contains('fromEnvironment'), isFalse);
      for (final p in libFiles) {
        expect(_code(p).contains('b5AnalyticsEnabledProvider.override'), isFalse,
            reason: '$p overrides the B5 switch in production code');
      }
    });

    test('EventRepository is the only FirebaseAnalytics caller in lib/', () {
      final callers = libFiles
          .where((p) => _src(p).contains('FirebaseAnalytics.instance'))
          .toList();
      expect(callers, ['lib/repositories/event_repository.dart']);
    });
  });
}
