// QA-only USB route to the local own-data gateway. Plain HTTP is accepted for
// exactly http://127.0.0.1:56321, only in an Android debug QA build with the test
// flag, after the emulator gate passed and the port answered from the phone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:makan_mana/core/own_data/own_data_place.dart';
import 'package:makan_mana/core/own_data/own_data_repository.dart';
import 'package:makan_mana/core/qa/qa_own_data_loopback.dart';

const _origin = 'http://127.0.0.1:56321';
const _key = 'sb_publishable_fixture_local';

QaOwnDataLoopbackDecision _decide({
  bool flagOn = true,
  bool isDebugBuild = true,
  String? flavor = 'qa',
  bool isAndroid = true,
  bool isolationReady = true,
  String origin = _origin,
}) =>
    decideQaOwnDataLoopback(
      flagOn: flagOn,
      isDebugBuild: isDebugBuild,
      flavor: flavor,
      isAndroid: isAndroid,
      isolationReady: isolationReady,
      origin: origin,
    );

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('decideQaOwnDataLoopback', () {
    test('allowed only when every condition holds', () {
      final d = _decide();
      expect(d.isAllowed, isTrue);
      expect(d.origin.toString(), _origin);
      expect(kQaOwnDataLoopbackHost, '127.0.0.1');
      expect(kQaOwnDataLoopbackPort, 56321);
    });

    test('flag OFF keeps own-data HTTPS-only', () {
      expect(_decide(flagOn: false).isAllowed, isFalse);
      // The default build has no define, so the flag is off.
      expect(kQaOwnDataLoopbackHttpFlag, isFalse);
    });

    test('non-QA flavours, non-debug builds and non-Android are refused', () {
      for (final flavor in [null, '', 'prod', 'production', 'QA']) {
        expect(_decide(flavor: flavor).isAllowed, isFalse, reason: '$flavor');
      }
      expect(_decide(isDebugBuild: false).isAllowed, isFalse);
      expect(_decide(isAndroid: false).isAllowed, isFalse);
    });

    test('refused until the Firebase emulator gate has passed', () {
      expect(_decide(isolationReady: false).isAllowed, isFalse);
    });

    test('only the exact loopback origin is accepted', () {
      for (final origin in [
        'https://127.0.0.1:56321', // not the HTTP route
        'http://localhost:56321',
        'http://10.0.2.2:56321',
        'http://192.168.1.20:56321',
        'http://qa.example.com:56321',
        'http://127.0.0.2:56321',
        'http://127.0.0.1:56322', // the database port, not the gateway
        'http://127.0.0.1', // no explicit port
        'http://127.0.0.1:56321/rest/v1',
        'http://127.0.0.1:56321/?apikey=x',
        'http://127.0.0.1:56321/#x',
        'http://user:pass@127.0.0.1:56321',
        '',
        'not a url',
      ]) {
        expect(_decide(origin: origin).isAllowed, isFalse, reason: origin);
      }
    });

    test('the port must answer from the phone (adb reverse in place)', () async {
      final allowed = _decide();
      final reached = <String>[];
      expect(
        (await probeQaOwnDataLoopback(
          decision: allowed,
          probe: (host, port) async {
            reached.add('$host:$port');
            return true;
          },
        ))
            .isAllowed,
        isTrue,
      );
      expect(reached, ['127.0.0.1:56321']);

      expect(
        (await probeQaOwnDataLoopback(
          decision: allowed,
          probe: (_, __) async => false,
        ))
            .isAllowed,
        isFalse,
      );
      expect(
        (await probeQaOwnDataLoopback(
          decision: allowed,
          probe: (_, __) async => throw const SocketException('refused'),
        ))
            .isAllowed,
        isFalse,
      );
    });

    test('a refused decision is never probed', () async {
      var probed = false;
      final d = await probeQaOwnDataLoopback(
        decision: _decide(flagOn: false),
        probe: (_, __) async => probed = true,
      );
      expect(d.isAllowed, isFalse);
      expect(probed, isFalse);
    });
  });

  group('OwnDataSettings.configured', () {
    OwnDataSettings s(String origin, {bool loopback = false, String key = _key}) =>
        OwnDataSettings(
          enabled: true,
          origin: origin,
          publishableKey: key,
          qaLoopbackHttp: loopback,
        );

    test('HTTP is refused when the QA bootstrap did not grant the route', () {
      expect(s(_origin).configured, isFalse);
      expect(const OwnDataSettings.environment().qaLoopbackHttp, isFalse);
    });

    test('HTTP is accepted for the exact loopback origin once granted', () {
      expect(s(_origin, loopback: true).configured, isTrue);
      expect(s('$_origin/', loopback: true).configured, isTrue);
    });

    test('a grant does not extend to any other HTTP origin', () {
      for (final origin in [
        'http://localhost:56321',
        'http://10.0.2.2:56321',
        'http://192.168.1.20:56321',
        'http://127.0.0.1:56322',
        'http://fixture.supabase.co',
      ]) {
        expect(s(origin, loopback: true).configured, isFalse, reason: origin);
      }
    });

    test('the publishable-key check still applies to the loopback origin', () {
      for (final key in ['sb_secret_fixture', 'eyJ.fixture', 'service_role', '']) {
        expect(s(_origin, loopback: true, key: key).configured, isFalse,
            reason: key);
      }
    });

    test('HTTPS behaviour is unchanged', () {
      expect(s('https://fixture.supabase.co').configured, isTrue);
      expect(s('https://fixture.supabase.co', key: 'sb_secret_x').configured,
          isFalse);
      expect(s('https://fixture.supabase.co/private').configured, isFalse);
    });

    test('the repository refuses HTTP without the grant and uses it with it',
        () async {
      expect(
        () => HttpOwnDataRepository(s(_origin), http.Client()),
        throwsArgumentError,
      );
      Uri? called;
      final repo = HttpOwnDataRepository(
        s(_origin, loopback: true),
        MockClient((r) async {
          called = r.url;
          return http.Response('[]', 200);
        }),
      );
      // south, north, west, east
      await repo.area(const OwnDataBounds(3.0, 3.3, 101.5, 101.9));
      expect(called?.toString(), '$_origin/rest/v1/rpc/own_data_area_v1');
    });
  });

  group('wiring (source guards)', () {
    test('the HTTP branch of configured is debug-only', () {
      final repo = _read('lib/core/own_data/own_data_repository.dart');
      expect(
        repo,
        contains('kDebugMode && qaLoopbackHttp && isQaOwnDataLoopbackOrigin(u)'),
      );
    });

    test('main.dart grants the route only inside the QA branch, after the gate',
        () {
      final main = _read('lib/main.dart');
      final gate = main.indexOf('appFlavor == kQaFlavorName');
      final blocked = main.indexOf('if (!isolation.isAllowed)');
      final loopback = main.indexOf('bootstrapQaOwnDataLoopback(');
      final grant = main.indexOf('qaLoopbackHttp:');
      final production = main.indexOf('DefaultFirebaseOptions.currentPlatform');
      expect(gate, greaterThan(0));
      expect(blocked, greaterThan(gate));
      expect(loopback, greaterThan(blocked));
      expect(grant, greaterThan(loopback));
      expect(production, greaterThan(grant));
      expect(main.indexOf('qaLoopbackHttp:', grant + 1), -1,
          reason: 'the production path must never grant the route');
    });
  });
}
