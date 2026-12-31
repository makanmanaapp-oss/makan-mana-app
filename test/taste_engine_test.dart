// Cadangan ikut selera daripada kedai sendiri: tapisan, susunan, ingatan, had
// harian, dan kad yang dileret ke kiri (tak nak) atau ke kanan (profil kedai).
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/localization/own_data_strings.dart';
import 'package:makan_mana/app/router.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/constants/app_constants.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/own_data/taste_shops.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/providers/location_context_provider.dart';
import 'package:makan_mana/core/taste/taste_memory.dart';
import 'package:makan_mana/core/taste/taste_ranker.dart';
import 'package:makan_mana/core/taste/taste_tags.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/home/home_screen.dart';
import 'package:makan_mana/features/profile/extras_screens.dart';
import 'package:makan_mana/features/restaurant/restaurant_detail_screen.dart';
import 'package:makan_mana/features/shop_hours/shop_hours_panel.dart';
import 'package:makan_mana/features/paywall/paywall_screen.dart';
import 'package:makan_mana/features/spin/spin_stage.dart';
import 'package:makan_mana/features/suggestions/suggestion_action_controller.dart';
import 'package:makan_mana/features/suggestions/suggestion_repository.dart';
import 'package:makan_mana/features/suggestions/suggestion_screen.dart';
import 'package:makan_mana/features/suggestions/taste_engine.dart';
import 'package:makan_mana/models/user_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'own_data_fixtures.dart';

const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);
const _off = OwnDataSettings(enabled: false, origin: '', publishableKey: '');

/// Isnin 28 Dis 2026, 7:30 malam di Malaysia.
final _now = DateTime.utc(2026, 12, 28, 11, 30);

Map<String, Object?> _row(String id, List<String> tags,
        {double meters = 400,
        String? name,
        String halal = 'unknown',
        String meal = '',
        Object? hours,
        int total = 9}) =>
    {
      ...ownRow(id),
      'display_name': name ?? 'Kedai $id',
      'branch_name': null,
      'primary_category': 'Restoran',
      'price_range': null,
      'halal_status': halal,
      'review_state': 'source',
      'tags': tags,
      'meal': meal,
      'hours': hours,
      'distance_m': meters,
      'total': total,
    };
TasteShop _shop(String id, List<String> tags,
        {double meters = 400,
        String? name,
        String halal = 'unknown',
        String meal = '',
        Object? hours}) =>
    TasteShop.fromJson(_row(id, tags,
        meters: meters, name: name, halal: halal, meal: meal, hours: hours));

TasteRanker _ranker(TasteProfile p,
        {TasteMemory? memory,
        String mood = 'moodHighRating',
        DateTime? now,
        int seed = 1}) =>
    TasteRanker(p, memory ?? TasteMemory(),
        TasteMoment(now: now ?? _now, mood: mood, radiusKm: 3),
        random: Random(seed));

/// Isnin sahaja, minit buka dan tutup.
List<Object?> _monday(int open, int close) => [
      [
        [open, close]
      ],
      null, null, null, null, null, null, //
    ];

class _Server {
  _Server(this.rows);
  List<Map<String, Object?>> rows;
  int status = 200;
  final asked = <Map<String, dynamic>>[];
  late final client = MockClient((r) async {
    expect(r.url.path, '/rest/v1/rpc/own_data_taste_v1');
    expect(r.headers.containsKey('authorization'), isFalse);
    asked.add(jsonDecode(r.body) as Map<String, dynamic>);
    return http.Response(jsonEncode(rows), status,
        headers: {'content-type': 'application/json; charset=utf-8'});
  });
}

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  List<Override> overrides(_Server server,
          {UserProfile? profile,
          DateTime Function()? clock,
          bool located = true,
          OwnDataSettings settings = _on}) =>
      [
        sharedPreferencesProvider.overrideWithValue(prefs),
        ownDataSettingsProvider.overrideWithValue(settings),
        tasteShopsRepositoryProvider
            .overrideWithValue(TasteShopsRepository(settings, server.client)),
        tasteRandomProvider.overrideWithValue(Random(5)),
        shopHoursClockProvider.overrideWithValue(clock ?? () => _now),
        locationContextProvider.overrideWith((ref) async =>
            LocationRequestContext(
                lat: located ? 3.07331 : null,
                lng: located ? 101.51852 : null,
                radiusMeters: 3000,
                source: 'test')),
        loadedUserProfileProvider.overrideWith(
            (ref) async => profile ?? const UserProfile(uid: 'guest')),
      ];
  ProviderContainer container(_Server server,
      {UserProfile? profile, DateTime Function()? clock, bool located = true}) {
    final c = ProviderContainer(
        overrides: overrides(server,
            profile: profile, clock: clock, located: located));
    addTearDown(c.dispose);
    return c;
  }

  group('tapisan', () {
    test('allergies, halal, diet, avoided food and closed shops are hard rules',
        () {
      void check(TasteProfile p, List<String> tags, bool ok,
          {String halal = 'unknown'}) {
        expect(_ranker(p).suits(_shop('src-1', tags, halal: halal)), ok,
            reason: '${p.allergies} ${p.diets} ${p.avoids} $tags $halal');
      }

      const any = TasteProfile(halalRequired: false);
      check(any, ['nonhalal', 'has_nuts'], true);
      check(const TasteProfile(), ['nonhalal'], false);
      check(const TasteProfile(), ['nonhalal'], true, halal: 'pork_free');
      check(const TasteProfile(), ['malay'], false, halal: 'not_halal');
      check(const TasteProfile(), ['halal_unsure'], true);
      check(const TasteProfile(), ['halal_unsure', 'halal_claimed'], true);
      for (final (allergy, tag) in const [
        ('peanuts', 'has_nuts'),
        ('kacang', 'has_nuts'),
        ('shrimp', 'has_shellfish'),
        ('seafood', 'has_fish'),
        ('dairy', 'has_dairy'),
        ('eggs', 'has_egg'),
        ('gluten', 'has_gluten'),
        ('coconut_milk', 'has_coconut'),
        ('spicy_food', 'spicy'),
      ]) {
        check(TasteProfile(allergies: {allergy}), ['malay', tag], false);
        check(TasteProfile(allergies: {allergy}), ['malay'], true);
      }
      check(const TasteProfile(diets: {'vegetarian'}), ['vegetarian'], true);
      check(const TasteProfile(diets: {'vegetarian'}), ['malay'], false);
      check(const TasteProfile(diets: {'vegan'}), ['vegetarian'], false);
      check(
          const TasteProfile(diets: {'vegan'}), ['vegetarian', 'vegan'], true);
      check(
          const TasteProfile(avoids: {'seafood'}), ['thai', 'seafood'], false);

      bool open(Object? hours) => _ranker(const TasteProfile())
          .suits(_shop('src-1', ['malay'], hours: hours));
      expect(open(null), isTrue);
      expect(open(_monday(600, 1320)), isTrue);
      expect(open(_monday(600, 900)), isFalse);
    });

    test('the profile keeps every allergy it is given, old or new', () {
      final p = TasteProfile.from(
        const UserProfile(
          uid: 'u',
          allergies: ['susu'],
          allergyEntries: [
            {'id': 'peanuts'}
          ],
          dietType: 'Vegetarian',
          halalPreference: false,
          halalPreferenceId: 'halal_preferred',
          spicyPreference: 0,
        ),
        moreAllergies: ['shrimp', 'no_known_allergy'],
      );
      expect(p.blockedTags, {'has_dairy', 'has_nuts', 'has_shellfish'});
      expect(p.allergies, isNot(contains('no_known_allergy')));
      expect((
        p.diets.contains('vegetarian'),
        p.spice,
        p.halalRequired,
        p.halalPreferred
      ), (
        true,
        'none',
        false,
        true
      ));
      expect(
          TasteProfile.from(const UserProfile(uid: 'u')).halalRequired, isTrue);
      for (final tags in kAllergyTags.values) {
        expect(
            tags.every((t) => t.startsWith('has_') || isTasteTag(t)), isTrue);
      }
    });
  });

  group('susunan', () {
    List<String> order(TasteRanker r, List<TasteShop> shops, [int n = 9]) {
      final before = <TasteShop>[];
      for (var i = 0; i < n; i++) {
        final p = r.next(shops, before);
        if (p == null) break;
        before.add(p.shop);
      }
      return [for (final s in before) s.id];
    }

    test('favourites, mood, spice, time and distance move a shop', () {
      const p = TasteProfile(loves: {'thai'}, spice: 'none');
      double s(List<String> tags,
              {TasteProfile p = p,
              String mood = 'moodHighRating',
              double meters = 400,
              Object? hours,
              String meal = '',
              DateTime? now}) =>
          _ranker(p, mood: mood, now: now)
              .score(_shop('src-1', tags,
                  meters: meters, hours: hours, meal: meal))
              .score;
      expect(s(['thai']), greaterThan(s(['malay'])));
      expect(s(['thai']), greaterThan(s(['thai', 'spicy'])));
      expect(s(['malay', 'soupy'], mood: 'moodHujan'),
          greaterThan(s(['malay'], mood: 'moodHujan')));
      expect(s(['malay', 'cheap'], mood: 'moodJimat'),
          greaterThan(s(['malay', 'pricey'], mood: 'moodJimat')));
      expect(s(['malay']), greaterThan(s(['malay'], meters: 9000)));
      // Pengakuan halal membantu mereka yang memerlukannya sahaja.
      expect(s(['malay', 'halal_claimed']), greaterThan(s(['malay'])));
      const any = TasteProfile(halalRequired: false);
      expect(s(['malay', 'halal_claimed', 'halal_jakim']),
          greaterThan(s(['malay', 'halal_claimed'])));
      expect(s(['malay', 'halal_claimed'], p: any), s(['malay'], p: any));
      expect(
          s(['malay'], hours: _monday(600, 1320)), greaterThan(s(['malay'])));
      expect(s(['malay'], hours: _monday(600, 1320)),
          greaterThan(s(['malay'], hours: _monday(600, 1190))),
          reason: 'tutup dalam 20 minit');
      // 11:30 malam: tanpa bukti ia buka, kedai itu turun.
      final late = DateTime.utc(2026, 12, 28, 15, 30);
      expect(s(['malay'], meal: 'type', now: late),
          greaterThan(s(['malay'], now: late) + 0.2));
      // Ais krim pada waktu makan malam, kecuali mood kafe.
      expect(s(['dessert', 'snacks']), lessThan(s(['western'])));
      expect(s(['dessert', 'snacks'], mood: 'moodCafe'),
          greaterThan(s(['western'], mood: 'moodCafe')));
      // Hampir sama dengan kegemaran lebih baik daripada langsung tidak.
      const chinese = TasteProfile(loves: {'chinese'}, halalRequired: false);
      expect(s(['malaysian_chinese'], p: chinese),
          greaterThan(s(['malay'], p: chinese)));
    });

    test('a doubtful kitchen waits until the others are used up', () {
      final shops = [
        _shop('src-ragu', ['chinese', 'halal_unsure'], meters: 50),
        _shop('src-jauh', ['malay'], meters: 2900),
        _shop('src-lain', ['mamak'], meters: 2500),
      ];
      expect(order(_ranker(const TasteProfile()), shops).last, 'src-ragu');
      expect(
          order(_ranker(const TasteProfile(loves: {'chinese'})), shops).first,
          'src-ragu');
      expect(
          order(_ranker(const TasteProfile(halalRequired: false)), shops).first,
          'src-ragu');
    });

    test('cards are mixed, and one is now and then something new', () {
      final shops = [
        for (var i = 0; i < 6; i++)
          _shop('src-t$i', ['thai'], name: 'Siam $i x'),
        for (var i = 0; i < 6; i++)
          _shop('src-m$i', ['malay'], name: 'Mak $i x'),
      ];
      List<String> kinds(TasteProfile p) =>
          [for (final id in order(_ranker(p), shops, 6)) id[4]];
      expect(kinds(const TasteProfile(loves: {'thai'})).take(4),
          everyElement('t'));
      expect(kinds(const TasteProfile(loves: {'thai'}))[4], 'm');
      expect(
          kinds(
              const TasteProfile(loves: {'thai'}, discovery: 'familiar_only')),
          everyElement('t'));
      final r = _ranker(const TasteProfile(loves: {'thai'}));
      final before = [for (var i = 0; i < 4; i++) shops[i]];
      expect(r.next(shops, before)!.reasons.first, 'tasteReasonNew');
      // Tanpa kegemaran, jenis yang sama tidak berturut-turut.
      final plain = kinds(const TasteProfile());
      expect(plain.toSet(), {'t', 'm'});
      expect(plain.take(3).toSet().length, 2);
    });

    test('what is sent to the server says nothing about allergies or halal',
        () {
      final memory = TasteMemory()..like('x', {'arab', 'has_nuts'}, _now);
      final wanted = TasteRanker.wanted(
        const TasteProfile(
            loves: {'thai', 'custom:rahsia'},
            curious: {'korean'},
            flavours: {'soupy'},
            allergies: {'peanuts'},
            avoids: {'indian'}),
        memory,
        TasteMoment(now: _now, mood: 'moodJimat', radiusKm: 3),
      );
      expect(wanted, ['thai', 'cheap', 'arab', 'korean', 'soupy']);
      expect(wanted.every(isTasteTag), isTrue);
    });
  });

  group('ingatan', () {
    test('it learns slowly, forgets slowly, and survives a restart', () {
      final m = TasteMemory();
      m.reject('a', {'cafe', 'has_dairy'}, _now);
      expect(m.leaning('cafe', _now), inInclusiveRange(-0.2, -0.05));
      expect(m.leaning('has_dairy', _now), 0);
      for (var i = 0; i < 8; i++) {
        m.reject('k$i', {'cafe'}, _now);
        m.like('b$i', {'arab'}, _now);
      }
      expect(m.disliked(_now), ['cafe']);
      expect(m.liked(_now), ['arab']);
      final later = _now.add(const Duration(days: 200));
      expect(m.leaning('arab', later), lessThan(m.leaning('arab', _now) / 3));
      final back = TasteMemory.decode(m.encode());
      expect(
          back.leaning('cafe', _now), closeTo(m.leaning('cafe', _now), 0.01));
      expect(back.restingUntil('a', _now)!.toUtc(), m.restingUntil('a', _now));
      expect(back.likedShop('b1'), isTrue);
      expect(TasteMemory.decode('rosak').isEmpty, isTrue);
      expect(TasteMemory.decode('{"v":2}').isEmpty, isTrue);
    });

    test('a shop rests for 26 hours, longer for some reasons', () {
      final m = TasteMemory();
      Duration rest(String id) => m.restingUntil(id, _now)!.difference(_now);
      m.shown('s', _now);
      expect(rest('s'), const Duration(hours: 26));
      expect(m.restingUntil('s', _now.add(const Duration(hours: 27))), isNull);
      m.reject('a', {'malay'}, _now, reason: 'recently_ate');
      m.reject('b', {'malay'}, _now, reason: 'halal_uncertain');
      m.reject('c', {'malay'}, _now, reason: 'too_far');
      expect(
          (rest('a').inDays, rest('b').inDays, rest('c').inHours), (3, 90, 26));
      expect(m.leaning('malay', _now), 0,
          reason: 'sebab itu bukan tentang jenis makanan');
      expect(m.stayClose, 0.25);
      for (var i = 0; i < 3; i++) {
        m.reject('d', {'malay'}, _now);
      }
      expect(rest('d').inDays, 30);
      m.reject('e', {}, _now, reason: 'too_expensive');
      expect(m.leaning('pricey', _now), lessThan(0));
    });

    test('a very long history stays small and keeps the resting shops', () {
      final m = TasteMemory();
      for (var i = 0; i < 3000; i++) {
        m.shown('src-$i', _now.add(Duration(minutes: i)));
      }
      expect(m.encode().length, lessThan(90000));
      expect(
          m.restingUntil('src-2999', _now.add(const Duration(minutes: 2999))),
          isNotNull);
    });
  });

  test('the reader sends rounded places and refuses broken answers', () async {
    final server = _Server([
      _row('src-1', ['thai'],
          meal: 'type', hours: _monday(600, 1320), total: 77)
    ]);
    final repo = TasteShopsRepository(_on, server.client);
    final pool = await repo.near(3.07349, 101.51851,
        radiusMeters: 3000, wanted: ['thai'], meal: MealTime.night, seed: 'x');
    expect(server.asked.single, {
      'p_lat': 3.073,
      'p_lng': 101.519,
      'p_radius_m': 3000,
      'p_want': ['thai'],
      'p_meal': 'night',
      'p_seed': 'x',
      'p_limit': 240,
    });
    expect(pool.total, 77);
    final s = pool.shops.single;
    expect((s.suitsMeal, s.openAt(_now)), (true, true));
    expect(s.tags, {'thai'});
    Future<void> fails(Map<String, Object?> change) async {
      server.rows = [
        {..._row('src-1', []), ...change}
      ];
      await expectLater(repo.near(3, 101, radiusMeters: 3000),
          throwsA(isA<OwnDataException>()));
    }

    await fails({'tags': null});
    await fails({'distance_m': -1});
    await fails({'total': 'x'});
    await fails({'hours': 'x'});
    server
      ..rows = []
      ..status = 500;
    await expectLater(repo.near(3, 101, radiusMeters: 3000),
        throwsA(isA<OwnDataException>()));
    expect(
        () => TasteShopsRepository(_off, server.client)
            .near(3, 101, radiusMeters: 3000),
        throwsA(isA<OwnDataException>()));
  });

  test('one slow answer from a resting server is asked again, once', () async {
    var calls = 0, failures = 1;
    final repo = TasteShopsRepository(
        _on,
        MockClient((r) async => http.Response(
            jsonEncode([
              _row('src-1', ['malay'])
            ]),
            ++calls <= failures ? 500 : 200,
            headers: {'content-type': 'application/json; charset=utf-8'})));
    final pool = await repo.near(3, 101, radiusMeters: 3000);
    expect((pool.shops.single.id, calls), ('src-1', 2));
    (calls, failures) = (0, 9);
    await expectLater(repo.near(3, 101, radiusMeters: 3000),
        throwsA(isA<OwnDataException>()));
    expect(calls, 2);
  });

  group('spin', () {
    List<Map<String, Object?>> some(int n) => [
          for (var i = 0; i < n; i++)
            _row('src-$i', [if (i.isEven) 'thai' else 'malay'],
                name: 'Nama$i Kedai$i', total: n)
        ];

    test('three free spins a day; swiping does not use them', () async {
      final server = _Server(some(100)), c = container(server);
      final spin = c.read(spinControllerProvider);
      final cards = c.read(suggestionActionControllerProvider.notifier);
      final seen = <String>{};
      for (var i = 1; i <= 3; i++) {
        final out = await spin.spin(mood: 'moodLapar');
        expect(out.place, isNotNull);
        cards.beginFromSpin(out.place!, deck: spin.deck);
        for (var k = 0; k < 4; k++) {
          expect(
              seen.add(
                  c.read(suggestionActionControllerProvider).place!.placeId),
              isTrue,
              reason: 'kedai yang sama tidak diulang');
          await cards.rejectWithReason('swipe');
        }
        expect((await c.read(dailyUsageProvider.future)).spinUsed, i);
        c.invalidate(dailyUsageProvider);
      }
      expect((await spin.spin()).blocked, isTrue);
      expect(server.asked.first['p_want'], contains('rice'));
    });

    test('each empty result has its own reason and costs no spin', () async {
      Future<TasteProblem?> why(ProviderContainer c) async {
        final out = await c.read(spinControllerProvider).spin();
        expect((await c.read(dailyUsageProvider.future)).spinUsed, 0);
        expect(
            (out.place, out.blocked, out.hasNoSuggestion), (null, false, true));
        return out.problem;
      }

      expect(await why(container(_Server([]))), TasteProblem.empty);
      expect(await why(container(_Server([]), located: false)),
          TasteProblem.noLocation);
      expect(await why(container(_Server([])..status = 503)),
          TasteProblem.unavailable);
      expect(
          await why(container(_Server([
            _row('src-1', ['nonhalal'])
          ]))),
          TasteProblem.noneSuit);
      final c = container(_Server([
        _row('src-1', ['malay'], total: 1)
      ]));
      c.read(tasteEngineProvider).memory.shown('src-1', _now);
      expect(await why(c), TasteProblem.allSeen);
      for (final p in TasteProblem.values) {
        expect(AppLocalizations(const Locale('ms')).t(p.textKey),
            isNot(p.textKey));
      }
    });

    test('a crowded area is read again when most of it was already seen',
        () async {
      final server = _Server(some(20)..forEach((r) => r['total'] = 500));
      final c = container(server);
      for (var i = 0; i < 15; i++) {
        c.read(tasteEngineProvider).memory.shown('src-$i', _now);
      }
      expect((await c.read(spinControllerProvider).spin()).place, isNotNull);
      expect(server.asked, hasLength(2));
      expect(server.asked[0]['p_seed'], isNot(server.asked[1]['p_seed']));
    });

    test('names shown while spinning are only shops that suit the user',
        () async {
      final server = _Server([
        for (var i = 0; i < 30; i++)
          _row('src-$i', [i.isEven ? 'rice' : 'seafood'], name: 'Kedai$i'),
      ]);
      final c = container(server,
          profile: const UserProfile(uid: 'guest', allergies: ['seafood']));
      final spin = c.read(spinControllerProvider);
      final out = await spin.spin();
      final others = spin.deck!.others(out.place!.placeId, 7);
      expect(others, hasLength(7));
      final names = {for (final o in others) o.name};
      expect(names, hasLength(7));
      expect(names, isNot(contains(out.place!.name)));
      for (final name in names) {
        expect(int.parse(name.substring(5)).isEven, isTrue, reason: name);
      }
    });

    test('a spin that was walked out of finishes before the next one',
        () async {
      final c = container(_Server(some(60)));
      final spin = c.read(spinControllerProvider);
      final both = await Future.wait([spin.spin(), spin.spin()]);
      expect(both.map((o) => o.place!.placeId).toSet(), hasLength(2));
      expect((await c.read(dailyUsageProvider.future)).spinUsed, 2);
    });

    test('a deck has 15 cards at most, and the next day shops may return',
        () async {
      var now = _now;
      final c = container(_Server(some(40)), clock: () => now);
      final spin = c.read(spinControllerProvider);
      final cards = c.read(suggestionActionControllerProvider.notifier);
      final out = await spin.spin();
      cards.beginFromSpin(out.place!, deck: spin.deck);
      var n = 1;
      while (!c.read(suggestionActionControllerProvider).noMore) {
        await cards.rejectWithReason('swipe');
        n++;
      }
      expect(n - 1, TasteEngine.spinCards);
      final m = c.read(tasteEngineProvider).memory;
      expect(m.restingUntil(out.place!.placeId, now), isNotNull);
      now = now.add(const Duration(hours: 27));
      expect(m.restingUntil(out.place!.placeId, now), isNull);
    });

    test('undo brings the card back and forgets the rejection', () async {
      final c = container(_Server(some(20)));
      final spin = c.read(spinControllerProvider);
      final cards = c.read(suggestionActionControllerProvider.notifier);
      SuggestionActionState s() => c.read(suggestionActionControllerProvider);
      final m = c.read(tasteEngineProvider).memory;
      cards.beginFromSpin((await spin.spin()).place!, deck: spin.deck);
      final first = s().place!, second = s().upNext!;
      await cards.rejectWithReason('swipe');
      expect((s().place!.placeId, s().previous!.placeId),
          (second.placeId, first.placeId));
      expect(m.isEmpty, isFalse);
      cards.undoReject();
      expect((s().place!.placeId, s().upNext!.placeId, s().previous),
          (first.placeId, second.placeId, null));
      expect(m.disliked(_now, over: 0), isEmpty);
      expect(m.restingUntil(second.placeId, _now), isNull);
      // Sebab menggantikan kesan leretan biasa.
      await cards.rejectWithReason('swipe');
      cards.explainReject('recently_ate');
      expect(m.disliked(_now, over: 0), isEmpty);
      expect(m.restingUntil(first.placeId, _now)!.difference(_now).inDays, 3);
      expect(m.restingUntil(second.placeId, _now), isNotNull);
      expect(s().previous, isNull);
    });

    test('eating there is kept in history and teaches the most', () async {
      final c = container(_Server(some(20)));
      final spin = c.read(spinControllerProvider);
      final cards = c.read(suggestionActionControllerProvider.notifier);
      final place = (await spin.spin()).place!;
      cards.beginFromSpin(place, deck: spin.deck);
      cards.like();
      cards.like();
      final m = c.read(tasteEngineProvider).memory;
      final kind = m.liked(_now, over: 0).first, before = m.leaning(kind, _now);
      expect(before, closeTo(1 / 3.5, 0.001), reason: 'suka dikira sekali');
      expect(await cards.accept(), isTrue);
      expect(m.leaning(kind, _now), greaterThan(before));
      expect(m.ateAt(place.placeId, _now.subtract(const Duration(days: 1))),
          isTrue);
      final meals = await c.read(mealRepositoryProvider).watchMeals('').first;
      expect(meals.single.placeId, place.placeId);
      // Disimpan: enjin baru membaca ingatan yang sama.
      final again = container(_Server([]));
      expect(again.read(tasteEngineProvider).memory.likedShop(place.placeId),
          isTrue);
      await again.read(tasteEngineProvider).forget();
      expect(prefs.getString('tasteMemory_guest'), isNull);
    });
  });

  test('Home and the nearby list read the same shops', () async {
    final server = _Server([
      _row('src-jauh', ['thai'], meters: 2800),
      _row('src-dekat', ['thai'], meters: 100),
      _row('src-babi', ['nonhalal'], meters: 10),
    ]);
    final c = container(server,
        profile: const UserProfile(uid: 'g', favoriteCuisines: ['thai']));
    final home = await c.read(homeSuggestionProvider.future);
    expect(home.primary!.placeId, isNot('src-babi'));
    expect(home.primary!.matchReasonKeys.first, 'tasteReasonFavourite');
    expect(home.primary!.negativeSignals,
        containsAll(['halal_status_unknown', 'hours_unverified']));
    final claimed = await container(_Server([
      _row('src-kata', ['thai', 'halal_claimed'])
    ])).read(homeSuggestionProvider.future);
    expect(claimed.primary!.negativeSignals, contains('halal_claimed_only'));
    final listed = await container(_Server([
      _row('src-sijil', ['thai', 'halal_claimed', 'halal_jakim'])
    ])).read(homeSuggestionProvider.future);
    expect(
        listed.primary!.negativeSignals,
        isNot(anyOf(contains('halal_claimed_only'),
            contains('halal_status_unknown'))));
    final near = await c.read(nearbyPlacesProvider.future);
    expect([for (final p in near.places) p.placeId], ['src-dekat', 'src-jauh']);
    expect(server.asked, hasLength(1), reason: 'bacaan yang sama digunakan');
    expect(prefs.getString('tasteMemory_guest'), isNull,
        reason: 'Home tidak dikira sebagai sudah ditunjuk');
    final down = container(_Server([])..status = 500);
    expect(
        (await down.read(homeSuggestionProvider.future)).isUnavailable, isTrue);
    expect(
        (await down.read(nearbyPlacesProvider.future)).isUnavailable, isTrue);
  });

  group('kad', () {
    late _Server server;
    late List<String> opened;
    setUp(() {
      opened = [];
      server = _Server([
        for (var i = 0; i < 12; i++)
          _row('src-$i', [if (i.isEven) 'thai' else 'malay', 'spicy'],
              name: 'Kedai Panjang Nombor$i Seksyen ${i + 1} Shah Alam')
      ]);
    });

    Future<ProviderContainer> open(WidgetTester t,
        {Size size = const Size(412, 892),
        double scale = 1,
        Locale locale = const Locale('ms'),
        bool spin = true}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final c = container(server);
      await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          locale: locale,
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
              child: child!),
          routerConfig: GoRouter(routes: [
            GoRoute(
                path: '/',
                builder: (context, _) => Scaffold(
                    body: TextButton(
                        onPressed: () => context.push('/s'),
                        child: const Text('mula')))),
            GoRoute(path: '/s', builder: (_, __) => const SuggestionScreen()),
            GoRoute(
                path: '/restaurant/:id',
                builder: (_, state) {
                  opened.add(state.pathParameters['id']!);
                  return Scaffold(appBar: AppBar(), body: const Text('profil'));
                }),
          ]),
        ),
      ));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        final controller = c.read(spinControllerProvider);
        final out = await controller.spin();
        c
            .read(suggestionActionControllerProvider.notifier)
            .beginFromSpin(out.place!, deck: spin ? controller.deck : null);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await t.tap(find.text('mula'));
      await t.pumpAndSettle();
      return c;
    }

    String current(ProviderContainer c) =>
        c.read(suggestionActionControllerProvider).place!.placeId;
    Finder title(ProviderContainer c) =>
        find.text(c.read(suggestionActionControllerProvider).place!.name);
    Finder key(String k) => find.byKey(Key(k));

    testWidgets('left brings the next shop, right opens the shop page',
        (t) async {
      final c = await open(t);
      final first = current(c);
      final next = c.read(suggestionActionControllerProvider).upNext!.placeId;
      expect(find.text('Belum disahkan'), findsWidgets);

      // Tarikan pendek tidak dikira.
      await t.drag(title(c).first, const Offset(-60, 0));
      await t.pumpAndSettle();
      expect(current(c), first);

      await t.drag(title(c).first, const Offset(-220, 0));
      await t.pumpAndSettle();
      expect(current(c), next);
      expect(opened, isEmpty);
      final m = c.read(tasteEngineProvider).memory;
      expect(m.disliked(_now, over: 0), contains('spicy'));

      await t.drag(title(c).first, const Offset(220, 0));
      await t.pumpAndSettle();
      expect(opened.last, next);
      expect(m.likedShop(next), isTrue);
      Navigator.of(t.element(find.text('profil'))).pop();
      await t.pumpAndSettle();
      expect(current(c), next, reason: 'kad yang sama menunggu');
      expect(title(c), findsOneWidget);

      // Sentapan pantas pun dikira.
      await t.fling(title(c).first, const Offset(-80, 0), 1500);
      await t.pumpAndSettle();
      expect(current(c), isNot(next));
    });

    testWidgets('a vertical drag scrolls the card and never decides',
        (t) async {
      final c = await open(t, size: const Size(320, 640), scale: 1.3);
      final first = current(c);
      await t.drag(title(c).first, const Offset(20, -200));
      await t.pumpAndSettle();
      expect((current(c), opened.length), (first, 0));
    });

    testWidgets('the buttons do the same, with undo and a reason', (t) async {
      final c = await open(t);
      final first = current(c);
      expect(
          t
              .widget<IconButton>(find.descendant(
                  of: key('swipe-undo'), matching: find.byType(IconButton)))
              .onPressed,
          isNull);
      await t.tap(key('swipe-no'));
      await t.pumpAndSettle();
      expect(current(c), isNot(first));
      await t.tap(key('swipe-undo'));
      await t.pumpAndSettle();
      expect(current(c), first);

      await t.tap(key('swipe-no'));
      await t.pumpAndSettle();
      await t.tap(key('swipe-why'));
      await t.pumpAndSettle();
      final l = AppLocalizations(const Locale('ms'));
      expect(find.text(l.t('suggestAnother')), findsNothing);
      await t.tap(find.text(l.t('tooFar')));
      await t.pumpAndSettle();
      expect(c.read(tasteEngineProvider).memory.stayClose, 0.25);
      expect(key('swipe-why'), findsNothing);

      final now = current(c);
      await t.tap(key('swipe-yes'));
      await t.pumpAndSettle();
      expect(opened.last, now);
    });

    testWidgets('the last card says so and can still be brought back',
        (t) async {
      server.rows = server.rows.take(2).toList();
      final c = await open(t);
      await t.tap(key('swipe-no'));
      await t.pumpAndSettle();
      final last = current(c);
      await t.tap(key('swipe-no'));
      await t.pumpAndSettle();
      final l = AppLocalizations(const Locale('ms'));
      expect(find.text(l.t('noMoreSuggestions')), findsOneWidget);
      await t.tap(key('swipe-undo-last'));
      await t.pumpAndSettle();
      expect(current(c), last);
      expect(title(c), findsOneWidget);
    });

    testWidgets('eating here saves the meal and closes the card', (t) async {
      final c = await open(t);
      final id = current(c);
      await t.tap(find.text('Jom makan sini'));
      await t.pumpAndSettle();
      expect(find.text('mula'), findsOneWidget);
      expect(
          (await c.read(mealRepositoryProvider).watchMeals('').first)
              .single
              .placeId,
          id);
    });

    testWidgets('a card opened from a list also has shops behind it',
        (t) async {
      final c = await open(t, spin: false);
      expect(c.read(suggestionActionControllerProvider).upNext, isNotNull);
      final first = current(c);
      await t.tap(key('swipe-no'));
      await t.pumpAndSettle();
      expect(current(c), isNot(first));
    });

    for (final (size, scale, locale) in const [
      (Size(320, 568), 1.0, 'ms'),
      (Size(320, 640), 1.6, 'ta'),
      (Size(360, 740), 1.3, 'en'),
      (Size(412, 892), 1.0, 'zh'),
      (Size(740, 360), 1.0, 'ms'),
      (Size(800, 1200), 1.0, 'ms'),
    ]) {
      testWidgets('fits ${size.width}x${size.height} x$scale $locale',
          (t) async {
        final c =
            await open(t, size: size, scale: scale, locale: Locale(locale));
        expect(t.takeException(), isNull);
        await t.ensureVisible(key('swipe-no'));
        await t.tap(key('swipe-no'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(title(c), findsOneWidget);
      });
    }

    testWidgets('a phone set to reduce motion still swipes', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final c = await open(t);
      final first = current(c);
      await t.drag(title(c).first, const Offset(-220, 0));
      await t.pump();
      expect(current(c), isNot(first));
    });
  });

  testWidgets('the real app: spin button, card, swipe right, real shop page',
      (t) async {
    t.view.physicalSize = const Size(412, 892);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final server = _Server([
      for (var i = 0; i < 12; i++) _row('src-$i', ['malay'], name: 'Kedai$i'),
    ]);
    final shops = FakeOwnDataRepository();
    final c = ProviderContainer(overrides: [
      ...overrides(server),
      ownDataRepositoryProvider.overrideWithValue(shops),
      // Tiada Google Play di sini: skrin Plus dibuka tanpa aliran belian.
      purchaseResultsProvider.overrideWith((ref) => const Stream.empty()),
    ]);
    addTearDown(c.dispose);
    final router = c.read(routerProvider)..go(RoutePaths.home);
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp.router(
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
    Future<void> settle([int n = 12]) async {
      for (var i = 0; i < n; i++) {
        // Jawapan rangkaian tiruan tiba dalam masa sebenar.
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        await t.pump(const Duration(milliseconds: 250));
      }
    }

    await settle();
    expect(find.byType(HomeScreen), findsOneWidget);
    final l = AppLocalizations(const Locale('ms'));
    await t.tap(find.bySemanticsLabel(l.t('spinShort')).last);
    await settle(16);
    expect(find.byType(SuggestionScreen), findsOneWidget);
    SuggestionActionState s() => c.read(suggestionActionControllerProvider);
    expect((s().swipe, s().origin, s().upNext != null),
        (true, SuggestionOrigin.spin, true));

    await t.drag(find.text(s().place!.name).first, const Offset(-240, 0));
    await settle(4);
    final liked = s().place!;
    await t.drag(find.text(liked.name).first, const Offset(240, 0));
    await settle(6);
    expect(find.byType(RestaurantDetailScreen), findsOneWidget);
    // Terus dari kad, tanpa menunggu bacaan kedua.
    expect(shops.detailCalls, isEmpty);
    expect(find.text(liked.name), findsWidgets);
    expect(find.text('Synthetic test address'), findsWidgets);
    router.pop();
    await settle(4);
    expect(find.byType(RestaurantDetailScreen), findsNothing);
    expect(s().place!.placeId, liked.placeId);
    expect((await c.read(dailyUsageProvider.future)).spinUsed, 1);

    // Had habis: terus ke skrin Plus, tanpa pentas yang memutar sia-sia.
    router.pop();
    await settle(4);
    for (var i = 0; i < 2; i++) {
      await c.read(usageRepositoryProvider).incrementSpin('', 'free');
    }
    c.invalidate(dailyUsageProvider);
    await settle(2);
    expect(c.read(dailyUsageProvider).value!.canSpin, isFalse);
    // Dua ketikan pantas membuka satu skrin Plus sahaja.
    await t.tap(find.bySemanticsLabel(l.t('spinShort')).last);
    await t.tap(find.bySemanticsLabel(l.t('spinShort')).last);
    var staged = false;
    for (var i = 0; i < 12; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 60));
      staged = staged || find.byType(SpinStage).evaluate().isNotEmpty;
    }
    expect(staged, isFalse);
    expect(find.byType(PaywallScreen, skipOffstage: false), findsOneWidget);

    // Pautan yang tidak wujud: mesej biasa dan jalan pulang.
    router.go('/tiada-halaman-ini');
    await settle(3);
    expect(find.text(l.t('pageLost')), findsOneWidget);
    expect(find.textContaining('GoException'), findsNothing);
    await t.tap(find.text(l.t('backHome')));
    await settle(4);
    expect(find.byType(HomeScreen), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await settle(8);
  });

  testWidgets('what was learned can be read and cleared', (t) async {
    final c = container(_Server([]));
    final m = c.read(tasteEngineProvider).memory;
    for (var i = 0; i < 4; i++) {
      m.like('a$i', {'thai', 'soupy', 'rice'}, _now);
      m.reject('b$i', {'cafe'}, _now);
      m.reject('c$i', {'cafe'}, _now);
    }
    await prefs.setString('tasteMemory_guest', m.encode());
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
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
        home: const FoodMemoryScreen(),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('Thai'), findsOneWidget);
    expect(find.text(OwnDataStrings.ms['tasteMemoryLess']!), findsOneWidget);
    await t.tap(find.byIcon(Icons.delete_outline));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(
        TextButton, AppLocalizations(const Locale('ms')).t('fmReset')));
    await t.pumpAndSettle();
    expect(find.text('Thai'), findsNothing);
    expect(prefs.getString('tasteMemory_guest'), isNull);
  });
}
