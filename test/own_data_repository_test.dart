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
      expect(r.url.path, '/rest/v1/rpc/own_data_area_v1');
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
        expect(request.url.path, '/rest/v1/rpc/own_data_search_area_v1');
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
              'halal_status': 'muslim_owned',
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
          expect(r.url.path, '/rest/v1/rpc/own_data_detail_v1');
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
