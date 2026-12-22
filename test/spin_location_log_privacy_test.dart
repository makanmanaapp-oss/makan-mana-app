import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/providers/location_context_provider.dart';
import 'package:makan_mana/core/services/cloud_suggestion_service.dart';
import 'package:makan_mana/core/services/location_service.dart';
import 'package:makan_mana/repositories/auth_repository.dart';

/// Step13.1: a Spin must not write coordinates or the location grid to the
/// device log, in any build (debugPrint reaches logcat in release builds too).
/// Before the fix the Spin log printed `lat=<2 dp>…` and `cell=<3 dp grid>`.
const _lat = 4.59752;
const _lng = 101.09013;

Position _pos() => Position(
      latitude: _lat,
      longitude: _lng,
      timestamp: DateTime(2026, 11, 10),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
      isMocked: true,
    );

class _FakeLocation extends LocationService {
  @override
  Future<Position?> getPosition({String? uid}) async => _pos();
}

class _RecordingSuggestions extends CloudSuggestionService {
  _RecordingSuggestions() : super(firebaseReady: true);
  Map<String, dynamic>? lastPayload;
  @override
  Future<CloudSpinResult?> getSuggestions({
    required Map<String, dynamic> payload,
    String mode = 'spin',
    String? requestId,
  }) async {
    lastPayload = Map.of(payload);
    return const CloudSpinResult(paywallRequired: false, isEmptyArea: true);
  }
}

void main() {
  late SharedPreferences prefs;
  final logs = <String>[];
  final original = debugPrint;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    logs.clear();
    debugPrint = (String? message, {int? wrapWidth}) => logs.add(message ?? '');
  });
  tearDown(() => debugPrint = original);

  test('Spin logs no coordinates and no location grid, yet still sends them to the server', () async {
    final rec = _RecordingSuggestions();
    final c = ProviderContainer(overrides: [
      firebaseReadyProvider.overrideWith((ref) => true),
      authRepositoryProvider.overrideWithValue(AuthRepository(firebaseReady: false)),
      sharedPreferencesProvider.overrideWithValue(prefs),
      cloudSuggestionServiceProvider.overrideWithValue(rec),
      locationServiceProvider.overrideWithValue(_FakeLocation()),
    ]);
    addTearDown(c.dispose);

    final loc = await c.read(locationContextProvider.future);
    await c.read(spinControllerProvider).spin();

    // The request itself still carries the location (behaviour unchanged).
    expect(rec.lastPayload?['lat'], _lat);
    expect(rec.lastPayload?['lng'], _lng);
    expect(loc.locationGrid, isNotNull);

    final spinLines = logs.where((l) => l.contains('MM-LOC spin')).toList();
    expect(spinLines, isNotEmpty, reason: 'the Spin diagnostic line is kept (without location)');
    final all = logs.join('\n');
    for (final leak in [
      _lat.toStringAsFixed(2), _lng.toStringAsFixed(2), // masked lat/lng
      _lat.toStringAsFixed(3), _lng.toStringAsFixed(3), // grid precision
      loc.locationGrid!, // the grid string itself
      '${loc.locationGrid.hashCode}', // grid hash (reversible by brute force)
    ]) {
      expect(all.contains(leak), isFalse, reason: 'location value "$leak" must not be logged');
    }
    expect(RegExp(r'\b(lat|lng|cell|grid)=').hasMatch(all), isFalse);
  });
}
