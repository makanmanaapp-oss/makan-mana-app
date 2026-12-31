import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'own_data_fixtures.dart';

const settings = OwnDataSettings(
  enabled: true,
  origin: 'https://fixture.supabase.co',
  publishableKey: 'sb_publishable_fixture',
);
Matcher problem(OwnDataProblem p) =>
    isA<OwnDataException>().having((e) => e.problem, 'problem', p);
void main() {
  test('rollout is off with no compile-time defines', () {
    expect(const OwnDataSettings.environment().enabled, isFalse);
  });
  test('only HTTPS root origin and a publishable key accepted', () {
    for (final origin in [
      'http://fixture.supabase.co',
      'https://user:pass@fixture.supabase.co',
      'https://fixture.supabase.co/private',
      'https://fixture.supabase.co/?secret=x',
    ]) {
      expect(
        OwnDataSettings(
          enabled: true,
          origin: origin,
          publishableKey: settings.publishableKey,
        ).configured,
        isFalse,
      );
    }
    for (final key in [
      'sb_secret_fixture',
      'eyJ.fixture',
      'service_role',
      '',
    ]) {
      expect(
        OwnDataSettings(
          enabled: true,
          origin: settings.origin,
          publishableKey: key,
        ).configured,
        isFalse,
      );
    }
    expect(settings.configured, isTrue);
  });
  test('area sends explicit viewport and only public headers', () async {
    final client = MockClient((r) async {
      expect(r.url.path, '/rest/v1/rpc/own_data_area_v2');
      expect(r.method, 'POST');
      expect(r.headers['apikey'], settings.publishableKey);
      expect(r.headers.containsKey('authorization'), isFalse);
      expect(r.followRedirects, isFalse);
      expect(jsonDecode(r.body), {
        'p_south': 3.1,
        'p_north': 3.2,
        'p_west': 101.6,
        'p_east': 101.7,
        'p_after': '',
        'p_limit': 50,
      });
      return http.Response(
        jsonEncode([
          {
            ...ownRow(),
            'source_snapshot': {'ownerEmail': 'private@example.invalid'},
            'ssm': 'PRIVATE',
          },
        ]),
        200,
      );
    });
    addTearDown(client.close);
    final page = await HttpOwnDataRepository(settings, client).area(ownBounds);
    expect(page.places.single.name, 'Synthetic Cafe PLC-A');
    expect(page.nextCursor, isNull);
    expect(page.places.single.priceRange, 'unknown');
    expect(page.places.single.halalStatus, 'unknown');
  });
  test(
    'filtered area sends the search RPC and rejects mismatched public flags',
    () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/rest/v1/rpc/own_data_area_v2');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['p_term'], 'Cafe %_');
        expect(body['p_price_range'], 'budget');
        expect(body['p_verified_halal'], true);
        expect(body['p_after'], 'PLC-A');
        return http.Response(
          jsonEncode([
            {
              ...ownRow('PLC-B'),
              'price_range': 'budget',
              'halal_status': 'pork_free',
            },
          ]),
          200,
        );
      });
      addTearDown(client.close);
      final repo = HttpOwnDataRepository(settings, client);
      await expectLater(
        repo.area(
          ownBounds,
          after: 'PLC-A',
          filters: const OwnDataAreaFilters(
            term: ' Cafe %_ ',
            priceRange: OwnDataPriceRange.budget,
            verifiedHalal: true,
          ),
        ),
        throwsA(problem(OwnDataProblem.invalidResponse)),
      );
    },
  );

  test('invalid viewport and limit fail before any request', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('[]', 200);
    });
    addTearDown(client.close);
    final repo = HttpOwnDataRepository(settings, client);
    for (final b in [
      const OwnDataBounds(0, 20, 100, 101),
      const OwnDataBounds(3, 3.1, 179, -179),
      OwnDataBounds(double.nan, 3.2, 101, 101.1),
    ]) {
      await expectLater(
        repo.area(b),
        throwsA(problem(OwnDataProblem.areaTooLarge)),
      );
    }
    await expectLater(repo.area(ownBounds, limit: 101), throwsArgumentError);
    expect(calls, 0);
  });
  group('map', () {
    const b = OwnDataBounds(3.1, 3.2, 101.6, 101.7);
    Map<String, dynamic> answer({
      List<Map<String, dynamic>>? places,
      List<Map<String, dynamic>>? marks,
      Object? total = 3,
      Object? reviewed = false,
    }) =>
        {
          'total': total,
          'reviewed': reviewed,
          'places': places ?? [ownRow(), ownRow('PLC-B')],
          'marks': marks ??
              [
                {
                  'lat': 3.14,
                  'lng': 101.69,
                  'n': 1,
                  'id': 'PLC-A',
                  'reviewed': true,
                  'name': 'Synthetic Cafe',
                  'category': 'cafe',
                },
                {'lat': 3.15, 'lng': 101.65, 'n': 2},
              ],
        };
    HttpOwnDataRepository server(
      Object body, [
      void Function(Map<String, dynamic> sent)? check,
    ]) =>
        HttpOwnDataRepository(
          settings,
          MockClient((r) async {
            expect(r.url.path, '/rest/v1/rpc/own_data_map_v1');
            expect(r.headers['apikey'], settings.publishableKey);
            expect(r.headers.containsKey('authorization'), isFalse);
            check?.call(jsonDecode(r.body) as Map<String, dynamic>);
            return http.Response(jsonEncode(body), 200);
          }),
        );

    test('reads the total, the marks and the nearest shops', () async {
      Map<String, dynamic>? sent;
      final a = await server(answer(), (s) => sent = s).map(b);
      expect(sent, {
        'p_south': 3.1,
        'p_north': 3.2,
        'p_west': 101.6,
        'p_east': 101.7,
        'p_limit': 30,
      });
      expect(a.total, 3);
      expect(a.hasReviewed, isFalse);
      expect([for (final p in a.places) p.canonicalId], ['PLC-A', 'PLC-B']);
      expect(a.marks.first.name, 'Synthetic Cafe');
      expect(a.marks.first.reviewed, isTrue);
      expect(a.marks.last.count, 2);
      expect(a.marks.last.id, isNull);
    });

    test('sends my position only to about 100 m, with page and filters',
        () async {
      Map<String, dynamic>? sent;
      await server(
        answer(places: [], marks: [], total: 65),
        (s) => sent = s,
      ).map(
        b,
        near: (latitude: 3.1412345, longitude: 101.6867891),
        offset: 60,
        marks: false,
        filters: const OwnDataAreaFilters(
          term: '  nasi ',
          meal: MealTime.night,
        ),
      );
      expect(sent, {
        'p_south': 3.1,
        'p_north': 3.2,
        'p_west': 101.6,
        'p_east': 101.7,
        'p_lat': 3.141,
        'p_lng': 101.687,
        'p_limit': 30,
        'p_offset': 60,
        'p_marks': false,
        'p_term': 'nasi',
        'p_verified_halal': false,
        'p_meal': 'night',
      });
    });

    test('an answer that does not add up is refused, never shown', () async {
      final mark = {'lat': 3.14, 'lng': 101.69, 'n': 1, 'id': 'PLC-A'};
      for (final bad in <Object>[
        [],
        answer(total: 4), // Pin tidak sama dengan jumlah.
        answer(total: null),
        answer(total: '3'),
        answer(reviewed: null),
        answer(places: [ownRow(), ownRow()]), // Kedai berulang.
        answer(places: [
          {...ownRow(), 'latitude': 4.2}, // Di luar kawasan.
        ]),
        answer(places: [for (var i = 0; i < 31; i++) ownRow('PLC-$i')]),
        answer(total: 1, marks: [mark]), // Dua kedai tetapi jumlahnya satu.
        answer(total: 2, marks: [
          {...mark, 'n': 2}, // Petak tidak boleh ada satu id.
        ]),
        answer(total: 3, marks: [
          {...mark, 'id': null, 'n': 3, 'lat': 91},
        ]),
        answer(total: 3, marks: [
          {'lat': 3.14, 'lng': 101.69, 'n': 0},
        ]),
      ]) {
        await expectLater(
          server(bad).map(b),
          throwsA(problem(OwnDataProblem.invalidResponse)),
          reason: '$bad',
        );
      }
      // Halaman seterusnya tidak membawa pin.
      await expectLater(
        server(answer()).map(b, marks: false),
        throwsA(problem(OwnDataProblem.invalidResponse)),
      );
      // Penapis yang tidak dihormati pelayan. Kedai yang mengaku halal masih
      // "unknown" dalam medan lama, jadi hanya yang pasti salah ditolak.
      const halal = OwnDataAreaFilters(verifiedHalal: true);
      const some = OwnDataPlace.fromJson;
      expect(halal.acceptsPublishedFlags(some(ownRow())), isTrue);
      for (final status in ['not_halal', 'pork_free']) {
        expect(
          halal.acceptsPublishedFlags(
            some({...ownRow(), 'halal_status': status}),
          ),
          isFalse,
        );
      }
    });

    test('invalid questions fail before any request', () async {
      final repo = HttpOwnDataRepository(
        settings,
        MockClient((_) async => fail('no request expected')),
      );
      await expectLater(
        repo.map(const OwnDataBounds(3.2, 3.1, 101.6, 101.7)),
        throwsA(problem(OwnDataProblem.areaTooLarge)),
      );
      await expectLater(repo.map(b, limit: 101), throwsArgumentError);
      await expectLater(repo.map(b, offset: 1001), throwsArgumentError);
      await expectLater(
        repo.map(b, filters: OwnDataAreaFilters(term: 'x' * 81)),
        throwsArgumentError,
      );
    });

    test('the whole country in one view is allowed', () async {
      const all = OwnDataBounds(-1, 8, 98, 120);
      expect((await server(answer()).map(all)).total, 3);
    });
  });

  test('keyset cursor and PostgreSQL UTF8 ordering are preserved', () async {
    expect(compareCanonicalIds('\uE000', '😀'), lessThan(0));
    final client = MockClient((r) async {
      final p = jsonDecode(r.body);
      return http.Response(
        jsonEncode([ownRow(p['p_after'] == '' ? 'PLC-A' : 'PLC-B')]),
        200,
      );
    });
    addTearDown(client.close);
    final repo = HttpOwnDataRepository(settings, client);
    final a = await repo.area(ownBounds, limit: 1);
    expect(a.nextCursor, 'PLC-A');
    final b = await repo.area(ownBounds, after: a.nextCursor!, limit: 1);
    expect(b.places.single.canonicalId, 'PLC-B');
  });
  test(
    'duplicate, out-of-order, out-of-area and oversize pages are rejected',
    () async {
      for (final rows in [
        [ownRow('PLC-A'), ownRow('PLC-A')],
        [ownRow('PLC-B'), ownRow('PLC-A')],
        [
          {...ownRow(), 'latitude': 4.0},
        ],
        List.filled(101, ownRow()),
      ]) {
        final client = MockClient(
          (_) async => http.Response(jsonEncode(rows), 200),
        );
        await expectLater(
          HttpOwnDataRepository(settings, client).area(ownBounds),
          throwsA(problem(OwnDataProblem.invalidResponse)),
        );
        client.close();
      }
    },
  );
  test('malformed public fields cannot enter the model', () {
    for (final patch in [
      {'publication_id': '------------------------------------'},
      {'latitude': double.nan},
      {'latitude': 0, 'longitude': 0},
      {'business_status': 'permanently_closed'},
      {'halal_status': 'inferred_halal'},
      {
        'branch_name': {'private': 'payload'},
      },
      {'display_name': ''},
      {'published_at': 'invalid'},
    ]) {
      expect(
        () => OwnDataPlace.fromJson({...ownRow(), ...patch}),
        throwsA(problem(OwnDataProblem.invalidResponse)),
      );
    }
  });
  test('network and redirect responses fail without fallback', () async {
    for (final status in [302, 401, 429, 503]) {
      final client = MockClient((_) async => http.Response('', status));
      await expectLater(
        HttpOwnDataRepository(settings, client).area(ownBounds),
        throwsA(problem(OwnDataProblem.unavailable)),
      );
      client.close();
    }
  });
  test('body size and invalid JSON are bounded', () async {
    for (final body in [
      'x' * (HttpOwnDataRepository.maxBytes + 1),
      'not-json',
      '{}',
    ]) {
      final client = MockClient((_) async => http.Response(body, 200));
      await expectLater(
        HttpOwnDataRepository(settings, client).area(ownBounds),
        throwsA(problem(OwnDataProblem.invalidResponse)),
      );
      client.close();
    }
  });
  test(
    'detail withdrawal is null; wrong identity or multiple records fail',
    () async {
      for (final rows in [
        [],
        [ownRow('PLC-B')],
        [ownRow(), ownRow()],
      ]) {
        final client = MockClient((r) async {
          expect(r.url.path, '/rest/v1/rpc/own_data_detail_v2');
          return http.Response(jsonEncode(rows), 200);
        });
        final future = HttpOwnDataRepository(settings, client).detail('PLC-A');
        if (rows.isEmpty) {
          expect(await future, isNull);
        } else {
          await expectLater(
            future,
            throwsA(problem(OwnDataProblem.invalidResponse)),
          );
        }
        client.close();
      }
    },
  );
  test('request deadline completes even if transport never responds', () async {
    final pending = Completer<http.Response>();
    final client = MockClient((_) => pending.future);
    await expectLater(
      HttpOwnDataRepository(
        settings,
        client,
        timeout: const Duration(milliseconds: 10),
      ).area(ownBounds),
      throwsA(problem(OwnDataProblem.unavailable)),
    );
    pending.complete(http.Response('[]', 200));
    client.close();
  });
  test('chunked response cannot evade the byte limit', () async {
    final client = MockClient.streaming(
      (_, __) async => http.StreamedResponse(
        Stream<List<int>>.fromIterable([
          List.filled(HttpOwnDataRepository.maxBytes, 65),
          [66],
        ]),
        200,
      ),
    );
    await expectLater(
      HttpOwnDataRepository(settings, client).detail('PLC-A'),
      throwsA(problem(OwnDataProblem.invalidResponse)),
    );
    client.close();
  });
  test('body deadline is bounded after response headers arrive', () async {
    final stream = StreamController<List<int>>();
    final client = MockClient.streaming(
      (_, __) async => http.StreamedResponse(stream.stream, 200),
    );
    await expectLater(
      HttpOwnDataRepository(
        settings,
        client,
        timeout: const Duration(milliseconds: 50),
      ).detail('PLC-A'),
      throwsA(problem(OwnDataProblem.unavailable)),
    );
    await stream.close();
    client.close();
  });
}
