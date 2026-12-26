// Peta besar: karusel menggantikan senarai, kredit peta kekal, dan butiran
// kedai menunjukkan navigasi tanpa meneka status halal.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/features/saved_places/save_outlet_button.dart';
import 'package:makan_mana/features/vouches/place_vouch_panel.dart';

import 'own_data_fixtures.dart';
import 'own_data_map_screen_test.dart' show MapProbe, mount;

void main() {
  FakeOwnDataRepository repo() => FakeOwnDataRepository()
    ..onArea = (_, __, ___) async =>
        OwnDataPage([ownPlace('PLC-A'), ownPlace('PLC-B')], null);

  testWidgets('kad menggantikan senarai dan boleh kembali', (t) async {
    final probe = MapProbe();
    await mount(t, repo(), probe);
    await t.tap(find.byKey(const Key('own-data-expand')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-data-term')), findsNothing);
    expect(find.byKey(const Key('own-data-map-credit')), findsOneWidget);
    await t.tap(find.byKey(const Key('own-data-search-expanded')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-data-carousel')), findsOneWidget);
    expect(find.text('Synthetic Cafe PLC-A'), findsOneWidget);
    expect(find.byKey(const ValueKey('own-place-PLC-A')), findsNothing);
    expect(probe.created, 1, reason: 'peta yang sama, bukan peta baharu');

    await t.tap(find.text('Synthetic Cafe PLC-A'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-place-navigate')), findsOneWidget);
    expect(find.text('Halal status not verified'), findsOneWidget);
    expect(find.byIcon(Icons.verified_outlined), findsNothing);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('own-data-expand')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-data-carousel')), findsNothing);
    expect(find.byKey(const Key('own-data-term')), findsOneWidget);
  });

  testWidgets('jarak hanya dipaparkan selepas lokasi diminta', (t) async {
    await mount(t, repo(), MapProbe(),
        locate: () async => (latitude: 3.15, longitude: 101.69));
    await t.ensureVisible(find.byKey(const Key('own-data-search')));
    await t.tap(find.byKey(const Key('own-data-search')));
    await t.pumpAndSettle();
    expect(find.textContaining('km'), findsNothing);
    await t.ensureVisible(find.byKey(const Key('own-data-locate')));
    await t.tap(find.byKey(const Key('own-data-locate')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('own-data-search')));
    await t.tap(find.byKey(const Key('own-data-search')));
    await t.pumpAndSettle();
    expect(find.textContaining('1.1 km'), findsWidgets);
  });

  testWidgets('kedai data terbuka ditanda belum disahkan, tanpa vouch',
      (t) async {
    final r = FakeOwnDataRepository()
      ..onArea = ((_, __, ___) async =>
          OwnDataPage([ownPlace('PLC-A'), ownSource()], null))
      ..onDetail = (id) async => id == 'PLC-A' ? ownPlace(id) : ownSource(id);
    final probe = MapProbe();
    await mount(t, r, probe);
    await t.ensureVisible(find.byKey(const Key('own-data-search')));
    await t.tap(find.byKey(const Key('own-data-search')));
    await t.pumpAndSettle();
    expect(probe.view!.places.map((p) => p.reviewed), [true, false]);
    expect(find.text('Not verified', skipOffstage: false), findsOneWidget);
    probe.view!.onSelect(['src-A']);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-place-unverified')), findsOneWidget);
    expect(find.byKey(const Key('shop-data-credit')), findsOneWidget);
    expect(find.byType(PlaceVouchPanel), findsNothing);
    expect(find.byType(SaveOutletButton), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    probe.view!.onSelect(['PLC-A']);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-place-unverified')), findsNothing);
    expect(find.byKey(const Key('shop-data-credit')), findsNothing);
    expect(find.byType(PlaceVouchPanel), findsOneWidget);
  });

  testWidgets('beberapa kedai pada titik sama: pilih dahulu', (t) async {
    final r = repo(), probe = MapProbe();
    await mount(t, r, probe);
    await t.ensureVisible(find.byKey(const Key('own-data-search')));
    await t.tap(find.byKey(const Key('own-data-search')));
    await t.pumpAndSettle();
    probe.view!.onSelect(['PLC-B', 'PLC-A']);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-data-choose')), findsOneWidget);
    expect(r.detailCalls, isEmpty);
    await t.tap(find.byKey(const ValueKey('own-choose-PLC-B')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('own-data-choose')), findsNothing);
    expect(r.detailCalls, ['PLC-B']);
    expect(find.byKey(const Key('own-place-navigate')), findsOneWidget);
  });

  testWidgets('pintasan kawasan hanya menggerakkan peta', (t) async {
    final r = repo(), probe = MapProbe();
    await mount(t, r, probe);
    final chip = find.byKey(const ValueKey('own-data-area-Setia Alam'));
    await t.ensureVisible(chip);
    await t.pumpAndSettle();
    await t.tap(chip);
    await t.pumpAndSettle();
    expect(probe.view!.focus!.latitude, closeTo(3.107, .001));
    expect(r.calls, isEmpty);
    await t.ensureVisible(find.byKey(const Key('own-data-search')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('own-data-search')));
    await t.pumpAndSettle();
    expect(find.textContaining('km'), findsNothing,
        reason: 'jarak hanya dari lokasi pengguna');
  });

  testWidgets('navigasi menawarkan Waze dan peta telefon', (t) async {
    await mount(t, repo(), MapProbe());
    await t.tap(find.byKey(const Key('own-data-expand')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('own-data-search-expanded')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('own-place-go-PLC-A')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('navigate-waze')), findsOneWidget);
    expect(find.byKey(const Key('navigate-phone-map')), findsOneWidget);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('karusel muat pada telefon kecil + teks besar: $locale',
        (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await mount(t, repo(), MapProbe(), locale: locale, scale: 1.6);
      await t.tap(find.byKey(const Key('own-data-expand')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('own-data-search-expanded')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('own-data-carousel')), findsOneWidget);
    });
  }
}
