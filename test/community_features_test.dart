// Simpanan (Nak cuba / Pernah pergi, penapis platform, menu Kongsi), syor
// kedai dan panduan simpan.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/localization/community_strings.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/saved_places/saved_places.dart';
import 'package:makan_mana/core/saved_places/visited_places.dart';
import 'package:makan_mana/core/vouches/place_vouch.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/saved_places/save_guide_screen.dart';
import 'package:makan_mana/features/saved_places/saved_places_providers.dart';
import 'package:makan_mana/features/saved_places/saved_places_screen.dart';
import 'package:makan_mana/features/saved_places/share_intake.dart';
import 'package:makan_mana/features/vouches/place_vouch_panel.dart';

import 'saved_places_screen_test.dart' show FakeSavedPlacesStore;
import 'own_data_fixtures.dart';

class _Visited implements VisitedPlacesStore {
  final ids = <String>{};
  final _changes = StreamController<void>.broadcast();
  @override
  Stream<Set<String>> visited(String uid) async* {
    yield {...ids};
    yield* _changes.stream.map((_) => {...ids});
  }

  @override
  Future<void> setVisited(String uid, SavedOutlet o, bool visited) async {
    visited ? ids.add(o.canonicalId) : ids.remove(o.canonicalId);
    _changes.add(null);
  }
}

class _Vouches implements PlaceVouchRepository {
  VouchSnapshot now = (mine: null, stats: const VouchStats(up: 2, down: 1));
  bool fail = false;
  final sent = <PlaceVouch?>[];
  @override
  Future<VouchSnapshot> read(String uid, String id) async => now;
  @override
  Future<VouchSnapshot> set(String uid, String id, PlaceVouch? vouch) async {
    if (fail) throw StateError('offline');
    sent.add(vouch);
    final base = vouch?.recommend == true ? 3 : 2;
    return now = (
      mine: vouch,
      stats: VouchStats(up: base, down: vouch?.recommend == false ? 2 : 1)
    );
  }
}

Future<ProviderContainer> _mount(
  WidgetTester t,
  Widget home, {
  FakeSavedPlacesStore? saved,
  _Visited? visited,
  _Vouches? vouches,
  bool ownData = true,
  Locale locale = const Locale('en'),
}) async {
  final c = ProviderContainer(overrides: [
    firebaseReadyProvider.overrideWithValue(false),
    currentUidProvider.overrideWithValue('account-a'),
    savedPlacesStoreProvider.overrideWithValue(saved ?? FakeSavedPlacesStore()),
    visitedPlacesStoreProvider.overrideWithValue(visited),
    placeVouchRepositoryProvider.overrideWithValue(vouches),
    ownDataRepositoryProvider.overrideWithValue(FakeOwnDataRepository()
      ..onDetail = (id) async => ownPlace(id)),
    ownDataSettingsProvider.overrideWithValue(OwnDataSettings(
      enabled: ownData,
      origin: 'https://fixture.supabase.co',
      publishableKey: 'sb_publishable_fixture',
    )),
  ]);
  addTearDown(() async {
    await t.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });
  await t.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    ),
  ));
  await t.pumpAndSettle();
  return c;
}

void main() {
  test('teks baharu wujud dalam empat bahasa dengan pemegang tempat sama', () {
    final holder = RegExp(r'\{\w+\}');
    Set<String?> holders(String s) =>
        holder.allMatches(s).map((m) => m[0]).toSet();
    for (final map in [
      CommunityStrings.en,
      CommunityStrings.zh,
      CommunityStrings.ta
    ]) {
      expect(map.keys.toSet(), CommunityStrings.ms.keys.toSet());
      for (final k in map.keys) {
        expect(map[k], isNotEmpty);
        expect(holders(map[k]!), holders(CommunityStrings.ms[k]!), reason: k);
      }
    }
  });

  testWidgets('butang syor bersusun apabila perkataan panjang tidak muat',
      (t) async {
    t.view
      ..physicalSize = const Size(320, 700)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Rect up() => t.getRect(find.byKey(const Key('vouch-up')));
    Rect down() => t.getRect(find.byKey(const Key('vouch-down')));
    const panel = Scaffold(
        body: SingleChildScrollView(child: PlaceVouchPanel(canonicalId: 'A')));

    await _mount(t, panel, vouches: _Vouches(), locale: const Locale('ms'));
    expect(up().top, down().top);
    expect(up().width, down().width);
    expect(up().right, lessThan(down().left));

    await t.pumpWidget(const SizedBox.shrink());
    final vouches = _Vouches();
    await _mount(t, panel, vouches: vouches, locale: const Locale('ta'));
    expect(down().top, greaterThan(up().bottom));
    expect(down().width, 320);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const Key('vouch-down')));
    await t.pumpAndSettle();
    expect(vouches.sent.single!.recommend, isFalse);
  });

  testWidgets('kedai berpindah antara Nak cuba dan Pernah pergi', (t) async {
    final saved = FakeSavedPlacesStore(), visited = _Visited();
    final c = await _mount(t, const SavedPlacesScreen(),
        saved: saved, visited: visited);
    for (final id in ['PLC-A', 'PLC-B']) {
      await c.read(savedPlacesActionsProvider).saveOutlet(ownPlace(id));
    }
    await t.pumpAndSettle();
    expect(find.text('Want to try (2)'), findsOneWidget);
    expect(find.text('Been there (0)'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('saved-visited-PLC-A')));
    await t.pumpAndSettle();
    expect(visited.ids, {'PLC-A'});
    expect(find.text('Moved to Been there.'), findsOneWidget);
    expect(find.text('Synthetic Cafe PLC-A'), findsNothing);
    await t.tap(find.byKey(const Key('saved-filter-visited')));
    await t.pumpAndSettle();
    expect(find.text('Synthetic Cafe PLC-A'), findsOneWidget);
    expect(find.text('Synthetic Cafe PLC-B'), findsNothing);
  });

  testWidgets('pautan ditapis ikut platform, juga tanpa data peta',
      (t) async {
    final c = await _mount(t, const SavedPlacesScreen(), ownData: false);
    final actions = c.read(savedPlacesActionsProvider);
    await actions.saveLink('https://vt.tiktok.com/abc');
    await actions.saveLink('https://www.instagram.com/reel/x');
    await actions.saveLink('https://kedai.example/menu');
    await t.tap(find.byKey(const Key('saved-tab-links')));
    await t.pumpAndSettle();
    expect(find.text('All (3)'), findsOneWidget);
    expect(find.text('Others (1)'), findsOneWidget);
    expect(find.text('Match place'), findsNothing);
    await t.tap(find.byKey(const Key('saved-platform-tiktok')));
    await t.pumpAndSettle();
    expect(find.textContaining('vt.tiktok.com'), findsOneWidget);
    expect(find.textContaining('instagram.com'), findsNothing);
  });

  testWidgets('teks dari menu Kongsi membuka borang yang sudah diisi',
      (t) async {
    final saved = FakeSavedPlacesStore();
    await _mount(
        t,
        const SavedPlacesScreen(
            sharedText: 'Sedap gila! https://vt.tiktok.com/abc #makan'),
        saved: saved);
    final field = t.widget<TextField>(find.byKey(const Key('saved-link-field')));
    expect(field.controller!.text, 'https://vt.tiktok.com/abc');
    expect(saved.linkWrites, 0, reason: 'pengguna mesti mengesahkan');
    await t.tap(find.byKey(const Key('saved-link-save')));
    await t.pumpAndSettle();
    expect(saved.linkWrites, 1);
    await t.tap(find.byKey(const Key('saved-tab-outlets')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('saved-tab-links')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('saved-link-field')), findsNothing);
  });

  testWidgets('menu Kongsi diambil semasa mula dan semasa aplikasi terbuka',
      (t) async {
    const channel = MethodChannel('makanmana/share_intake');
    final messenger = t.binding.defaultBinaryMessenger;
    String? pending = 'https://a.example/1';
    messenger.setMockMethodCallHandler(channel, (call) async {
      final text = pending;
      pending = null;
      return text;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final got = <String>[];
    await _mount(
        t,
        ShareIntakeListener(
            onShared: got.add, child: const SizedBox.shrink()));
    expect(got, ['https://a.example/1']);
    pending = 'https://a.example/2';
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('sharedTextReady')),
      (_) {},
    );
    await t.pumpAndSettle();
    expect(got, ['https://a.example/1', 'https://a.example/2']);
  });

  group('syor kedai', () {
    test('peratus hanya selepas cukup undi', () {
      expect(const VouchStats(up: 1).percent, isNull);
      expect(const VouchStats(up: 9, down: 1).percent, 90);
      expect(VouchStats.fromMap({'up': -3, 'down': 'x', 'tags': 1}).total, 0);
    });

    testWidgets('undi, label, tukar dan buang', (t) async {
      final v = _Vouches();
      await _mount(
          t, const Scaffold(body: PlaceVouchPanel(canonicalId: 'PLC-A')),
          vouches: v);
      expect(find.text('2 recommend, 1 don’t'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      await t.tap(find.byKey(const Key('vouch-up')));
      await t.pumpAndSettle();
      expect(find.text('3 recommend, 1 don’t'), findsOneWidget);
      await t.tap(find.byKey(const Key('vouch-tag-tasty')));
      await t.pumpAndSettle();
      expect(v.sent.last!.tags, {VouchTag.tasty});
      await t.tap(find.byKey(const Key('vouch-down')));
      await t.pumpAndSettle();
      expect(v.sent.last!.recommend, isFalse);
      expect(find.text('Your feedback is recorded.'), findsOneWidget);
      expect(find.byKey(const Key('vouch-tag-tasty')), findsNothing);
      await t.tap(find.byKey(const Key('vouch-remove')));
      await t.pumpAndSettle();
      expect(v.sent.last, isNull);
    });

    testWidgets('kegagalan tidak pernah dipaparkan sebagai berjaya', (t) async {
      final v = _Vouches()..fail = true;
      await _mount(
          t, const Scaffold(body: PlaceVouchPanel(canonicalId: 'PLC-A')),
          vouches: v);
      await t.tap(find.byKey(const Key('vouch-up')));
      await t.pumpAndSettle();
      expect(find.text('Your vote could not be saved. Try again.'),
          findsOneWidget);
      expect(find.text('2 recommend, 1 don’t'), findsOneWidget);
    });
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('panduan muat pada telefon kecil + teks besar: $locale',
        (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await _mount(t, const SaveGuideScreen(), locale: locale);
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('save-guide-done')), findsOneWidget);
    });
    testWidgets('panel syor muat pada telefon kecil + teks besar: $locale',
        (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final v = _Vouches()
        ..now = (
          mine: const PlaceVouch(recommend: true),
          stats: const VouchStats(up: 1)
        );
      await _mount(
          t,
          const Scaffold(
              body: SingleChildScrollView(
                  child: PlaceVouchPanel(canonicalId: 'PLC-A'))),
          vouches: v,
          locale: locale);
      expect(t.takeException(), isNull);
    });
  }
}
