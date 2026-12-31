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
import 'package:makan_mana/features/explore/own_data/own_data_map_controller.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_view.dart';
import 'package:makan_mana/features/saved_places/save_outlet_button.dart';
import 'package:makan_mana/features/shop_hours/shop_hours_panel.dart';
import 'package:makan_mana/features/vouches/place_vouch_panel.dart';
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

  /// Peta yang tidak pernah memberi kawasan: enjinnya gagal dibuka.
  bool answers = true;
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
      if (!mounted || !widget.probe.answers) return;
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
  OwnDataLocationWatcher? walk,
  Future<void> Function()? openSettings,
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
      ownDataLocationWatcherProvider.overrideWithValue(
        walk ?? () => const Stream.empty(),
      ),
      if (openSettings != null)
        ownDataLocationSettingsProvider.overrideWithValue(openSettings),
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

/// Tarik panel ke atas dan skrol sehingga kad kedai itu kelihatan.
Future<void> showOwnPlace(WidgetTester t, String id) async {
  final card = find.byKey(ValueKey('own-place-$id'));
  await t.scrollUntilVisible(
    card,
    400,
    scrollable: find
        .descendant(
          of: find.byKey(const PageStorageKey('own-data-list')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await t.pumpAndSettle();
}

String count(WidgetTester t) =>
    t.widget<Text>(find.byKey(const Key('own-data-count'))).data!;

Finder chip(String key) => find.byKey(Key(key));

const me = (latitude: 3.14, longitude: 101.69);
const other = OwnDataBounds(3.3, 3.4, 101.6, 101.7);

OwnDataPlace placeAt(String id, double lat, double lng) =>
    OwnDataPlace.fromJson({...ownRow(id), 'latitude': lat, 'longitude': lng});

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
  testWidgets('opening the map finds me, counts the shops and stays live', (
    t,
  ) async {
    var reads = 0;
    final r = FakeOwnDataRepository()
      ..onArea = (b, _, __) async => OwnDataPage([
            for (var i = 0; i < (b == ownBounds ? 1430 : 7); i++)
              ownPlace('PLC-$i'),
          ], null);
    final p = MapProbe();
    await mount(t, r, p, locate: () async {
      reads++;
      return me;
    });
    await t.pumpAndSettle();
    expect(reads, 1, reason: 'lokasi dikesan tanpa menekan apa-apa');
    expect(p.view!.me, me);
    expect(p.view!.focus!.latitude, me.latitude);
    expect(p.view!.focus!.longitude, me.longitude);
    expect(count(t), '1,430 places here');
    expect(
      p.view!.marks.fold(0, (sum, m) => sum + m.count),
      1430,
      reason: 'semua kedai ada pada peta',
    );
    expect(find.text('Showing 30 of 1,430'), findsOneWidget);
    expect(find.text('Nearest to you'), findsOneWidget);

    p.view!.onViewport(other);
    await t.pump();
    expect(count(t), '1,430 places here', reason: 'sementara dikira');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await t.pumpAndSettle();
    expect(count(t), '7 places here');
    expect(p.view!.marks, hasLength(7));
    expect(find.text('Places in this area'), findsOneWidget);
    expect(r.calls.last.$1, other);
    expect(find.byKey(const Key('own-data-search')), findsNothing);
  });

  testWidgets('the shop card opens fresh details', (t) async {
    final r = FakeOwnDataRepository()
      ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
    final p = MapProbe();
    await mount(t, r, p);
    await showOwnPlace(t, 'PLC-A');
    expect(r.detailCalls, isEmpty);
    await t.tap(find.byKey(const ValueKey('own-place-PLC-A')));
    await t.pumpAndSettle();
    expect(r.detailCalls, ['PLC-A']);
    expect(p.view!.selectedId, 'PLC-A');
    expect(find.text('Opening hours are not available yet.'), findsOneWidget);
    expect(find.text('Halal status not verified'), findsOneWidget);
    expect(find.byIcon(Icons.verified_outlined), findsNothing);
    expect(find.textContaining('4.5'), findsNothing);
  });

  testWidgets('a lost connection says so, keeps the pins and can be retried', (
    t,
  ) async {
    final r = FakeOwnDataRepository()
      ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
    final p = MapProbe();
    await mount(t, r, p);
    await t.pumpAndSettle();
    r.onArea = (_, __, ___) async =>
        throw const OwnDataException(OwnDataProblem.unavailable);
    p.view!.onViewport(other);
    await t.pumpAndSettle(const Duration(milliseconds: 500));
    expect(count(t), 'Could not load. Try again');
    expect(find.text('Place information could not be loaded.'), findsOneWidget);
    expect(find.textContaining('places here'), findsNothing);
    expect(p.view!.marks, hasLength(1));
    expect(find.byType(ExploreScreen), findsNothing);
    r.onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
    await t.tap(find.byKey(const Key('own-data-pill')));
    await t.pumpAndSettle();
    expect(count(t), '1 places here');
  });

  testWidgets('typing searches by itself after a pause; a chip at once', (
    t,
  ) async {
    final repo = FakeOwnDataRepository();
    await mount(t, repo, MapProbe());
    await t.pumpAndSettle();
    final field = find.byKey(const Key('own-data-term'));
    await t.enterText(field, 'Ban');
    await t.pump(const Duration(milliseconds: 200));
    await t.enterText(field, 'Bangi');
    await t.pump(const Duration(milliseconds: 200));
    expect(repo.calls, hasLength(1), reason: 'setiap huruf tidak mencari');
    await t.pumpAndSettle(const Duration(milliseconds: 500));
    expect(repo.calls, hasLength(2));
    expect(repo.filtersUsed.last, const OwnDataAreaFilters(term: 'Bangi'));
    final halal = chip('own-data-halal-filter');
    await t.ensureVisible(halal);
    await t.pumpAndSettle();
    await t.tap(halal);
    await t.pumpAndSettle();
    expect(repo.calls, hasLength(3));
    expect(
      repo.filtersUsed.last,
      const OwnDataAreaFilters(term: 'Bangi', verifiedHalal: true),
    );
    expect(find.text('No places match this search.'), findsOneWidget);
    expect(count(t), '0 places here');
  });

  testWidgets('nothing found: one tap looks further out', (t) async {
    final repo = FakeOwnDataRepository(), p = MapProbe();
    await mount(t, repo, p);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('own-data-wider')));
    await t.pumpAndSettle();
    final to = p.view!.focus!;
    expect(to.latitude, closeTo(3.15, .001));
    expect(to.longitude, closeTo(101.65, .001));
    // Lebar skrin ujian 800 px untuk 0.1 darjah ialah zum 12.46.
    expect(to.zoom, closeTo(10.46, .02));
  });

  testWidgets('halal is always there; price waits for a reviewed shop', (
    t,
  ) async {
    final repo = FakeOwnDataRepository()..hasReviewed = false;
    final p = MapProbe();
    await mount(t, repo, p);
    await t.pumpAndSettle();
    expect(chip('own-data-night-filter'), findsOneWidget);
    expect(chip('own-data-halal-filter'), findsOneWidget);
    expect(chip('own-data-price-budget'), findsNothing);
    repo.hasReviewed = true;
    p.view!.onViewport(other);
    await t.pumpAndSettle();
    expect(chip('own-data-halal-filter'), findsOneWidget);
    expect(chip('own-data-price-budget'), findsOneWidget);
  });

  testWidgets('a food picture filters by that type; a second tap removes it', (
    t,
  ) async {
    final repo = FakeOwnDataRepository();
    await mount(t, repo, MapProbe());
    await t.pumpAndSettle();
    final mamak = find.byKey(const ValueKey('own-data-type-Mamak'));
    await t.tap(mamak);
    await t.pumpAndSettle();
    expect(repo.filtersUsed.last, const OwnDataAreaFilters(term: 'Mamak'));
    expect(find.widgetWithText(TextField, 'Mamak'), findsOneWidget);
    await t.tap(mamak);
    await t.pumpAndSettle();
    expect(repo.filtersUsed.last, const OwnDataAreaFilters());
    await t.tap(mamak);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('own-data-term-clear')));
    await t.pumpAndSettle();
    expect(repo.filtersUsed.last, const OwnDataAreaFilters());
    expect(repo.calls.length, 5);
  });

  testWidgets('the list loads the rest while scrolling', (t) async {
    final repo = FakeOwnDataRepository()
      ..onArea = (_, __, ___) async =>
          OwnDataPage([for (var i = 0; i < 70; i++) ownPlace('PLC-$i')], null);
    await mount(t, repo, MapProbe());
    await t.pumpAndSettle();
    expect(repo.offsets, [0]);
    await showOwnPlace(t, 'PLC-69');
    expect(repo.offsets, [0, 30, 60]);
    expect(t.takeException(), isNull);
  });

  testWidgets('a withdrawn shop leaves the map instead of showing a copy', (
    t,
  ) async {
    final r = FakeOwnDataRepository()
      ..onArea = ((_, __, ___) async => OwnDataPage([ownPlace()], null))
      ..onDetail = (_) async => null;
    final p = MapProbe();
    await mount(t, r, p);
    await t.pumpAndSettle();
    p.view!.onSelect(['PLC-A']);
    await t.pumpAndSettle();
    expect(find.text('This place is no longer available.'), findsOneWidget);
    expect(p.view!.marks, isEmpty);
    expect(count(t), '0 places here');
  });

  testWidgets('several shops at one point: choose first', (t) async {
    final r = FakeOwnDataRepository()
      ..onArea = (_, __, ___) async =>
          OwnDataPage([for (var i = 0; i < 40; i++) ownPlace('PLC-$i')], null);
    final p = MapProbe();
    await mount(t, r, p);
    await t.pumpAndSettle();
    // PLC-39 belum dimuatkan ke dalam senarai, tetapi ada pada peta.
    p.view!.onSelect(['PLC-39', 'PLC-1']);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-data-choose')), findsOneWidget);
    expect(r.detailCalls, isEmpty);
    await t.tap(find.byKey(const ValueKey('own-choose-PLC-39')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-data-choose')), findsNothing);
    expect(r.detailCalls, ['PLC-39']);
    expect(find.byKey(const Key('own-place-navigate')), findsOneWidget);
  });

  testWidgets('open data is marked not verified, without votes', (t) async {
    final r = FakeOwnDataRepository()
      ..onArea =
          ((_, __, ___) async => OwnDataPage([ownPlace(), ownSource()], null))
      ..onDetail = (id) async => id == 'PLC-A' ? ownPlace(id) : ownSource(id);
    final p = MapProbe();
    await mount(t, r, p);
    await t.pumpAndSettle();
    expect(p.view!.marks.map((m) => m.reviewed), [true, false]);
    expect(find.text('Not verified', skipOffstage: false), findsOneWidget);
    p.view!.onSelect(['src-A']);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-place-unverified')), findsOneWidget);
    expect(find.byKey(const Key('shop-data-credit')), findsOneWidget);
    expect(find.byType(PlaceVouchPanel), findsNothing);
    expect(find.byType(SaveOutletButton), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    p.view!.onSelect(['PLC-A']);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-place-unverified')), findsNothing);
    expect(find.byKey(const Key('shop-data-credit')), findsNothing);
    expect(find.byType(PlaceVouchPanel), findsOneWidget);
  });

  testWidgets('directions offer Waze and the phone map', (t) async {
    final r = FakeOwnDataRepository()
      ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
    await mount(t, r, MapProbe());
    await showOwnPlace(t, 'PLC-A');
    await t.tap(find.byKey(const ValueKey('own-place-go-PLC-A')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('navigate-waze')), findsOneWidget);
    expect(find.byKey(const Key('navigate-phone-map')), findsOneWidget);
  });

  testWidgets('distance is from me, and only once my position is known', (
    t,
  ) async {
    final at = Completer<OwnDataPoint?>();
    final r = FakeOwnDataRepository()
      ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
    await mount(t, r, MapProbe(), locate: () => at.future);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining(' km'), findsNothing);
    at.complete((latitude: 3.15, longitude: 101.69));
    await t.pumpAndSettle();
    await showOwnPlace(t, 'PLC-A');
    expect(find.textContaining('1.1 km'), findsOneWidget);
  });

  testWidgets(
    'account change clears results and ignores late old-account answers',
    (t) async {
      final d = Completer<OwnDataPlace?>(), gps = Completer<OwnDataPoint?>();
      var reads = 0;
      final r = FakeOwnDataRepository()
        ..onArea = ((_, __, ___) async => OwnDataPage([ownPlace()], null))
        ..onDetail = (_) => d.future;
      final p = MapProbe();
      final container = await mount(t, r, p,
          locate: () => reads++ == 0 ? gps.future : Future.value());
      await t.pump(const Duration(seconds: 1));
      p.view!.onSelect(['PLC-A']);
      await t.pump();
      r.onArea = (_, __, ___) async => OwnDataPage(const [], null);
      container.read(testUid.notifier).state = 'other-account';
      await t.pump();
      await t.pump();
      d.complete(ownPlace());
      gps.complete(me);
      await t.pumpAndSettle();
      final s = container.read(ownDataMapControllerProvider);
      expect(s.detail, isNull);
      expect(s.places, isEmpty);
      expect(s.me, isNull);
      expect(p.view!.focus, isNull);
      expect(find.text('Synthetic Cafe PLC-A'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  group('when the map itself cannot open', () {
    testWidgets('retry builds a new map that loads its own area', (t) async {
      final r = FakeOwnDataRepository(), p = MapProbe();
      await mount(t, r, p);
      p.view!.onStatus(ready: false, failed: true);
      await t.pump();
      expect(find.text('The map is unavailable.'), findsOneWidget);
      await t.tap(find.text('Try again'));
      await t.pumpAndSettle();
      expect(p.created, 2);
      expect(find.text('The map is unavailable.'), findsNothing);
    });

    testWidgets('the list still works, around me or Kuala Lumpur', (t) async {
      for (final at in [null, me]) {
        final repo = FakeOwnDataRepository()
          ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
        final p = MapProbe()..answers = false;
        await mount(t, repo, p, locate: () async => at);
        await t.pump(const Duration(seconds: 1));
        expect(repo.calls, isEmpty);
        p.view!.onStatus(ready: false, failed: true);
        await t.pumpAndSettle();
        final b = repo.calls.last.$1;
        expect((b.north + b.south) / 2,
            closeTo(at?.latitude ?? ownDataDefaultLatitude, .001));
        expect((b.east + b.west) / 2,
            closeTo(at?.longitude ?? ownDataDefaultLongitude, .001));
        expect(count(t), '1 places here');
        await showOwnPlace(t, 'PLC-A');
        await t.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  group('my position', () {
    late StreamController<OwnDataPoint> walk;
    late FakeOwnDataRepository r;
    late MapProbe p;
    setUp(() {
      walk = StreamController.broadcast();
      r = FakeOwnDataRepository()
        ..onArea = (_, __, ___) async => OwnDataPage([
              for (var i = 0; i < 20; i++) ownPlace('PLC-$i'),
            ], null);
      p = MapProbe();
    });
    tearDown(() => walk.close());
    Future<ProviderContainer> open(
      WidgetTester t, {
      OwnDataLocationReader? locate,
      Future<void> Function()? openSettings,
    }) async {
      final c = await mount(t, r, p,
          locate: locate ?? () async => me,
          walk: () => walk.stream,
          openSettings: openSettings);
      await t.pumpAndSettle();
      return c;
    }

    Future<void> go(WidgetTester t, OwnDataPoint at) async {
      walk.add(at);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }

    const near = (latitude: 3.1402, longitude: 101.69); // 22 m
    const far = (latitude: 3.142, longitude: 101.69); // 222 m
    const further = (latitude: 3.144, longitude: 101.69);

    testWidgets('the map walks with me and keeps my zoom', (t) async {
      await open(t);
      final first = p.view!.focus!;
      await go(t, near);
      expect(p.view!.me, near);
      expect(p.view!.focus!.revision, first.revision, reason: '22 m sahaja');
      await go(t, far);
      expect(p.view!.me, far);
      expect(p.view!.focus!.revision, greaterThan(first.revision));
      expect(p.view!.focus!.latitude, far.latitude);
      expect(p.view!.focus!.zoom, isNull);
      expect(r.near.last, far, reason: 'senarai disusun semula');
    });

    testWidgets('a finger on the map stops it; the button resumes', (t) async {
      await open(t);
      await t.dragFrom(const Offset(400, 200), const Offset(-60, 30));
      await t.pumpAndSettle();
      final stopped = p.view!.focus!.revision;
      await go(t, far);
      expect(p.view!.me, far, reason: 'titik biru tetap ikut');
      expect(p.view!.focus!.revision, stopped);
      await t.tap(find.byKey(const Key('own-data-locate')));
      await t.pump();
      expect(p.view!.focus!.latitude, far.latitude, reason: 'serta-merta');
      expect(p.view!.focus!.zoom, isNotNull);
      await go(t, further);
      expect(p.view!.focus!.latitude, further.latitude);
    });

    testWidgets('a slow GPS never pulls back a map I already moved', (t) async {
      final slow = Completer<OwnDataPoint?>();
      await mount(t, r, p, locate: () => slow.future, walk: () => walk.stream);
      await t.pump(const Duration(seconds: 1));
      await t.dragFrom(const Offset(400, 200), const Offset(-60, 30));
      await t.pump(const Duration(seconds: 25));
      slow.complete(me);
      await t.pumpAndSettle();
      expect(p.view!.me, me);
      expect(p.view!.focus, isNull);
    });

    testWidgets('the list does not jump while I read it', (t) async {
      await open(t);
      await t.drag(find.text('Nearest to you'), const Offset(0, -400));
      await t.pumpAndSettle();
      final calls = r.calls.length;
      await go(t, far);
      expect(r.calls, hasLength(calls));
      await t.drag(find.text('Nearest to you'), const Offset(0, 500));
      await t.pumpAndSettle();
      expect(p.view!.me, far);
      expect(r.near.last, far);
    });

    testWidgets('GPS is read only while the app is on screen', (t) async {
      await open(t);
      expect(walk.hasListener, isTrue);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      expect(walk.hasListener, isTrue, reason: 'dialog sistem, masih nampak');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      expect(walk.hasListener, isFalse);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(walk.hasListener, isTrue);
      await go(t, far);
      expect(p.view!.me, far);
    });

    testWidgets('a weak signal is not the end of following', (t) async {
      await open(t);
      walk.addError('tunnel');
      await t.pump();
      await go(t, far);
      expect(p.view!.me, far);
      expect(p.view!.focus!.latitude, far.latitude);
    });

    testWidgets('refused: shops still show, asked once, settings offered', (
      t,
    ) async {
      var reads = 0, opened = 0;
      await open(t,
          locate: () async {
            reads++;
            return null;
          },
          openSettings: () async => opened++);
      expect(count(t), '20 places here');
      expect(p.view!.me, isNull);
      await t.tap(find.byKey(const Key('own-data-location-settings')));
      expect(opened, 1);
      for (final s in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pumpAndSettle();
      expect(reads, 1, reason: 'tidak bertanya berulang kali');
      // Dibenarkan dalam tetapan: aliran mula memberi kedudukan.
      await go(t, me);
      await t.pumpAndSettle();
      expect(p.view!.focus!.latitude, me.latitude);
      expect(find.byKey(const Key('own-data-location-settings')), findsNothing);
    });
  });

  testWidgets('picking a town moves the map there and stops following', (
    t,
  ) async {
    final repo = FakeOwnDataRepository(), p = MapProbe();
    final walk = StreamController<OwnDataPoint>.broadcast();
    addTearDown(walk.close);
    await mount(t, repo, p, locate: () async => me, walk: () => walk.stream);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('own-data-area-all')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('own-area-search')), 'setia alam');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('own-area-found-Setia Alam')));
    await t.pumpAndSettle();
    expect(p.view!.focus!.latitude, closeTo(3.109, .001));
    final there = p.view!.focus!.revision;
    walk.add((latitude: 3.2, longitude: 101.69));
    await t.pumpAndSettle();
    expect(p.view!.focus!.revision, there);
  });

  testWidgets('the counted area follows the sheet, not the keyboard', (
    t,
  ) async {
    final p = MapProbe();
    await mount(t, FakeOwnDataRepository(), p);
    await t.pumpAndSettle();
    final half = p.view!.covered;
    expect(half.top, greaterThan(100));
    expect(half.bottom, closeTo(600 * .4, 1));
    await t.drag(find.text('Places in this area'), const Offset(0, 300));
    await t.pumpAndSettle();
    expect(p.view!.covered.bottom, lessThan(half.bottom - 40));
    await t.drag(find.text('Places in this area'), const Offset(0, -600));
    await t.pumpAndSettle();
    expect(p.view!.covered.bottom, closeTo(half.bottom, 1),
        reason: 'panel penuh tidak mengubah kawasan yang dikira');
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('fits a small phone with large text: $locale', (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = FakeOwnDataRepository()
        ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
      await mount(t, repo, MapProbe(), locale: locale, scale: 1.8);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('own-data-map-credit')), findsOneWidget);
      await showOwnPlace(t, 'PLC-A');
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('a very short window stays usable', (t) async {
    t.view.physicalSize = const Size(640, 300);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final repo = FakeOwnDataRepository()
      ..onArea = (_, __, ___) async => OwnDataPage([ownPlace()], null);
    await mount(t, repo, MapProbe(), locale: const Locale('ta'), scale: 1.8);
    await showOwnPlace(t, 'PLC-A');
    expect(t.takeException(), isNull);
  });
}
