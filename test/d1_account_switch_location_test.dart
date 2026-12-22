import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:makan_mana/app/account_switch.dart';
import 'package:makan_mana/core/data/makanmana_user_context_repository.dart';
import 'package:makan_mana/core/location/location_display.dart';
import 'package:makan_mana/core/models/makanmana_user_context.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/core/providers/location_context_provider.dart';
import 'package:makan_mana/core/providers/makanmana_user_context_provider.dart';
import 'package:makan_mana/core/services/cloud_suggestion_service.dart';
import 'package:makan_mana/core/services/coupon_service.dart';
import 'package:makan_mana/core/services/location_service.dart';
import 'package:makan_mana/features/suggestions/suggestion_repository.dart';
import 'package:makan_mana/repositories/auth_repository.dart';

/// D1 — selepas log keluar → log masuk (atau tukar akaun) TANPA mula semula,
/// Home AI Pick menghantar lat/lng null lalu pelayan jatuh ke KL, dan cip Home /
/// label Explore memaparkan "Sekitar KL (lokasi lalai)" walaupun GPS sah.
///
/// Setiap ujian di bawah GAGAL pada kod sebelum pembaikan.

const _kl = 3.1478; // lalai pelayan — tidak boleh muncul dalam payload.

Position _pos(double lat, double lng) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime(2026, 9, 25),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
      isMocked: true,
    );

/// GPS peranti yang boleh dikawal; mengira berapa kali lokasi diselesaikan.
class _FakeLocation extends LocationService {
  _FakeLocation(this.next);
  Position? next;
  int calls = 0;
  @override
  Future<Position?> getPosition({String? uid}) async {
    calls++;
    return next;
  }
}

/// Merekod payload getSuggestions (Home preview + Spin).
class _RecordingSuggestions extends CloudSuggestionService {
  _RecordingSuggestions() : super(firebaseReady: true);
  final payloads = <String, List<Map<String, dynamic>>>{};

  Map<String, dynamic>? last(String mode) => payloads[mode]?.last;

  @override
  Future<CloudSpinResult?> getSuggestions({
    required Map<String, dynamic> payload,
    String mode = 'spin',
    String? requestId,
  }) async {
    payloads.putIfAbsent(mode, () => []).add(Map.of(payload));
    return const CloudSpinResult(paywallRequired: false, isEmptyArea: true);
  }
}

/// Hidrasi Firestore yang boleh ditahan, satu Completer bagi setiap uid.
class _GatedRepository extends MakanManaUserContextRepository {
  _GatedRepository({this.gated = false}) : super(firebaseReady: false);
  final bool gated;
  final gates = <String, Completer<void>>{};

  @override
  Future<MakanManaUserContext> hydrate({
    required String uid,
    required MakanManaUserContext base,
  }) async {
    if (gated) {
      await (gates[uid] = Completer<void>()).future;
    }
    return base.copyWith(
      loadStatus: ContextLoadStatus.ready,
      loadedUid: uid,
      uid: uid,
      displayName: 'name-$uid',
    );
  }
}

class _NoopCoupon extends CouponService {
  @override
  void refreshPlanStatus() {}
}

late SharedPreferences _prefs;

ProviderContainer _container({
  required _FakeLocation loc,
  _RecordingSuggestions? rec,
  _GatedRepository? repo,
}) =>
    ProviderContainer(overrides: [
      firebaseReadyProvider.overrideWith((ref) => true),
      authRepositoryProvider
          .overrideWithValue(AuthRepository(firebaseReady: false)),
      sharedPreferencesProvider.overrideWithValue(_prefs),
      cloudSuggestionServiceProvider
          .overrideWithValue(rec ?? _RecordingSuggestions()),
      locationServiceProvider.overrideWithValue(loc),
      makanManaUserContextRepositoryProvider
          .overrideWithValue(repo ?? _GatedRepository()),
      couponServiceProvider.overrideWithValue(_NoopCoupon()),
    ]);

/// Baca Home AI Pick seperti skrin Home (provider autoDispose perlu pendengar).
Future<void> _readHomePreview(ProviderContainer c) async {
  final sub = c.listen(homeSuggestionProvider, (_, __) {});
  await c.read(homeSuggestionProvider.future);
  sub.close();
}

/// Log masuk seperti aplikasi: pendengar UID + lokasi + hidrasi selesai.
Future<void> _signIn(ProviderContainer c, String prev, String uid) async {
  handleAccountSwitch(c, prev, uid);
  await c.read(locationContextProvider.future);
  // Biarkan hidrasi (Future) dan kemas kini lokasi selesai.
  await Future<void>.delayed(Duration.zero);
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  const ipoh = (4.5975, 101.0901);
  const penang = (5.4141, 100.3288);

  test('D1-B: Home preview sends DEVICE coordinates when the context lost them',
      () async {
    final rec = _RecordingSuggestions();
    final c = _container(loc: _FakeLocation(_pos(ipoh.$1, ipoh.$2)), rec: rec);
    addTearDown(c.dispose);

    await c.read(locationContextProvider.future);
    // Tukar akaun lama: konteks dikosongkan, lokasi masih dicache.
    c.read(makanManaUserContextProvider.notifier).clear();
    expect(c.read(makanManaUserContextProvider).currentLat, isNull,
        reason: 'prasyarat: konteks kehilangan koordinat');

    await _readHomePreview(c);

    final payload = rec.last('preview')!;
    expect(payload['lat'], ipoh.$1);
    expect(payload['lng'], ipoh.$2);
    expect(payload['lat'], isNot(_kl));
  });

  test('D1-A: account switch re-acquires the device location for the new user',
      () async {
    final gps = _FakeLocation(_pos(ipoh.$1, ipoh.$2));
    final c = _container(loc: gps);
    addTearDown(c.dispose);

    await _signIn(c, '', 'uidA');
    final before = gps.calls;

    gps.next = _pos(penang.$1, penang.$2); // peranti berpindah
    handleAccountSwitch(c, 'uidA', '');
    await _signIn(c, '', 'uidB');

    expect(gps.calls, greaterThan(before),
        reason: 'lokasi mesti diselesaikan SEMULA selepas tukar akaun');
    final ctx = c.read(makanManaUserContextProvider);
    expect(ctx.loadedUid, 'uidB');
    expect(ctx.currentLat, penang.$1);
    expect(ctx.currentLng, penang.$2);
    // Label Home/Explore: BUKAN "Sekitar KL (lokasi lalai)".
    expect(LocationDisplay.resolve(lat: ctx.currentLat),
        LocationDisplayKind.deviceOrStored);
  });

  test('D1 3-cycle: A → B → A → B without restart never falls back to KL',
      () async {
    final rec = _RecordingSuggestions();
    final c = _container(loc: _FakeLocation(_pos(ipoh.$1, ipoh.$2)), rec: rec);
    addTearDown(c.dispose);

    var current = '';
    for (final uid in const ['uidA', 'uidB', 'uidA', 'uidB']) {
      if (current.isNotEmpty) handleAccountSwitch(c, current, ''); // log keluar
      await _signIn(c, '', uid);
      current = uid;

      await _readHomePreview(c);
      final ctx = c.read(makanManaUserContextProvider);
      expect(ctx.loadedUid, uid);
      expect(ctx.currentLat, ipoh.$1, reason: 'cip/label untuk $uid');
      expect(LocationDisplay.resolve(lat: ctx.currentLat),
          LocationDisplayKind.deviceOrStored);
      expect(rec.last('preview')!['lat'], ipoh.$1, reason: 'preview $uid');
      expect(rec.last('preview')!['lng'], ipoh.$2);
    }
  });

  test('loadForUser: coordinates that arrive DURING hydration survive',
      () async {
    final repo = _GatedRepository(gated: true);
    final c = _container(loc: _FakeLocation(null), repo: repo);
    addTearDown(c.dispose);
    final ctx = c.read(makanManaUserContextProvider.notifier);

    final load = ctx.loadForUser('uidA');
    await Future<void>.delayed(Duration.zero);
    // GPS selesai sebelum Firestore.
    await ctx.updateLocation(ipoh.$1, ipoh.$2, locationGrid: 'g-ipoh');
    ctx.updateLocationState(locationGrid: 'g-ipoh', resolvedState: 'Perak');
    repo.gates['uidA']!.complete();
    await load;

    final state = c.read(makanManaUserContextProvider);
    expect(state.displayName, 'name-uidA', reason: 'hidrasi masih digunakan');
    expect(state.currentLat, ipoh.$1);
    expect(state.currentLng, ipoh.$2);
    expect(state.locationGrid, 'g-ipoh');
    expect(state.locationState, 'Perak');
  });

  test('a stale hydration of the previous account never overwrites the new one',
      () async {
    final repo = _GatedRepository(gated: true);
    final c = _container(loc: _FakeLocation(null), repo: repo);
    addTearDown(c.dispose);
    final ctx = c.read(makanManaUserContextProvider.notifier);

    final loadA = ctx.loadForUser('uidA');
    await Future<void>.delayed(Duration.zero);
    ctx.clear(); // tukar akaun semasa hidrasi A masih berjalan
    final loadB = ctx.loadForUser('uidB');
    await Future<void>.delayed(Duration.zero);

    repo.gates['uidB']!.complete();
    await loadB;
    repo.gates['uidA']!.complete(); // A selesai TERAKHIR
    await loadA;

    final state = c.read(makanManaUserContextProvider);
    expect(state.loadedUid, 'uidB');
    expect(state.displayName, 'name-uidB');
  });

  test('Spin still sends device coordinates when the context lost them',
      () async {
    final rec = _RecordingSuggestions();
    final c = _container(loc: _FakeLocation(_pos(ipoh.$1, ipoh.$2)), rec: rec);
    addTearDown(c.dispose);

    await c.read(locationContextProvider.future);
    c.read(makanManaUserContextProvider.notifier).clear();
    await c.read(spinControllerProvider).spin();

    final payload = rec.last('spin')!;
    expect(payload['lat'], ipoh.$1);
    expect(payload['lng'], ipoh.$2);
  });
}
