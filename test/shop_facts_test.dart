// Status halal, kedai yang belum lengkap dan alamat anggaran.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/localization/shop_facts_strings.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/own_data/shop_halal.dart';
import 'package:makan_mana/core/own_data/shop_submission.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/saved_places/own_my_shops.dart';
import 'package:makan_mana/core/services/location_service.dart';
import 'package:makan_mana/core/utils/shop_labels.dart';
import 'package:makan_mana/features/explore/own_data/own_place_card.dart';
import 'package:makan_mana/features/saved_places/saved_places_providers.dart';
import 'package:makan_mana/features/shop_facts/nearby_gaps_screen.dart';
import 'package:makan_mana/features/shop_facts/shop_facts.dart';
import 'package:makan_mana/features/shop_facts/shop_halal_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'own_data_fixtures.dart';

const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);

class _Server extends OwnMyShops {
  _Server()
      : super(_on, MockClient((_) async => http.Response('{}', 500)),
            () async => null);

  final asked = <(String, Map<String, Object?>)>[];
  ShopProblem? fail;
  String? mine;
  bool admin = false;
  List<Object?> shops = [];

  @override
  Future<Map<String, dynamic>> facts(String uid, String action,
      [Map<String, Object?> item = const {}]) async {
    asked.add((action, item));
    if (fail case final problem? when action != 'read') {
      throw ShopException(problem);
    }
    if (action == 'halal') mine = item['answer'] as String?;
    return jsonDecode(jsonEncode(action == 'near'
            ? {'admin': admin, 'shops': shops}
            : {'admin': admin, 'mine': mine, 'halal': null}))
        as Map<String, dynamic>;
  }

  List<String> get actions => [for (final (a, _) in asked) a];
}

class _Here extends LocationService {
  _Here(this.position);
  final Position? position;
  @override
  Future<Position?> getPosition({String? uid}) async => position;
  @override
  LocationSource get lastSource => LocationSource.live;
}

Position _at() => Position(
      latitude: 3.2,
      longitude: 101.45,
      timestamp: DateTime.now(),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

Map<String, Object?> _gap(String id, List<String> needs, {int metres = 120}) =>
    {
      'id': id,
      'name': 'Kedai $id',
      'address': 'Berhampiran Jalan Uji, Puncak Alam',
      'metres': metres,
      'needs': needs,
    };

late SharedPreferences _prefs;
late _Server _server;
late ShopHalal? _public;
String _uid = 'aku';
Position? _position;

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  String lang = 'ms',
  double width = 390,
  double scale = 1,
  bool dark = false,
}) async {
  tester.view
    ..physicalSize = Size(width, 1400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      currentUidProvider.overrideWithValue(_uid),
      ownMyShopsProvider.overrideWithValue(_server),
      locationServiceProvider.overrideWithValue(_Here(_position)),
      shopHalalProvider.overrideWith((ref, id) async => _public),
    ],
    child: MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      locale: Locale(lang),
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
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
}

Widget _panel({ShopHalal? known, String? reviewed}) => Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ShopHalalPanel(
          placeId: 'src-1',
          placeName: 'Warung Pak Mat',
          known: known,
          reviewed: reviewed,
        ),
      ),
    );

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });
  setUp(() {
    _server = _Server();
    _public = null;
    _uid = 'aku';
    _position = _at();
  });

  test('a shop from the map carries its halal status and who says so', () {
    final place = OwnDataPlace.fromJson({
      ...ownRow('src-A'),
      'review_state': 'source',
      'halal': {'status': 'claimed', 'origin': 'website', 'answers': 0},
    });
    expect(place.halal?.status, HalalStatus.claimed);
    expect(place.halalStatus, 'unknown');
    expect(ownSource().halal, isNull);
    // Perkataan baharu dari pelayan tidak mengosongkan peta.
    for (final odd in [
      null,
      'x',
      {'status': 'baharu', 'origin': 'website'},
      {'status': 'claimed', 'origin': 'baharu'},
    ]) {
      expect(ShopHalal.read(odd), isNull, reason: '$odd');
    }
  });

  test('a claim never sounds like a certificate, in any language', () {
    for (final code in ['ms', 'en', 'zh', 'ta']) {
      final l = AppLocalizations(Locale(code));
      final verified = l.t('halalChecked');
      String label(HalalStatus s, HalalOrigin o) =>
          halalLabel(l, ShopHalal(s, o, source: 'kedai.my', answers: 3));
      expect(label(HalalStatus.certified, HalalOrigin.makanmana), verified);
      final others = {
        for (final o in HalalOrigin.values)
          if (o != HalalOrigin.makanmana) label(HalalStatus.certified, o),
        for (final o in HalalOrigin.values) label(HalalStatus.claimed, o),
      };
      expect(others, isNot(contains(verified)));
      expect(
        halalLabel(
            l, const ShopHalal(HalalStatus.certified, HalalOrigin.jakim)),
        contains('JAKIM'),
      );
      expect(
        halalSourceText(
          l,
          const ShopHalal(HalalStatus.claimed, HalalOrigin.website,
              source: 'kedai.my'),
        ),
        contains('kedai.my'),
      );
    }
  });

  test('strings match in four languages', () {
    for (final other in [
      ShopFactsStrings.en,
      ShopFactsStrings.zh,
      ShopFactsStrings.ta,
    ]) {
      expect(other.keys, ShopFactsStrings.ms.keys);
    }
  });

  test('an estimated address follows the language', () {
    const near = 'Berhampiran Jalan Uji, Puncak Alam';
    expect(shopAddressText(AppLocalizations(const Locale('ms')), near), near);
    expect(shopAddressText(AppLocalizations(const Locale('en')), near),
        'Near Jalan Uji, Puncak Alam');
    expect(
        shopAddressText(AppLocalizations(const Locale('en')), '1, Jalan Uji'),
        '1, Jalan Uji');
  });

  testWidgets('unknown says what to do; a claim says who said it', (t) async {
    await _pump(t, _panel());
    expect(_text(t, 'shop-halal-source'), contains('Tanya kedai'));
    _public = const ShopHalal(HalalStatus.claimed, HalalOrigin.website,
        source: 'zuscoffee.com');
    await _pump(t, _panel());
    expect(_text(t, 'shop-halal-status'), 'Kata kedai: halal');
    expect(_text(t, 'shop-halal-source'), contains('zuscoffee.com'));
    expect(_text(t, 'shop-halal-source'), contains('belum disemak'));
    expect(find.byIcon(Icons.verified_outlined), findsNothing);
    // Sijil dalam direktori JAKIM: sebut sumber dan kedua-dua tarikh.
    _public = ShopHalal.read({
      'status': 'certified',
      'origin': 'jakim',
      'source': 'halal.gov.my',
      'answers': 0,
      'checked_on': '2026-12-30',
      'expires_on': '2028-02-15',
    });
    await _pump(t, _panel());
    expect(_text(t, 'shop-halal-status'), 'Ada sijil halal JAKIM');
    expect(
      _text(t, 'shop-halal-source'),
      allOf(contains('Direktori Halal Malaysia'), contains('15/02/2028'),
          contains('30/12/2026')),
    );
    expect(find.byIcon(Icons.verified_outlined), findsNothing);
    // Terbitan MakanMana sendiri menang.
    await _pump(t, _panel(reviewed: 'verified_halal'));
    expect(find.byIcon(Icons.verified_outlined), findsOneWidget);
    expect(_text(t, 'shop-halal-source'), 'Disemak oleh MakanMana.');
  });

  testWidgets('answering: choose, send, thanks; then take it back', (t) async {
    await _pump(t, _panel());
    await _tap(t, 'shop-halal-tell');
    FilledButton send() => t.widget<FilledButton>(_key('halal-send'));
    expect(send().onPressed, isNull);
    expect(_key('halal-take-back'), findsNothing);
    await _tap(t, 'halal-answer-muslim_owned');
    await _tap(t, 'halal-send');
    expect(_server.asked.last.$1, 'halal');
    expect(_server.asked.last.$2, {'id': 'src-1', 'answer': 'muslim_owned'});
    expect(_text(t, 'shop-halal-thanks'), contains('tiga orang'));
    // Kali kedua jawapan lama sudah dipilih dan boleh dibuang.
    await _tap(t, 'shop-halal-tell');
    expect(send().onPressed, isNull, reason: 'jawapan yang sama');
    await _tap(t, 'halal-take-back');
    expect(_server.asked.last.$2, {'id': 'src-1', 'answer': null});
    expect(_key('shop-halal-thanks'), findsNothing);
  });

  testWidgets('an admin’s answer is said to show at once', (t) async {
    _server.admin = true;
    await _pump(t, _panel());
    await _tap(t, 'shop-halal-tell');
    await _tap(t, 'halal-answer-certified');
    await _tap(t, 'halal-send');
    expect(_text(t, 'shop-halal-thanks'), 'Disimpan dan terus dipaparkan.');
  });

  testWidgets('guests are asked to sign in; refusals keep the form', (t) async {
    _uid = '';
    await _pump(t, _panel());
    await _tap(t, 'shop-halal-tell');
    expect(find.byType(ShopHalalForm), findsNothing);
    expect(find.textContaining('Log masuk dahulu'), findsOneWidget);
    expect(_server.asked, isEmpty);
    _uid = 'aku';
    for (final (problem, words) in [
      (ShopProblem.limit, 'esok'),
      (ShopProblem.tryAgain, 'Cuba lagi'),
    ]) {
      _server.fail = problem;
      await _pump(t, _panel());
      await _tap(t, 'shop-halal-tell');
      await _tap(t, 'halal-answer-not_halal');
      await _tap(t, 'halal-send');
      expect(_text(t, 'halal-problem'), contains(words));
      expect(find.byType(ShopHalalForm), findsOneWidget);
    }
  });

  testWidgets('the card shows the claim instead of nothing', (t) async {
    final place = OwnDataPlace.fromJson({
      ...ownRow('src-A'),
      'review_state': 'source',
      'address': 'Berhampiran Jalan Uji',
      'halal': {'status': 'claimed', 'origin': 'openstreetmap', 'answers': 0},
    });
    await _pump(
      t,
      Scaffold(body: OwnPlaceCard(place: place, onTap: () {})),
      lang: 'en',
    );
    expect(find.textContaining('Said to be halal'), findsOneWidget);
    expect(find.text('Near Jalan Uji'), findsOneWidget);
  });

  testWidgets('nearby gaps: an answered need goes, a finished shop goes',
      (t) async {
    _server.shops = [
      _gap('src-1', ['halal', 'hours']),
      _gap('src-2', ['halal'], metres: 1400),
    ];
    await _pump(t, const NearbyGapsScreen());
    expect(_server.asked.first.$2, {'lat': 3.2, 'lng': 101.45});
    expect(find.text('Kedai src-1'), findsOneWidget);
    Future<void> halal(String id) async {
      await _tap(t, 'gap-halal-$id');
      await _tap(t, 'halal-answer-pork_free');
      await _tap(t, 'halal-send');
      _server.mine = null;
    }

    await halal('src-1');
    expect(_key('gap-halal-src-1'), findsNothing);
    expect(_key('gap-hours-src-1'), findsOneWidget);
    await halal('src-2');
    expect(_key('gap-src-2'), findsNothing);
    expect(_server.actions.where((a) => a == 'near'), hasLength(1));
  });

  testWidgets('no location, a failure and nothing left are told apart',
      (t) async {
    _position = null;
    await _pump(t, const NearbyGapsScreen());
    expect(find.textContaining('Lokasi anda'), findsOneWidget);
    expect(_server.asked, isEmpty);
    _position = _at();
    _server.fail = ShopProblem.tryAgain;
    await _pump(t, const NearbyGapsScreen());
    expect(find.textContaining('tidak dapat dimuatkan'), findsOneWidget);
    _server.fail = null;
    await _tap(t, 'gaps-retry');
    expect(_text(t, 'gaps-note'), contains('Terima kasih'));
  });

  testWidgets('no overflow: small phones, large text, dark, all languages',
      (t) async {
    _server.shops = [
      _gap('src-1', ['halal', 'hours']),
    ];
    _public = const ShopHalal(HalalStatus.claimed, HalalOrigin.website,
        source: 'thechickenriceshop.com');
    for (final lang in ['ms', 'en', 'zh', 'ta']) {
      for (final (width, scale) in [(320.0, 1.0), (360.0, 1.3)]) {
        final dark = scale > 1;
        await _pump(t, _panel(),
            lang: lang, width: width, scale: scale, dark: dark);
        await _tap(t, 'shop-halal-tell');
        expect(t.takeException(), isNull, reason: '$lang $width form');
        await _pump(t, const NearbyGapsScreen(),
            lang: lang, width: width, scale: scale, dark: dark);
        expect(t.takeException(), isNull, reason: '$lang $width gaps');
      }
    }
  });
}
