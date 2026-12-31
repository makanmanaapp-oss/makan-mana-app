// Ulasan kedai pada peta kita: check-in, tulis, ubah, lapor dan semakan.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/localization/shop_review_strings.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/own_data/shop_submission.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/saved_places/own_my_shops.dart';
import 'package:makan_mana/core/services/location_service.dart';
import 'package:makan_mana/features/badges/badge_nudges.dart';
import 'package:makan_mana/features/explore/own_data/own_place_card.dart';
import 'package:makan_mana/features/reviews/rating_page.dart';
import 'package:makan_mana/features/reviews/shop_review_panel.dart';
import 'package:makan_mana/features/reviews/shop_reviews.dart';
import 'package:makan_mana/features/reviews/waiting_reviews_screen.dart';
import 'package:makan_mana/features/saved_places/saved_places_providers.dart';
import 'package:makan_mana/features/social/social_providers.dart';
import 'package:makan_mana/core/services/social_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);

const _shop = (id: 'src-1', name: 'Warung Pak Mat', kind: 'Mamak');

Map<String, Object?> _review(
  String id, {
  String author = 'Siti',
  int rating = 5,
  String? words = 'Nasi lemak dia padu!',
  String proof = 'checkin',
  bool mine = false,
}) =>
    {
      'id': id,
      'author': author,
      'rating': rating,
      'words': words,
      'proof': proof,
      'at': DateTime.now()
          .subtract(const Duration(hours: 3))
          .toUtc()
          .toIso8601String(),
      'mine': mine,
    };

/// Jawapan own_data_reviews_v1 yang diatur oleh setiap ujian.
class _Server extends OwnMyShops {
  _Server()
      : super(_on, MockClient((_) async => http.Response('{}', 500)),
            () async => null);

  final asked = <(String, Map<String, Object?>)>[];
  final fail = <String, ShopProblem>{};
  Map<String, Object?>? mine;
  int? readyIn;
  List<Map<String, Object?>> others = [], waiting = [];
  int? count;
  String writtenAs = 'shown';

  Map<String, dynamic> get _snapshot {
    final shown = [
      ...others,
      if (mine != null && mine!['status'] == 'shown')
        _review('mine', rating: mine!['rating']! as int, mine: true),
    ];
    final sum = shown.fold(0, (n, r) => n + (r['rating']! as int));
    return jsonDecode(jsonEncode({
      'mine': mine,
      'ready_in': readyIn,
      'count': count ?? shown.length,
      'average': shown.isEmpty ? null : (sum / shown.length * 10).round() / 10,
      'reviews': shown,
    })) as Map<String, dynamic>;
  }

  @override
  Future<Map<String, dynamic>> reviews(String uid, String action,
      [Map<String, Object?> item = const {}]) async {
    asked.add((action, item));
    if (fail[action] case final problem?) throw ShopException(problem);
    switch (action) {
      case 'arrive':
        readyIn = 300;
      case 'write':
        mine = {
          'rating': item['rating'],
          'words': item['words'],
          'proof': item['proof'],
          'status': writtenAs,
          'at': DateTime.now().toUtc().toIso8601String(),
        };
        readyIn = null;
      case 'remove':
        mine = null;
      case 'report':
        others = [
          for (final r in others)
            if (r['id'] != item['id']) r,
        ];
      case 'waiting' || 'decide':
        waiting = [
          for (final r in waiting)
            if (r['id'] != item['id']) r,
        ];
        return jsonDecode(jsonEncode({'reviews': waiting}))
            as Map<String, dynamic>;
    }
    return _snapshot;
  }

  List<String> get actions => [for (final (a, _) in asked) a];
  Map<String, Object?> sent(String action) =>
      asked.lastWhere((a) => a.$1 == action).$2;
}

class _Here extends LocationService {
  _Here(this.position, {this.live = true});
  final Position? position;
  final bool live;
  @override
  Future<Position?> getPosition({String? uid}) async => position;
  @override
  LocationSource get lastSource =>
      live ? LocationSource.live : LocationSource.lastValid;
}

class _Feed implements SocialService {
  final posts = <Map<Symbol, dynamic>>[];
  bool fail = false;
  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName != #createPost) return super.noSuchMethod(i);
    posts.add(i.namedArguments);
    return fail
        ? Future<String?>.error(StateError('offline'))
        : Future<String?>.value('p1');
  }
}

Position _at({Duration ago = Duration.zero}) => Position(
      latitude: 3.2,
      longitude: 101.45,
      timestamp: DateTime.now().subtract(ago),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

late SharedPreferences _prefs;
late _Server _server;
late _Feed _feed;
late LocationService _location;
String _uid = 'aku';

Future<ProviderContainer> _pump(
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
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(_prefs),
    currentUidProvider.overrideWithValue(_uid),
    ownMyShopsProvider.overrideWithValue(_server),
    socialServiceProvider.overrideWithValue(_feed),
    locationServiceProvider.overrideWithValue(_location),
    myPublicNameProvider.overrideWith((ref) async => 'Aida'),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    key: UniqueKey(),
    container: container,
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
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 1400),
          textScaler: TextScaler.linear(scale),
        ),
        child: home,
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return container;
}

Widget _panel() => const Scaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: ShopReviewPanel(shop: _shop),
      ),
    );

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, Finder at) async {
  await tester.ensureVisible(at);
  await tester.tap(at);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
    _server = _Server();
    _feed = _Feed();
    _location = _Here(_at());
    _uid = 'aku';
  });

  testWidgets('check-in, tunggu lima minit, tulis, dan kongsi ke feed',
      (tester) async {
    await _pump(tester, _panel());
    expect(find.text('Belum ada ulasan. Jadi yang pertama!'), findsOneWidget);
    expect(find.text('Check-in & tulis ulasan'), findsOneWidget);

    await _tap(tester, _key('shop-review-go'));
    expect(_server.sent('arrive'), {'id': 'src-1', 'lat': 3.2, 'lng': 101.45});
    expect(find.text('Ulas dalam 5 minit'), findsOneWidget);
    expect(
        tester.widget<FilledButton>(_key('shop-review-go')).onPressed, isNull);
    expect(_key('shop-review-delivery'), findsNothing);

    // Pelayan kini kata sudah cukup.
    _server.readyIn = 0;
    ProviderScope.containerOf(tester.element(_key('shop-review-panel')))
        .invalidate(shopReviewsProvider('src-1'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Tulis ulasan'), findsOneWidget);
    await _tap(tester, _key('shop-review-go'));
    expect(find.byType(RatingPage), findsOneWidget);
    expect(find.text('Warung Pak Mat'), findsOneWidget);

    // Tanpa bintang, butang hantar tidak hidup.
    expect(tester.widget<ElevatedButton>(_key('rate-send')).onPressed, isNull);
    await _tap(tester, find.byKey(const ValueKey('rate-star-4')));
    await tester.enterText(find.byType(TextField), ' Sedap gila ');
    await _tap(tester, _key('rate-send'));
    expect(_server.sent('write'), {
      'id': 'src-1',
      'rating': 4,
      'words': 'Sedap gila',
      'author': 'Aida',
      'proof': 'checkin',
      'lat': 3.2,
      'lng': 101.45,
    });
    expect(_feed.posts.single[#postType], 'checkin');
    expect(_feed.posts.single[#userRating], 4);
    expect((_feed.posts.single[#checkinPlace] as Map)['placeId'], 'src-1');

    // Kembali ke panel, tanpa snackbar di belakang helaian.
    expect(find.byType(RatingPage), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Rating dihantar. Terima kasih!'), findsOneWidget);
    expect(_key('shop-review-mine'), findsOneWidget);
    expect(find.text('4.0 · 1 ulasan'), findsOneWidget);
    expect(_key('shop-review-go'), findsNothing);
  });

  testWidgets('minit berkurang sendiri sehingga butang hidup', (tester) async {
    _server.readyIn = 2;
    await _pump(tester, _panel());
    expect(find.text('Ulas dalam 1 minit'), findsOneWidget);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2100)));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Tulis ulasan'), findsOneWidget);
  });

  testWidgets('sebab check-in ditolak dinyatakan dengan jelas', (tester) async {
    _server.fail['arrive'] = ShopProblem.far;
    await _pump(tester, _panel());
    await _tap(tester, _key('shop-review-go'));
    expect(find.textContaining('500 m'), findsOneWidget);
    expect(_server.actions, ['of', 'arrive']);

    // Lokasi lama tidak dihantar langsung.
    for (final here in [
      _Here(null),
      _Here(_at(ago: const Duration(hours: 1)), live: false),
    ]) {
      _server = _Server();
      _location = here;
      await _pump(tester, _panel());
      await _tap(tester, _key('shop-review-go'));
      expect(find.textContaining('tidak dapat dibaca'), findsOneWidget);
      expect(_server.actions, ['of']);
    }
  });

  testWidgets('borang kekal terbuka dan menerangkan masalah', (tester) async {
    for (final (problem, words) in [
      (ShopProblem.early, 'tunggu 5 minit'),
      (ShopProblem.limit, '5 ulasan baharu sehari'),
      (ShopProblem.far, '500 m'),
    ]) {
      _server = _Server()
        ..readyIn = 0
        ..fail['write'] = problem;
      await _pump(tester, _panel());
      await _tap(tester, _key('shop-review-go'));
      await _tap(tester, find.byKey(const ValueKey('rate-star-5')));
      await tester.enterText(find.byType(TextField), 'Jangan hilang');
      await _tap(tester, _key('rate-send'));
      expect(find.byType(RatingPage), findsOneWidget);
      expect(find.textContaining(words), findsOneWidget);
      expect(find.text('Jangan hilang'), findsOneWidget);
      expect(_feed.posts, isEmpty);
    }
  });

  testWidgets('delivery menunggu semakan dan tidak disiarkan', (tester) async {
    _server.writtenAs = 'waiting';
    await _pump(tester, _panel());
    await _tap(tester, _key('shop-review-delivery'));
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('Kamera'), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('rate-star-2')));
    await _tap(tester, _key('rate-send'));
    expect(_server.sent('write').keys, isNot(contains('lat')));
    expect(_server.sent('write')['proof'], 'delivery');
    expect(_feed.posts, isEmpty);
    expect(find.textContaining('Menunggu semakan'), findsOneWidget);
    expect(find.text('Belum ada ulasan. Jadi yang pertama!'), findsOneWidget);
  });

  testWidgets('ubah dari mana-mana, kemudian padam selepas ditanya',
      (tester) async {
    _location = _Here(null);
    _server.mine = {
      'rating': 3,
      'words': 'Biasa',
      'proof': 'checkin',
      'status': 'shown',
      'at': '2026-12-30T04:00:00Z',
    };
    await _pump(tester, _panel());
    await _tap(tester, _key('shop-review-edit'));
    expect(find.text('Biasa'), findsOneWidget);
    expect(find.text('3 daripada 5 bintang'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('rate-star-5')));
    await _tap(tester, _key('rate-send'));
    expect(_server.sent('write')['rating'], 5);
    expect(_feed.posts, isEmpty);

    await _tap(tester, _key('shop-review-remove'));
    await _tap(tester, find.text('Batal'));
    expect(_server.actions, isNot(contains('remove')));
    await _tap(tester, _key('shop-review-remove'));
    await _tap(tester, _key('shop-review-sure'));
    expect(_server.actions, contains('remove'));
    expect(_key('shop-review-mine'), findsNothing);
    expect(_key('shop-review-go'), findsOneWidget);
  });

  testWidgets('tiga ulasan dahulu, tanda sah hanya untuk check-in, dan lapor',
      (tester) async {
    _server
      ..count = 41
      ..others = [
        _review('r1'),
        _review('r2', author: 'Ravi', proof: 'meal', words: null),
        _review('r3', author: 'Mei', proof: 'delivery', rating: 1),
        _review('r4', author: 'Amin'),
      ];
    await _pump(tester, _panel());
    expect(find.text('4.0 · 41 ulasan'), findsOneWidget);
    expect(find.byType(ShopReviewTile), findsNWidgets(3));
    expect(find.text('Check-in disahkan'), findsOneWidget);
    await _tap(tester, _key('shop-review-all'));
    expect(find.byType(ShopReviewTile), findsNWidgets(4));
    expect(find.text('Menunjukkan 4 ulasan terbaharu.'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('shop-review-report-r3')));
    await _tap(tester, _key('shop-review-sure'));
    expect(_server.sent('report'), {'id': 'r3'});
    expect(find.text('Mei'), findsNothing);
    expect(find.textContaining('Laporan anda sudah diterima'), findsOneWidget);
  });

  testWidgets('ulasan disimpan walaupun feed gagal', (tester) async {
    _feed.fail = true;
    _server.readyIn = 0;
    await _pump(tester, _panel());
    await _tap(tester, _key('shop-review-go'));
    await _tap(tester, find.byKey(const ValueKey('rate-star-5')));
    await _tap(tester, _key('rate-send'));
    expect(find.textContaining('tidak dapat dikongsi'), findsOneWidget);
    expect(_key('shop-review-mine'), findsOneWidget);
  });

  testWidgets('tetamu, kedai luar peta, dan pelayan yang gagal',
      (tester) async {
    _uid = '';
    await _pump(tester, _panel());
    expect(find.textContaining('Log masuk'), findsOneWidget);
    expect(_server.asked, isEmpty);

    _uid = 'aku';
    _server.fail['of'] = ShopProblem.unavailable;
    await _pump(tester, _panel());
    expect(_key('shop-review-panel'), findsNothing);

    _server.fail['of'] = ShopProblem.tryAgain;
    await _pump(tester, _panel());
    expect(find.text('Ulasan tidak dapat dimuatkan.'), findsOneWidget);
    _server.fail.clear();
    await _tap(tester, _key('shop-review-retry'));
    expect(_key('shop-review-go'), findsOneWidget);
  });

  testWidgets('butiran kedai pada peta ada ringkasan dan butang ulasan',
      (tester) async {
    _server.others = [_review('r1', rating: 4)];
    await _pump(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: OwnPlaceDetailContent(
            place: OwnDataPlace(
              publicationId: 'p1',
              canonicalId: 'src-1',
              name: 'Warung Pak Mat',
              latitude: 3.2,
              longitude: 101.45,
              businessStatus: 'active',
              halalStatus: 'unknown',
              publishedAt: DateTime(2027),
              reviewed: false,
            ),
          ),
        ),
      ),
    );
    expect(
      find.descendant(
        of: _key('shop-review-summary'),
        matching: find.text('4.0 · 1 ulasan'),
      ),
      findsOneWidget,
    );
    await _tap(tester, _key('shop-review-summary'));
    expect(_key('shop-review-go'), findsOneWidget);
  });

  testWidgets('pentadbir meluluskan atau menolak yang menunggu',
      (tester) async {
    _server.waiting = [
      {
        ..._review('w1', author: 'Zul', proof: 'delivery'),
        'place': 'Kedai Satu',
        'reports': 0,
      },
      {..._review('w2', words: 'Kesat'), 'place': 'Kedai Dua', 'reports': 3},
    ];
    await _pump(tester, const WaitingReviewsScreen());
    expect(find.text('Kedai Satu'), findsOneWidget);
    expect(find.text('Dilaporkan oleh 3 orang'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('waiting-show-w1')));
    expect(_server.sent('decide'), {'id': 'w1', 'show': true});
    expect(find.text('Kedai Satu'), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('waiting-hide-w2')));
    expect(_server.sent('decide'), {'id': 'w2', 'show': false});
    expect(find.text('Tiada ulasan menunggu semakan.'), findsOneWidget);
  });

  test('semua bahasa mempunyai teks yang sama dan tidak kosong', () {
    final all = [
      ShopReviewStrings.ms,
      ShopReviewStrings.en,
      ShopReviewStrings.zh,
      ShopReviewStrings.ta,
    ];
    for (final m in all) {
      expect(m.keys, all.first.keys);
      m.forEach((key, text) {
        expect(text, isNotEmpty);
        expect(text.contains('{n}'), all.first[key]!.contains('{n}'),
            reason: key);
      });
    }
  });

  test('ulasan sendiri dikira oleh pelayan untuk badge', () {
    expect(BadgeSource.reviews.arts, hasLength(1));
    expect(BadgeSource.own.arts.map((a) => a.name),
        containsAll(['lidahJujur', 'sifuSeribu']));
  });

  testWidgets('tiada teks terkeluar dalam empat bahasa, gelap dan besar',
      (tester) async {
    for (final (lang, width, scale, dark) in [
      ('ms', 320.0, 1.0, false),
      ('en', 390.0, 1.3, true),
      ('zh', 320.0, 1.0, true),
      ('ta', 320.0, 1.0, false),
      ('ta', 360.0, 1.3, true),
    ]) {
      for (final state in ['baru', 'tunggu', 'sedia', 'sendiri', 'sorok']) {
        _server = _Server()
          ..others = [
            _review('r1', author: 'Nama Yang Sangat Panjang Sekali Untuk Muat'),
            _review('r2'),
            _review('r3'),
            _review('r4'),
          ]
          ..readyIn =
              switch (state) { 'tunggu' => 290, 'sedia' => 0, _ => null }
          ..mine = state == 'sendiri' || state == 'sorok'
              ? {
                  'rating': 4,
                  'words': 'Sedap',
                  'proof': 'checkin',
                  'status': state == 'sorok' ? 'hidden' : 'waiting',
                }
              : null;
        await _pump(tester, _panel(),
            lang: lang, width: width, scale: scale, dark: dark);
        expect(tester.takeException(), isNull, reason: '$lang $state');
      }
      _server.readyIn = 0;
      await _pump(
        tester,
        const RatingPage(
          args: RatingArgs(
            placeId: 'src-1',
            placeName: 'Restoran Nasi Kandar Yang Panjang Namanya',
            emoji: '',
            cuisine: 'Mamak',
            source: 'checkin',
          ),
        ),
        lang: lang,
        width: width,
        scale: scale,
        dark: dark,
      );
      expect(tester.takeException(), isNull, reason: '$lang borang');
      _server.waiting = [
        {..._review('w1'), 'place': 'Kedai Satu', 'reports': 3},
      ];
      await _pump(tester, const WaitingReviewsScreen(),
          lang: lang, width: width, scale: scale, dark: dark);
      expect(tester.takeException(), isNull, reason: '$lang semakan');
    }
  });
}
