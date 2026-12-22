import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/localization/saved_places_strings.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/saved_places/saved_places.dart';
import 'package:makan_mana/features/explore/own_data/own_data_explore_entry.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_view.dart';
import 'package:makan_mana/features/saved_places/saved_places_providers.dart';
import 'package:makan_mana/features/saved_places/saved_places_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'own_data_fixtures.dart';

const _settings = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);
final _uid = StateProvider<String>((ref) => 'account-a');

/// In-memory store with the Firestore store's semantics: records are scoped by
/// UID, saves are create-if-absent, nothing is ever overwritten.
class FakeSavedPlacesStore implements SavedPlacesStore {
  final outletsByUid = <String, Map<String, SavedOutlet>>{};
  final linksByUid = <String, Map<String, SavedLink>>{};
  final _changes = StreamController<void>.broadcast();
  int saveOutletCalls = 0, outletWrites = 0, linkWrites = 0;
  Future<void> Function()? beforeWrite;
  bool failWrites = false;

  Future<void> _gate() async {
    await beforeWrite?.call();
    if (failWrites) throw StateError('permission-denied');
  }

  void _changed() => _changes.add(null);

  Stream<T> _live<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  @override
  Stream<List<SavedOutlet>> outlets(String uid) => _live(
        () => (outletsByUid[uid] ?? {}).values.toList().reversed.toList(),
      );

  @override
  Stream<List<SavedLink>> links(String uid) =>
      _live(() => (linksByUid[uid] ?? {}).values.toList().reversed.toList());

  @override
  Future<SaveOutcome> saveOutlet(String uid, OwnDataPlace place) async {
    saveOutletCalls++;
    await _gate();
    final m = outletsByUid.putIfAbsent(uid, () => {});
    if (m.containsKey(place.canonicalId)) return SaveOutcome.alreadySaved;
    final f = SavedOutlet.fieldsFor(place);
    m[place.canonicalId] = SavedOutlet.fromRecord(place.canonicalId, f)!;
    outletWrites++;
    _changed();
    return SaveOutcome.saved;
  }

  @override
  Future<void> removeOutlet(String uid, String canonicalId) async {
    await _gate();
    outletsByUid[uid]?.remove(canonicalId);
    _changed();
  }

  @override
  Future<SaveOutcome> saveLink(String uid, String normalizedUrl) async {
    await _gate();
    final id = PastedLink.idFor(normalizedUrl);
    final m = linksByUid.putIfAbsent(uid, () => {});
    if (m.containsKey(id)) return SaveOutcome.alreadySaved;
    m[id] = SavedLink(
      id: id,
      url: normalizedUrl,
      host: PastedLink.hostOf(normalizedUrl),
      status: SavedLinkStatus.linkSaved,
    );
    linkWrites++;
    _changed();
    return SaveOutcome.saved;
  }

  @override
  Future<void> matchLink(String uid, String linkId, OwnDataPlace place) async {
    await _gate();
    final old = linksByUid[uid]![linkId]!;
    linksByUid[uid]![linkId] = SavedLink(
      id: old.id,
      url: old.url,
      host: old.host,
      status: SavedLinkStatus.matched,
      matchedCanonicalId: place.canonicalId,
      matchedName: place.name,
      matchedBranch: place.branch,
    );
    _changed();
  }

  @override
  Future<void> unmatchLink(String uid, String linkId) async {
    await _gate();
    final old = linksByUid[uid]![linkId]!;
    linksByUid[uid]![linkId] = SavedLink(
      id: old.id,
      url: old.url,
      host: old.host,
      status: SavedLinkStatus.linkSaved,
    );
    _changed();
  }

  @override
  Future<void> removeLink(String uid, String linkId) async {
    await _gate();
    linksByUid[uid]?.remove(linkId);
    _changed();
  }
}

class _FakeMap extends StatefulWidget {
  const _FakeMap({required this.view});
  final OwnDataMapView view;
  @override
  State<_FakeMap> createState() => _FakeMapState();
}

class _FakeMapState extends State<_FakeMap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.view.onStatus(ready: true, failed: false);
      widget.view.onViewport(ownBounds);
    });
  }

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xffeeeeee));
}

Future<ProviderContainer> _mount(
  WidgetTester t,
  FakeOwnDataRepository repo,
  FakeSavedPlacesStore store, {
  Widget home = const OwnDataExploreEntry(),
  OwnDataSettings settings = _settings,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      firebaseReadyProvider.overrideWithValue(false),
      sharedPreferencesProvider.overrideWithValue(prefs),
      currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
      ownDataSettingsProvider.overrideWithValue(settings),
      ownDataRepositoryProvider.overrideWithValue(repo),
      ownDataMapBuilderProvider.overrideWithValue(
        (context, view) => _FakeMap(view: view),
      ),
      ownDataLocationReaderProvider.overrideWithValue(() async => null),
      savedPlacesStoreProvider.overrideWithValue(store),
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
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(body: home),
      ),
    ),
  );
  await t.pump();
  await t.pump();
  return container;
}

Future<void> _openDetail(WidgetTester t, String id) async {
  await t.ensureVisible(find.byKey(const Key('own-data-search')));
  await t.tap(find.byKey(const Key('own-data-search')));
  await t.pumpAndSettle();
  await t.ensureVisible(find.byKey(ValueKey('own-place-$id')));
  await t.tap(find.byKey(ValueKey('own-place-$id')));
  await t.pumpAndSettle();
}

FakeOwnDataRepository _repo(List<String> ids) => FakeOwnDataRepository()
  ..onArea = (_, __, ___) async =>
      OwnDataPage([for (final id in ids) ownPlace(id)], null);

const _link = 'https://maps.app.goo.gl/AbC123';

void main() {
  test('saved-place strings exist for all four languages', () {
    for (final map in [
      SavedPlacesStrings.en,
      SavedPlacesStrings.zh,
      SavedPlacesStrings.ta,
    ]) {
      expect(map.keys.toSet(), SavedPlacesStrings.ms.keys.toSet());
    }
    for (final locale in AppLocalizations.supportedLocales) {
      final l = AppLocalizations(locale);
      for (final key in SavedPlacesStrings.ms.keys) {
        expect(l.t(key), isNot(key));
        expect(l.t(key), isNotEmpty);
      }
    }
  });

  testWidgets('Explore detail saves the registry outlet once and can remove it',
      (t) async {
    final store = FakeSavedPlacesStore();
    await _mount(t, _repo(['PLC-A']), store);
    await _openDetail(t, 'PLC-A');
    await t.tap(find.byKey(const Key('own-data-save')));
    await t.pumpAndSettle();
    expect(store.outletsByUid['account-a']!.keys, ['PLC-A']);
    expect(find.byKey(const Key('own-data-saved-state')), findsOneWidget);
    expect(find.text('Place saved.'), findsOneWidget);
    expect(find.byKey(const Key('own-data-save')), findsNothing);
    await t.tap(find.byKey(const Key('own-data-unsave')));
    await t.pumpAndSettle();
    expect(store.outletsByUid['account-a'], isEmpty);
    expect(find.text('Removed from saved.'), findsOneWidget);
    expect(find.byKey(const Key('own-data-save')), findsOneWidget);
  });

  testWidgets('a second tap while saving never sends a second save', (t) async {
    final store = FakeSavedPlacesStore();
    final gate = Completer<void>();
    store.beforeWrite = () => gate.future;
    await _mount(t, _repo(['PLC-A']), store);
    await _openDetail(t, 'PLC-A');
    await t.tap(find.byKey(const Key('own-data-save')));
    await t.pump();
    await t.tap(find.byKey(const Key('own-data-save')), warnIfMissed: false);
    await t.pump();
    expect(store.saveOutletCalls, 1);
    gate.complete();
    await t.pumpAndSettle();
    expect(store.outletWrites, 1);
    expect(store.outletsByUid['account-a']!.length, 1);
  });

  testWidgets('repeated save through the actions reports already saved',
      (t) async {
    final store = FakeSavedPlacesStore();
    final c = await _mount(t, _repo(['PLC-A']), store);
    final actions = c.read(savedPlacesActionsProvider);
    expect(await actions.saveOutlet(ownPlace('PLC-A')), SaveOutcome.saved);
    expect(
        await actions.saveOutlet(ownPlace('PLC-A')), SaveOutcome.alreadySaved);
    expect(store.outletWrites, 1);
  });

  testWidgets('a failed write is reported, never shown as saved', (t) async {
    final store = FakeSavedPlacesStore()..failWrites = true;
    await _mount(t, _repo(['PLC-A']), store);
    await _openDetail(t, 'PLC-A');
    await t.tap(find.byKey(const Key('own-data-save')));
    await t.pumpAndSettle();
    expect(find.text('Could not update. Try again.'), findsOneWidget);
    expect(find.byKey(const Key('own-data-saved-state')), findsNothing);
    expect(store.outletsByUid['account-a'] ?? {}, isEmpty);
  });

  testWidgets('saved list shows live, withdrawn and unavailable outlets',
      (t) async {
    final store = FakeSavedPlacesStore();
    final repo = FakeOwnDataRepository()
      ..onDetail = (id) async => switch (id) {
            'PLC-LIVE' => ownPlace(id),
            'PLC-GONE' => null,
            _ => throw const OwnDataException(OwnDataProblem.unavailable),
          };
    final c = await _mount(t, repo, store, home: const SavedPlacesScreen());
    final actions = c.read(savedPlacesActionsProvider);
    for (final id in ['PLC-LIVE', 'PLC-GONE', 'PLC-ERR']) {
      await actions.saveOutlet(ownPlace(id));
    }
    await t.pumpAndSettle();
    expect(find.text('Synthetic Cafe PLC-LIVE'), findsOneWidget);
    expect(find.text('Synthetic Cafe PLC-GONE'), findsOneWidget);
    expect(find.text('This place is no longer available.'), findsOneWidget);
    expect(find.text('Place information could not be loaded.'), findsOneWidget);
    expect(find.text('Only you can see these saved items.'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('saved-remove-PLC-GONE')));
    await t.pumpAndSettle();
    expect(
        store.outletsByUid['account-a']!.keys.toSet(), {'PLC-LIVE', 'PLC-ERR'});
    expect(find.text('Removed from saved.'), findsOneWidget);
  });

  testWidgets('pasted link is saved once as "Link saved" without a match',
      (t) async {
    final store = FakeSavedPlacesStore();
    await _mount(t, _repo([]), store, home: const SavedPlacesScreen());
    await t.tap(find.byKey(const Key('saved-tab-links')));
    await t.pumpAndSettle();
    expect(find.text('No links yet. Paste a place link to save it.'),
        findsOneWidget);

    await t.tap(find.byKey(const Key('saved-paste-link')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('saved-link-field')), 'nasi lemak');
    await t.tap(find.byKey(const Key('saved-link-save')));
    await t.pumpAndSettle();
    expect(
        find.text('Invalid link. Use an http or https link.'), findsOneWidget);
    expect(store.linkWrites, 0);

    await t.enterText(
      find.byKey(const Key('saved-link-field')),
      'Kedai best! $_link',
    );
    await t.tap(find.byKey(const Key('saved-link-save')));
    await t.pumpAndSettle();
    final id = PastedLink.idFor(_link);
    expect(store.linksByUid['account-a']!.keys, [id]);
    expect(find.byKey(ValueKey('saved-link-status-saved-$id')), findsOneWidget);
    expect(find.text('Link saved'), findsOneWidget);
    expect(find.text('Link saved.'), findsOneWidget);

    await t.tap(find.byKey(const Key('saved-paste-link')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('saved-link-field')), _link);
    await t.tap(find.byKey(const Key('saved-link-save')));
    await t.pumpAndSettle();
    expect(find.text('This link is already saved.'), findsOneWidget);
    expect(store.linkWrites, 1);
    expect(store.linksByUid['account-a']!.length, 1);
  });

  testWidgets('manual match re-checks the outlet and marks "Place matched"',
      (t) async {
    final store = FakeSavedPlacesStore();
    final repo = _repo(['PLC-B', 'PLC-C']);
    final c = await _mount(t, repo, store, home: const SavedPlacesScreen());
    await c.read(savedPlacesActionsProvider).saveLink(_link);
    final id = PastedLink.idFor(_link);
    await t.tap(find.byKey(const Key('saved-tab-links')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('saved-link-match-$id')));
    await t.pumpAndSettle();
    expect(find.text('Searching the Kuala Lumpur area.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('saved-match-term')), 'Synthetic');
    await t.pump();
    await t.tap(find.byKey(const Key('saved-match-search')));
    await t.pumpAndSettle();
    expect(repo.calls.single.$1, ownDataDefaultArea);
    expect(repo.filtersUsed.single.term, 'Synthetic');
    await t.tap(find.byKey(const ValueKey('saved-match-PLC-B')));
    await t.pumpAndSettle();
    expect(find.text('Match this link?'), findsOneWidget);
    await t.tap(find.byKey(const Key('saved-match-confirm')));
    await t.pumpAndSettle();
    expect(repo.detailCalls, contains('PLC-B'));
    final link = store.linksByUid['account-a']![id]!;
    expect(link.status, SavedLinkStatus.matched);
    expect(link.matchedCanonicalId, 'PLC-B');
    expect(
        find.byKey(ValueKey('saved-link-status-matched-$id')), findsOneWidget);
    expect(find.text('Place matched.'), findsOneWidget);
    expect(find.textContaining('Synthetic Cafe PLC-B'), findsOneWidget);

    await t.tap(find.byKey(ValueKey('saved-link-unmatch-$id')));
    await t.pumpAndSettle();
    expect(
        store.linksByUid['account-a']![id]!.status, SavedLinkStatus.linkSaved);
    expect(find.byKey(ValueKey('saved-link-status-saved-$id')), findsOneWidget);
  });

  testWidgets('an outlet withdrawn before confirming is never matched',
      (t) async {
    final store = FakeSavedPlacesStore();
    final repo = _repo(['PLC-B'])..onDetail = (_) async => null;
    final c = await _mount(t, repo, store, home: const SavedPlacesScreen());
    await c.read(savedPlacesActionsProvider).saveLink(_link);
    final id = PastedLink.idFor(_link);
    await t.tap(find.byKey(const Key('saved-tab-links')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('saved-link-match-$id')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('saved-match-term')), 'Synthetic');
    await t.pump();
    await t.tap(find.byKey(const Key('saved-match-search')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('saved-match-PLC-B')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('saved-match-confirm')));
    await t.pumpAndSettle();
    expect(
      find.text('This place is no longer available. Choose another place.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('saved-match-PLC-B')), findsNothing);
    expect(
        store.linksByUid['account-a']![id]!.status, SavedLinkStatus.linkSaved);
  });

  testWidgets('records stay with their account across account switches',
      (t) async {
    final store = FakeSavedPlacesStore();
    final c = await _mount(t, _repo(['PLC-A']), store,
        home: const SavedPlacesScreen());
    await c.read(savedPlacesActionsProvider).saveOutlet(ownPlace('PLC-A'));
    await c.read(savedPlacesActionsProvider).saveLink(_link);
    await t.pumpAndSettle();
    expect(find.text('Synthetic Cafe PLC-A'), findsOneWidget);

    c.read(_uid.notifier).state = 'account-b';
    await t.pumpAndSettle();
    expect(find.text('Synthetic Cafe PLC-A'), findsNothing);
    expect(
      find.text(
          'No saved places yet. Save a place from its details in Explore.'),
      findsOneWidget,
    );
    await t.tap(find.byKey(const Key('saved-tab-links')));
    await t.pumpAndSettle();
    expect(find.text('No links yet. Paste a place link to save it.'),
        findsOneWidget);
    expect(store.outletsByUid['account-b'], isNull);

    c.read(_uid.notifier).state = 'account-a';
    await t.pumpAndSettle();
    expect(find.text('Link saved'), findsOneWidget);
  });

  testWidgets('signed out or flag off: nothing is read or written', (t) async {
    final store = FakeSavedPlacesStore();
    final c = await _mount(
      t,
      _repo([]),
      store,
      home: const SavedPlacesScreen(),
      settings: const OwnDataSettings(
        enabled: false,
        origin: 'https://fixture.supabase.co',
        publishableKey: 'sb_publishable_fixture',
      ),
    );
    expect(find.text('The map is unavailable.'), findsOneWidget);
    c.read(_uid.notifier).state = '';
    await t.pumpAndSettle();
    await expectLater(
      c.read(savedPlacesActionsProvider).saveLink(_link),
      throwsA(isA<SavedPlacesError>()),
    );
    expect(store.linkWrites, 0);
  });
}
