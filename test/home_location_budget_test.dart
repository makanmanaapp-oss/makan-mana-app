// D1 (SM-A055F, Step9R device run): Home's AI Pick awaited the location with no
// limit and spun for over 5 minutes when the request never completed. These tests
// pin the 20 s budget, the retry states and the self-refresh on a late location.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/providers/location_budget.dart';
import 'package:makan_mana/core/providers/location_context_provider.dart';
import 'package:makan_mana/core/services/cloud_suggestion_service.dart';
import 'package:makan_mana/core/services/location_service.dart';
import 'package:makan_mana/features/suggestions/suggestion_repository.dart';
import 'package:makan_mana/models/place_summary.dart';
import 'package:makan_mana/models/places_outcome.dart';
import 'package:makan_mana/repositories/auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

PlaceSummary _p(String id) => PlaceSummary(
      placeId: id,
      name: id,
      cuisine: 'cafe',
      emoji: '🍽️',
      rating: 4.0,
      userRatingCount: 10,
      priceLevel: 2,
      distanceKm: 1,
      isOpen: true,
      address: 'x',
      matchScore: 50,
      matchReasonKeys: const [],
    );

Position _pos(double lat, double lng) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime(2026, 1, 1),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
      isMocked: true,
    );

/// A location whose answer the test controls: it never arrives unless [answer]
/// is called, like the permission request that never completed on the A05.
class _ControlledLocation extends LocationService {
  final _pending = Completer<Position?>();
  void answer(Position? p) => _pending.complete(p);
  @override
  Future<Position?> getPosition({String? uid}) => _pending.future;
}

class _Recording extends CloudSuggestionService {
  _Recording() : super(firebaseReady: true);
  int suggestionCalls = 0, nearbyCalls = 0;

  @override
  Future<CloudSpinResult?> getSuggestions({
    required Map<String, dynamic> payload,
    String mode = 'spin',
    String? requestId,
  }) async {
    suggestionCalls++;
    return CloudSpinResult(
      paywallRequired: false,
      place: _p('preview'),
      candidates: const [],
      source: 'google_places',
    );
  }

  @override
  Future<PlacesOutcome> getNearbyPlaces({
    double? lat,
    double? lng,
    int? radius,
    String? languageCode,
  }) async {
    nearbyCalls++;
    return PlacesOutcome.ok([_p('n1')]);
  }
}

late SharedPreferences _prefs;

ProviderContainer _container(_Recording rec, LocationService loc) =>
    ProviderContainer(overrides: [
      firebaseReadyProvider.overrideWith((ref) => true),
      authRepositoryProvider
          .overrideWithValue(AuthRepository(firebaseReady: false)),
      sharedPreferencesProvider.overrideWithValue(_prefs),
      cloudSuggestionServiceProvider.overrideWithValue(rec),
      locationServiceProvider.overrideWithValue(loc),
    ]);

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  test('budget matches Explore (20 s)', () {
    expect(kHomeLocationBudget, const Duration(seconds: 20));
  });

  test('AI Pick stops spinning after the budget, then refreshes on a late location',
      () {
    fakeAsync((async) {
      final rec = _Recording();
      final loc = _ControlledLocation();
      final c = _container(rec, loc);
      final sub = c.listen(homeSuggestionProvider, (_, __) {});
      async.flushMicrotasks();

      async.elapse(const Duration(seconds: 19));
      expect(c.read(homeSuggestionProvider).isLoading, isTrue);

      async.elapse(const Duration(seconds: 2));
      final timedOut = c.read(homeSuggestionProvider);
      expect(timedOut.isLoading, isFalse, reason: 'the card must stop spinning');
      expect(timedOut.value?.locationProblem, HomeLocationProblem.timeout);
      expect(rec.suggestionCalls, 0);

      // The user finally answers the dialog: no retry tap needed.
      loc.answer(_pos(5.4141, 100.3288));
      async.flushMicrotasks();
      async.elapse(Duration.zero);
      final refreshed = c.read(homeSuggestionProvider);
      expect(refreshed.value?.locationProblem, isNull);
      expect(refreshed.value?.primary?.placeId, 'preview');
      expect(rec.suggestionCalls, 1);

      sub.close();
      c.dispose();
    });
  });

  test('no location (denied or services off) shows the location card at once',
      () async {
    final rec = _Recording();
    final loc = _ControlledLocation()..answer(null);
    final c = _container(rec, loc);
    addTearDown(c.dispose);
    final sub = c.listen(homeSuggestionProvider, (_, __) {});
    addTearDown(sub.close);

    final s = await c.read(homeSuggestionProvider.future);
    expect(s.locationProblem, HomeLocationProblem.unavailable);
    expect(s.isEmpty, isTrue);
    expect(rec.suggestionCalls, 0, reason: 'never ask the server without a location');
  });

  test('retry after a timeout resolves once the location is available', () {
    fakeAsync((async) {
      final rec = _Recording();
      final hung = _ControlledLocation();
      final c = _container(rec, hung);
      final sub = c.listen(homeSuggestionProvider, (_, __) {});
      async.elapse(const Duration(seconds: 21));
      expect(c.read(homeSuggestionProvider).value?.locationProblem,
          HomeLocationProblem.timeout);

      // What the retry button does: ask for the location again.
      hung.answer(_pos(3.14, 101.69));
      c.invalidate(locationContextProvider);
      c.invalidate(homeSuggestionProvider);
      async.flushMicrotasks();
      async.elapse(Duration.zero);
      expect(c.read(homeSuggestionProvider).value?.primary?.placeId, 'preview');

      sub.close();
      c.dispose();
    });
  });

  test('Nearby grid is bounded too and ends in the unavailable + retry state', () {
    fakeAsync((async) {
      final rec = _Recording();
      final c = _container(rec, _ControlledLocation());
      final sub = c.listen(nearbyPlacesProvider, (_, __) {});
      async.elapse(const Duration(seconds: 19));
      expect(c.read(nearbyPlacesProvider).isLoading, isTrue);
      async.elapse(const Duration(seconds: 2));
      final outcome = c.read(nearbyPlacesProvider).value;
      expect(outcome?.isUnavailable, isTrue);
      expect(outcome?.retryable, isTrue);
      expect(rec.nearbyCalls, 0);
      sub.close();
      c.dispose();
    });
  });
}
