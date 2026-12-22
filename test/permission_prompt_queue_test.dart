// D1 (SM-A055F, Step9R device run): two runtime-permission prompts raced on first
// launch and the location request never completed. These tests pin the queue that
// keeps prompts one after another, and LocationService's use of it.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:makan_mana/core/permissions/permission_prompt_queue.dart';
import 'package:makan_mana/core/services/location_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Position _pos(double lat, double lng) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime.fromMillisecondsSinceEpoch(0),
      accuracy: 0,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

/// Answers `checkPermission` from [permission]; `requestPermission` waits for
/// [dialog] (the user answering) and records whether it overlapped another prompt.
class _DialogBackend implements LocationBackend {
  _DialogBackend(this.permission);
  LocationPermission permission;
  Completer<LocationPermission>? dialog;
  int requests = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() {
    requests++;
    dialog = Completer<LocationPermission>();
    return dialog!.future;
  }

  @override
  Future<Position> getCurrentPosition() async => _pos(3.14, 101.69);
  @override
  Future<Position?> getLastKnownPosition() async => null;
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  group('PermissionPromptQueue', () {
    test('a second prompt starts only after the first one settles', () async {
      final queue = PermissionPromptQueue();
      final first = Completer<String>();
      final started = <String>[];

      final a = queue.run(() {
        started.add('notification');
        return first.future;
      });
      final b = queue.run(() async {
        started.add('location');
        return 'location-answer';
      });

      await Future<void>.delayed(Duration.zero);
      expect(started, ['notification'],
          reason: 'the location prompt must wait while the first dialog is open');

      first.complete('notification-answer');
      expect(await a, 'notification-answer');
      expect(await b, 'location-answer');
      expect(started, ['notification', 'location']);
    });

    test('a prompt that fails still releases the queue', () async {
      final queue = PermissionPromptQueue();
      final failed = queue.run<void>(() async => throw StateError('denied'));
      final next = queue.run(() async => 'ran');

      await expectLater(failed, throwsStateError);
      expect(await next, 'ran');
    });

    test('a prompt that never settles stops holding the queue after maxWait', () {
      fakeAsync((async) {
        final queue = PermissionPromptQueue(maxWait: const Duration(seconds: 90));
        queue.run(() => Completer<void>().future); // never settles
        var ran = false;
        queue.run(() async => ran = true);

        async.elapse(const Duration(seconds: 89));
        expect(ran, isFalse);
        async.elapse(const Duration(seconds: 2));
        expect(ran, isTrue);
      });
    });
  });

  group('LocationService uses the prompt queue', () {
    test('the location dialog waits for an open notification dialog', () async {
      final queue = PermissionPromptQueue();
      final backend = _DialogBackend(LocationPermission.denied);
      final service = LocationService(backend: backend, prompts: queue);

      final notificationDialog = Completer<void>();
      final notification = queue.run(() => notificationDialog.future);

      final position = service.getPosition(uid: 'u1');
      await Future<void>.delayed(Duration.zero);
      expect(backend.requests, 0,
          reason: 'requesting now would race the open dialog (D1)');

      notificationDialog.complete();
      await notification;
      await Future<void>.delayed(Duration.zero);
      expect(backend.requests, 1);

      backend.permission = LocationPermission.whileInUse;
      backend.dialog!.complete(LocationPermission.whileInUse);
      final p = await position;
      expect(p?.latitude, 3.14);
      expect(service.lastSource, LocationSource.live);
    });

    test('a permission answered while waiting is not asked for again', () async {
      final queue = PermissionPromptQueue();
      final backend = _DialogBackend(LocationPermission.denied);
      final service = LocationService(backend: backend, prompts: queue);

      final other = Completer<void>();
      final held = queue.run(() => other.future);
      final position = service.getPosition(uid: 'u1');
      await Future<void>.delayed(Duration.zero);

      // Another screen's prompt was answered while this request waited.
      backend.permission = LocationPermission.whileInUse;
      other.complete();
      await held;

      expect((await position)?.latitude, 3.14);
      expect(backend.requests, 0, reason: 'no second dialog for the same answer');
    });

    test('a denial in the queued dialog still ends as unavailable', () async {
      final queue = PermissionPromptQueue();
      final backend = _DialogBackend(LocationPermission.denied);
      final service = LocationService(backend: backend, prompts: queue);

      final position = service.getPosition(uid: 'u1');
      await Future<void>.delayed(Duration.zero);
      backend.dialog!.complete(LocationPermission.denied);

      expect(await position, isNull);
      expect(service.lastSource, LocationSource.unavailable);
    });
  });
}
