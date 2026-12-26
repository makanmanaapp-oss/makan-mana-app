import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/localization/own_data_strings.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/explore/explore_screen.dart';
import 'package:makan_mana/features/explore/own_data/own_data_explore_entry.dart';
import 'package:makan_mana/features/explore/own_data/own_data_explore_screen.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_view.dart';
import 'package:makan_mana/features/shop_hours/shop_hours_panel.dart';
import 'own_data_fixtures.dart';

const mapSettings = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);
final testUid = StateProvider<String>((ref) => 'fixture-account');

class MapProbe {
  OwnDataMapView? view;
  int created = 0;
}

class FakeMap extends StatefulWidget {
  const FakeMap({super.key, required this.probe, required this.view});
  final MapProbe probe;
  final OwnDataMapView view;
  @override
  State<FakeMap> createState() => _FakeMapState();
}

class _FakeMapState extends State<FakeMap> {
  @override
  void initState() {
    super.initState();
    widget.probe.created++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.view.onStatus(ready: true, failed: false);
      widget.view.onViewport(ownBounds);
    });
  }

  @override
  Widget build(BuildContext context) {
    widget.probe.view = widget.view;
    return const ColoredBox(color: Color(0xffeeeeee));
  }
}

Future<ProviderContainer> mount(
  WidgetTester t,
  FakeOwnDataRepository repo,
  MapProbe probe, {
  OwnDataSettings settings = mapSettings,
  Locale locale = const Locale('en'),
  double scale = 1,
  OwnDataLocationReader? locate,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      firebaseReadyProvider.overrideWithValue(false),
      sharedPreferencesProvider.overrideWithValue(prefs),
      currentUidProvider.overrideWith((ref) => ref.watch(testUid)),
      ownDataSettingsProvider.overrideWithValue(settings),
      ownDataRepositoryProvider.overrideWithValue(repo),
      shopHoursProvider.overrideWith((ref, placeId) async => null),
      ownDataMapBuilderProvider.overrideWithValue(
        (context, view) => FakeMap(probe: probe, view: view),
      ),
      ownDataLocationReaderProvider.overrideWithValue(
        locate ?? () async => null,
      ),
    ],
  );
  addTearDown(() async {
    await t.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: MediaQuery(
          data: MediaQueryData(
            size: t.view.physicalSize / t.view.devicePixelRatio,
            textScaler: TextScaler.linear(scale),
          ),
          child: const Scaffold(body: OwnDataExploreEntry()),
        ),
      ),
    ),
  );
  await t.pump();
  await t.pump();
  return container;
}

void main() {
  test('map strings exist for all four languages without fallback', () {
    for (final map in [
      OwnDataStrings.en,
      OwnDataStrings.zh,
      OwnDataStrings.ta,
    ]) {
      expect(map.keys.toSet(), OwnDataStrings.ms.keys.toSet());
    }
    for (final locale in AppLocalizations.supportedLocales) {
      final l = AppLocalizations(locale);
      for (final key in OwnDataStrings.ms.keys) {
        expect(l.t(key), isNot(key));
        expect(l.t(key), isNotEmpty);
      }
    }
  });
  testWidgets('flag off preserves legacy Explore and creates no own-data map', (
    t,
  ) async {
    final r = FakeOwnDataRepository(), p = MapProbe();
    await mount(
      t,
      r,
      p,
      settings: const OwnDataSettings(
        enabled: false,
        origin: '',
        publishableKey: '',
      ),
    );
    expect(find.byType(ExploreScreen), findsOneWidget);
    expect(find.byType(OwnDataExploreScreen), findsNothing);
    expect(p.created, 0);
    expect(r.calls, isEmpty);
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
  });
  testWidgets(
    'invalid enabled configuration fails closed with no legacy fallback',
    (t) async {
      final r = FakeOwnDataRepository(), p = MapProbe();
      await mount(
        t,
        r,
        p,
        settings: const OwnDataSettings(
          enabled: true,
          origin: '',
          publishableKey: '',
        ),
      );
      expect(find.text('The map is unavailable.'), findsOneWidget);
      expect(find.byType(ExploreScreen), findsNothing);
      expect(p.created, 0);
      expect(r.calls, isEmpty);
    },
  );
  testWidgets(
    'pan makes no query; explicit search shows only own rows and fresh detail',
    (t) async {
      final r = FakeOwnDataRepository()
        ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
      final p = MapProbe();
      await mount(t, r, p);
      expect(r.calls, isEmpty);
      expect(r.detailCalls, isEmpty);
      p.view!.onViewport(const OwnDataBounds(3.1, 3.25, 101.6, 101.7));
      await t.pump();
      expect(r.calls, isEmpty);
      await t.ensureVisible(find.byKey(const Key('own-data-search')));
      await t.tap(find.byKey(const Key('own-data-search')));
      await t.pumpAndSettle();
      expect(r.calls.length, 1);
      expect(find.text('Synthetic Cafe PLC-A'), findsOneWidget);
      expect(p.view!.places.single.canonicalId, 'PLC-A');
      await t.ensureVisible(find.byKey(const ValueKey('own-place-PLC-A')));
      await t.tap(find.byKey(const ValueKey('own-place-PLC-A')));
      await t.pumpAndSettle();
      expect(r.detailCalls, ['PLC-A']);
      expect(p.view!.selectedId, 'PLC-A');
      expect(find.text('Opening hours are not available yet.'), findsOneWidget);
      expect(find.textContaining('4.5'), findsNothing);
    },
  );
  testWidgets(
    'network failure is honest and never falls back to legacy places',
    (t) async {
      final r = FakeOwnDataRepository()
        ..onArea = (_, __, ___) async =>
            throw const OwnDataException(OwnDataProblem.unavailable);
      final p = MapProbe();
      await mount(t, r, p);
      await t.ensureVisible(find.byKey(const Key('own-data-search')));
      await t.tap(find.byKey(const Key('own-data-search')));
      await t.pumpAndSettle();
      expect(
        find.text('Place information could not be loaded.'),
        findsOneWidget,
      );
      expect(p.view!.places, isEmpty);
      expect(find.byType(ExploreScreen), findsNothing);
    },
  );
  testWidgets(
    'editing search and halal filter waits for explicit area search',
    (t) async {
      final repo = FakeOwnDataRepository(), probe = MapProbe();
      await mount(t, repo, probe);
      final term = find.byKey(const Key('own-data-term'));
      final halal = find.byKey(const Key('own-data-halal-filter'));
      final search = find.byKey(const Key('own-data-search'));
      await t.ensureVisible(term);
      await t.enterText(term, 'Bangi');
      await t.pump();
      await t.ensureVisible(halal);
      await t.tap(halal);
      await t.pump();
      expect(repo.calls, isEmpty);
      await t.ensureVisible(search);
      await t.tap(search);
      await t.pumpAndSettle();
      expect(
        repo.filtersUsed.single,
        const OwnDataAreaFilters(term: 'Bangi', verifiedHalal: true),
      );
      expect(find.text('No places match this search.'), findsOneWidget);
    },
  );
  testWidgets('withdrawn detail removes pin instead of showing cached place', (
    t,
  ) async {
    final r = FakeOwnDataRepository();
    r.onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
    r.onDetail = (_) async => null;
    final p = MapProbe();
    await mount(t, r, p);
    await t.ensureVisible(find.byKey(const Key('own-data-search')));
    await t.tap(find.byKey(const Key('own-data-search')));
    await t.pumpAndSettle();
    p.view!.onSelect(['PLC-A']);
    await t.pumpAndSettle();
    expect(find.text('This place is no longer available.'), findsOneWidget);
    expect(p.view!.places, isEmpty);
  });
  testWidgets(
    'account change clears results and ignores late old-account detail',
    (t) async {
      final d = Completer<OwnDataPlace?>();
      final r = FakeOwnDataRepository();
      r.onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
      r.onDetail = (_) => d.future;
      final p = MapProbe();
      final container = await mount(t, r, p);
      await t.ensureVisible(find.byKey(const Key('own-data-search')));
      await t.tap(find.byKey(const Key('own-data-search')));
      await t.pumpAndSettle();
      p.view!.onSelect(['PLC-A']);
      await t.pump();
      container.read(testUid.notifier).state = 'other-account';
      await t.pump();
      await t.pump();
      d.complete(ownPlace());
      await t.pumpAndSettle();
      expect(container.read(ownDataMapControllerProvider).detail, isNull);
      expect(container.read(ownDataMapControllerProvider).places, isEmpty);
      expect(find.text('Synthetic Cafe PLC-A'), findsNothing);
    },
  );
  testWidgets('map style failure has explicit retry without data fallback', (
    t,
  ) async {
    final r = FakeOwnDataRepository(), p = MapProbe();
    await mount(t, r, p);
    p.view!.onStatus(ready: false, failed: true);
    await t.pump();
    expect(find.text('The map is unavailable.'), findsOneWidget);
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(p.created, 2);
    expect(r.calls, isEmpty);
  });
  testWidgets('map failure before viewport still permits explicit list search',
      (t) async {
    final repo = FakeOwnDataRepository(), probe = MapProbe();
    final container = await mount(t, repo, probe);
    container.read(ownDataMapControllerProvider.notifier).clearSession();
    probe.view!.onStatus(ready: false, failed: true);
    await t.pump();
    expect(repo.calls, isEmpty);
    final search = find.byKey(const Key('own-data-search'));
    await t.ensureVisible(search);
    expect(find.text('Search Kuala Lumpur'), findsOneWidget);
    await t.tap(search);
    await t.pumpAndSettle();
    expect(repo.calls.single.$1, ownDataDefaultArea);
    expect(find.text('List mode. Search for places in the selected area.'),
        findsOneWidget);
  });
  testWidgets('short viewport and large Tamil text remain scrollable', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 300);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await mount(
      t,
      FakeOwnDataRepository(),
      MapProbe(),
      locale: const Locale('ta'),
      scale: 1.8,
    );
    await t.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'GPS is opt-in and repeated requests can recenter at the same point',
    (t) async {
      var reads = 0;
      final r = FakeOwnDataRepository(), p = MapProbe();
      await mount(
        t,
        r,
        p,
        locate: () async {
          reads++;
          return (latitude: 3.14, longitude: 101.69);
        },
      );
      expect(reads, 0);
      expect(r.calls, isEmpty);
      await t.tap(find.byKey(const Key('own-data-locate')));
      await t.pumpAndSettle();
      expect(reads, 1);
      final revision = p.view!.focus!.revision;
      expect(p.view!.focus!.latitude, 3.14);
      await t.tap(find.byKey(const Key('own-data-locate')));
      await t.pumpAndSettle();
      expect(reads, 2);
      expect(p.view!.focus!.revision, greaterThan(revision));
      expect(r.calls, isEmpty);
    },
  );
  testWidgets(
    'account change cancels GPS timer and ignores late old-account coordinates',
    (t) async {
      final pending = Completer<({double latitude, double longitude})?>();
      final p = MapProbe();
      final c = await mount(
        t,
        FakeOwnDataRepository(),
        p,
        locate: () => pending.future,
      );
      await t.tap(find.byKey(const Key('own-data-locate')));
      await t.pump();
      c.read(testUid.notifier).state = 'new-account';
      await t.pump();
      await t.pump();
      pending.complete((latitude: 3.14, longitude: 101.69));
      await t.pumpAndSettle();
      expect(p.view!.focus, isNull);
      expect(t.takeException(), isNull);
    },
  );
}
