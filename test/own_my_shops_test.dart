// "Kedai saya" dalam Supabase: simpan, pernah pergi, pautan dan syor.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/own_data/shop_submission.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/saved_places/own_my_shops.dart';
import 'package:makan_mana/core/saved_places/saved_places.dart';
import 'package:makan_mana/core/vouches/place_vouch.dart';
import 'package:makan_mana/features/explore/own_data/own_data_map_providers.dart';
import 'package:makan_mana/features/saved_places/saved_places_providers.dart';
import 'package:makan_mana/features/social/checkin_place_service.dart';
import 'package:makan_mana/features/vouches/place_vouch_panel.dart';

import 'own_data_fixtures.dart';

const _on = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);
const _url = 'https://maps.app.goo.gl/AbC123';

String _token(String uid) => 'x.${base64Url.encode(utf8.encode(jsonEncode({
          'sub': uid
        }))).replaceAll('=', '')}.y';

/// Pelayan dengan peraturan ringkas yang sama seperti own_data_mine_v1.
class _Server {
  final asked = <Map<String, dynamic>>[];
  final shops = <String, Map<String, Object?>>{};
  final links = <String, Map<String, Object?>>{};
  final hold = <Completer<void>>[];
  int status = 200;
  Object? odd;

  late final client = MockClient((r) async {
    expect(r.url.toString(),
        'https://fixture.supabase.co/functions/v1/kedai-saya');
    expect(r.headers['authorization'], startsWith('Bearer x.'));
    final body = jsonDecode(r.body) as Map<String, dynamic>;
    asked.add(body);
    final item = body['item'] as Map<String, dynamic>, id = item['id'];
    if (status != 200) return http.Response('{}', status);
    var added = true;
    const at = '2027-01-04T01:02:03+00:00';
    switch (body['action']) {
      case 'save':
        added = shops[id]?['saved_at'] == null;
        shops[id as String] = {
          'id': id,
          'name': 'Kedai $id',
          'branch': null,
          'visited_at': shops[id]?['visited_at'],
          'saved_at': at,
        };
      case 'unsave':
        shops.remove(id);
      case 'visit':
        shops[id]!['visited_at'] = at;
      case 'link':
        final key = PastedLink.idFor(item['url'] as String);
        links[key] = {'id': key, 'url': item['url'], 'saved_at': at};
      case 'match':
        links[id]!.addAll({'place_id': item['place_id'], 'name': 'Padan'});
      case 'vouch' || 'vouches' || 'unvouch':
        return http.Response(
          jsonEncode({
            'mine': body['action'] == 'vouch' ? item : null,
            'stats': {
              'up': 3,
              'down': 1,
              'tags': {'tasty': 2}
            },
          }),
          200,
        );
    }
    // Diambil sebelum menunggu: jawapan mencerminkan saat permintaan sampai.
    final answer = jsonEncode(odd ??
        {
          'shops': shops.values.toList(),
          'links': links.values.toList(),
          'added': added,
        });
    if (hold.isNotEmpty) await hold.removeAt(0).future;
    return http.Response(answer, 200);
  });

  List<Object?> get actions => [for (final a in asked) a['action']];
}

Matcher _fails(ShopProblem problem) =>
    throwsA(isA<ShopException>().having((e) => e.problem, 'problem', problem));

void main() {
  late _Server server;
  String? token;
  late OwnMyShops shops;
  setUp(() {
    server = _Server();
    token = _token('a');
    shops = OwnMyShops(_on, server.client, () async => token);
    addTearDown(shops.dispose);
  });

  test('one read feeds every list, and each change updates them', () async {
    final outlets = <List<String>>[], visits = <Set<String>>[];
    final links = <List<SavedLink>>[];
    final subs = [
      shops
          .outlets('a')
          .listen((v) => outlets.add([for (final o in v) o.canonicalId])),
      shops.visited('a').listen(visits.add),
      shops.links('a').listen(links.add),
    ];
    await pumpEventQueue();
    expect(server.actions, ['list']);
    expect(outlets, [isEmpty]);
    expect(visits, [isEmpty]);
    expect(links, [isEmpty]);

    expect(await shops.saveOutlet('a', ownPlace('PLC-A')), SaveOutcome.saved);
    expect(await shops.saveOutlet('a', ownPlace('PLC-A')),
        SaveOutcome.alreadySaved);
    await shops.setVisited(
        'a', const SavedOutlet(canonicalId: 'PLC-A', name: 'Kedai'), true);
    await pumpEventQueue();
    expect(outlets.last, ['PLC-A']);
    expect(visits.last, {'PLC-A'});

    expect(await shops.saveLink('a', _url), SaveOutcome.saved);
    await shops.matchLink('a', PastedLink.idFor(_url), ownPlace('PLC-B'));
    await pumpEventQueue();
    expect(links.last.single.matchedCanonicalId, 'PLC-B');
    expect(links.last.single.savedAt, isNotNull);
    expect(server.asked.last['item'],
        {'id': PastedLink.idFor(_url), 'place_id': 'PLC-B'});

    await shops.removeOutlet('a', 'PLC-A');
    await pumpEventQueue();
    expect(outlets.last, isEmpty);
    for (final sub in subs) {
      await sub.cancel();
    }
  });

  test('a slow list cannot undo a save made after it', () async {
    final first = Completer<void>();
    server.hold.add(first);
    final seen = <int>[];
    final sub = shops.outlets('a').listen((v) => seen.add(v.length));
    await pumpEventQueue();
    final save = shops.saveOutlet('a', ownPlace('PLC-A'));
    await pumpEventQueue();
    expect(server.actions, ['list'], reason: 'the save waits its turn');
    first.complete();
    await save;
    await pumpEventQueue();
    expect(seen, [0, 1]);
    await sub.cancel();
  });

  test('nothing is sent unless the sign-in belongs to that account', () async {
    for (final t in [null, '', 'bukan-token', _token('b')]) {
      token = t;
      await expectLater(
          shops.saveOutlet('a', ownPlace('PLC-A')), _fails(ShopProblem.signIn));
      await expectLater(shops.read('a', 'PLC-A'), _fails(ShopProblem.signIn));
    }
    expect(server.asked, isEmpty);
  });

  test('one account never receives the list of another', () async {
    await shops.saveOutlet('a', ownPlace('PLC-A'));
    server.shops.clear();
    token = _token('b');
    final seen = <List<SavedOutlet>>[];
    final sub = shops.outlets('b').listen(seen.add);
    await pumpEventQueue();
    expect(seen.single, isEmpty);
    await sub.cancel();
  });

  test('refusals and odd answers are errors, and saving works afterwards',
      () async {
    for (final (status, problem) in [
      (400, ShopProblem.invalid),
      (401, ShopProblem.signIn),
      (403, ShopProblem.blocked),
      (404, ShopProblem.unavailable),
      (429, ShopProblem.limit),
      (503, ShopProblem.tryAgain),
    ]) {
      server.status = status;
      await expectLater(
          shops.saveOutlet('a', ownPlace('PLC-A')), _fails(problem));
    }
    server.status = 200;
    for (final odd in [
      <Object?>[],
      <String, Object?>{},
      {'shops': 1, 'links': <Object?>[]}
    ]) {
      server.odd = odd;
      await expectLater(shops.saveOutlet('a', ownPlace('PLC-A')),
          _fails(ShopProblem.tryAgain));
    }
    server.odd = null;
    expect(await shops.saveOutlet('a', ownPlace('PLC-B')), SaveOutcome.saved);
  });

  test('a list that cannot be read is an error, not an empty list', () async {
    server.status = 503;
    final events = <Object>[];
    final sub = shops.outlets('a').listen(events.add, onError: events.add);
    await pumpEventQueue();
    expect(events.single, isA<ShopException>());
    // Sambungan pulih: aliran yang sama terus hidup.
    server.status = 200;
    await shops.saveOutlet('a', ownPlace('PLC-A'));
    await pumpEventQueue();
    expect(events.last, hasLength(1));
    await sub.cancel();
  });

  test('recommendations', () async {
    final sent = await shops.set('a', 'src-1',
        const PlaceVouch(recommend: true, tags: {VouchTag.tasty}));
    expect(server.asked.single, {
      'action': 'vouch',
      'item': {
        'id': 'src-1',
        'recommend': true,
        'tags': ['tasty']
      },
    });
    expect(sent.mine!.tags, {VouchTag.tasty});
    expect((sent.stats.up, sent.stats.down), (3, 1));
    expect((await shops.set('a', 'src-1', null)).mine, isNull);
    expect((await shops.read('a', 'src-1')).stats.total, 4);
    expect(server.actions, ['vouch', 'unvouch', 'vouches']);
  });

  test('used for everything only when own data is on and Firebase is ready',
      () {
    for (final (on, ready) in [(true, true), (false, true), (true, false)]) {
      final c = ProviderContainer(overrides: [
        ownDataSettingsProvider.overrideWithValue(on
            ? _on
            : const OwnDataSettings(
                enabled: false, origin: '', publishableKey: '')),
        firebaseReadyProvider.overrideWithValue(ready),
      ]);
      addTearDown(c.dispose);
      final own = c.read(ownMyShopsProvider);
      expect(own, on && ready ? isNotNull : isNull);
      if (own != null) {
        expect(c.read(savedPlacesStoreProvider), same(own));
        expect(c.read(visitedPlacesStoreProvider), same(own));
        expect(c.read(placeVouchRepositoryProvider), same(own));
      }
    }
  });

  group('check-in search', () {
    Map<String, Object?> row(String id, {String? branch, String? address}) => {
          'canonical_place_id': id,
          'display_name': 'Burger Abang',
          'branch_name': branch,
          'address': address,
          'latitude': 3.2,
          'longitude': 101.4,
          'review_state': id.startsWith('src-') ? 'source' : 'reviewed',
        };

    test('asks our own Supabase, nearest first when the phone knows', () async {
      final bodies = <Object?>[];
      final service = CheckinPlaceService(_on, client: MockClient((r) async {
        expect(r.url.path, '/rest/v1/rpc/own_data_nearby_v1');
        expect(r.headers['authorization'], isNull);
        bodies.add(jsonDecode(r.body));
        return http.Response(
          jsonEncode([
            row('PLC-A', branch: 'Bangi', address: 'Jalan 1'),
            row('src-1'),
            {'display_name': 'tanpa id'},
          ]),
          200,
        );
      }));
      final found = await service
          .search('  burger ', near: (latitude: 3.1, longitude: 101.5));
      await service.search('b' * 100);
      expect(await service.search(' b '), isEmpty);
      expect(bodies, [
        {
          'p_lat': 3.1,
          'p_lng': 101.5,
          'p_radius_m': null,
          'p_limit': 8,
          'p_term': 'burger',
          'p_seed': null,
        },
        {
          'p_lat': null,
          'p_lng': null,
          'p_radius_m': null,
          'p_limit': 8,
          'p_term': 'b' * 80,
          'p_seed': null,
        },
      ]);
      expect([
        for (final p in found) (p.placeId, p.name, p.verified)
      ], [
        ('PLC-A', 'Burger Abang (Bangi)', true),
        ('src-1', 'Burger Abang', false),
      ]);
      expect(found.first.areaLabel, 'Jalan 1');
      expect(found.first.toWire()['provider'], 'makanmana');
      expect(found.first.isManual, isFalse);
    });

    test('shops without an address get the name of their town', () async {
      Map<String, Object?>? asked;
      Map<String, Object?> row(String id, double lat, double lng) => {
            'canonical_place_id': id,
            'display_name': 'Nasi Kandar',
            'address': '',
            'latitude': lat,
            'longitude': lng,
            'review_state': 'source',
          };
      final service = CheckinPlaceService(_on, client: MockClient((r) async {
        asked = jsonDecode(r.body) as Map<String, Object?>;
        return http.Response(
            jsonEncode([
              row('src-1', 3.072, 101.530),
              row('src-2', 5.500, 103.000),
            ]),
            200);
      }));
      final near = await service.nearby((latitude: 3.07, longitude: 101.53));
      expect([for (final p in near) (p.areaLabel, p.address)],
          [('Shah Alam', ''), ('', '')]);
      expect(asked!['p_term'], '');
      expect(asked!['p_radius_m'], 3000);
    });

    test('an outage is an error, so the composer keeps the typed name',
        () async {
      final service = CheckinPlaceService(_on,
          client: MockClient((_) async => http.Response('{}', 500)));
      await expectLater(service.search('burger'), throwsA(anything));
    });
  });
}
