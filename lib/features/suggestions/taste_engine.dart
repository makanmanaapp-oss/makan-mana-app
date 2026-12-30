import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/own_data/taste_shops.dart';
import '../../core/providers.dart';
import '../../core/providers/location_context_provider.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../../core/taste/taste_memory.dart';
import '../../core/taste/taste_ranker.dart';
import '../../core/utils/shop_labels.dart';
import '../../models/place_summary.dart';
import '../../models/user_profile.dart';
import '../explore/own_data/own_data_map_providers.dart';
import '../shop_hours/shop_hours_panel.dart' show shopHoursClockProvider;

final tasteShopsRepositoryProvider = Provider<TasteShopsRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return TasteShopsRepository(ref.watch(ownDataSettingsProvider), client);
});

final tasteRandomProvider = Provider<Random>((ref) => Random());

/// Cadangan daripada kedai MakanMana sendiri, disusun dalam telefon.
final tasteEngineProvider = Provider<TasteEngine>((ref) => TasteEngine(ref));

/// Benar jika app ini membaca kedai sendiri dan bukan pelayan cadangan.
final ownTasteProvider = Provider<bool>((ref) {
  final s = ref.watch(ownDataSettingsProvider);
  return s.enabled && s.configured;
});

/// Kenapa tiada cadangan: setiap satu ada mesej sendiri.
enum TasteProblem {
  noLocation('tasteNoLocation'),
  unavailable('placesUnavailableTitle'),
  empty('placesEmptyAreaTitle'),
  noneSuit('tasteNoneSuit'),
  allSeen('tasteAllSeen');

  const TasteProblem(this.textKey);
  final String textKey;
}

class TasteUnavailable implements Exception {
  const TasteUnavailable(this.problem);
  final TasteProblem problem;
}

/// Satu susunan kad: kad seterusnya dipilih ketika diperlukan, jadi ia
/// mengambil kira leretan sebelumnya.
class TasteDeck {
  TasteDeck(this._engine, this._ranker, this._shops, this.size,
      [List<TasteShop> before = const []])
      : _drawn = [...before];
  final TasteEngine _engine;
  final TasteRanker _ranker;
  final List<TasteShop> _shops;

  /// Berapa kad paling banyak dalam susunan ini.
  final int size;
  final List<TasteShop> _drawn;

  PlaceSummary? draw() {
    if (_drawn.length >= size) return null;
    final pick = _ranker.next(_shops, _drawn);
    if (pick == null) return null;
    _drawn.add(pick.shop);
    return _engine._summary(pick);
  }

  /// Kedai lain yang turut boleh terpilih, untuk dipaparkan semasa spin
  /// berputar. Yang tidak sesuai dengan pengguna tidak pernah disertakan.
  List<({String name, String kind})> others(String placeId, int count) {
    final found = <String, ({String name, String kind})>{};
    for (final shop in _shops) {
      if (found.length == count) break;
      if (shop.id == placeId || !_ranker.suits(shop) || _ranker.resting(shop)) {
        continue;
      }
      final seen = _engine._summary(_ranker.score(shop));
      found.putIfAbsent(
          seen.name, () => (name: seen.name, kind: seen.cuisine));
    }
    return found.values.toList();
  }

  /// Kembalikan kad yang belum dilihat.
  void putBack(PlaceSummary place) =>
      _drawn.removeWhere((s) => s.id == place.placeId);
}

class TasteEngine {
  TasteEngine(this._ref);
  final Ref _ref;

  static const spinCards = 15, homeCards = 6, nearbyPlaces = 40;
  static const _fresh = Duration(minutes: 10);

  TasteMemory _memory = TasteMemory();
  String? _memoryOf;
  ({String key, DateTime at, TastePool pool})? _cache;
  final Map<String, TasteShop> _known = {};

  String get _uid {
    final uid = _ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    return uid.isEmpty ? 'guest' : uid;
  }

  DateTime get _now => _ref.read(shopHoursClockProvider)();

  TasteMemory get memory {
    final uid = _uid;
    if (_memoryOf != uid) {
      _memory =
          TasteMemory.decode(_ref.read(appPrefsProvider).tasteMemoryFor(uid));
      _memoryOf = uid;
    }
    return _memory;
  }

  void _save() => unawaited(_ref
      .read(appPrefsProvider)
      .setTasteMemoryFor(_uid, _memory.encode())
      .catchError((Object e) => debugPrint('MakanMana: ingatan selera: $e')));

  /// Lupakan semua yang dipelajari untuk akaun ini.
  Future<void> forget() async {
    _memory = TasteMemory();
    _memoryOf = _uid;
    await _ref.read(appPrefsProvider).setTasteMemoryFor(_uid, null);
  }

  Future<TasteProfile> _profile() async {
    final ctx = _ref.read(makanManaUserContextProvider);
    UserProfile? saved;
    try {
      saved = await _ref
          .read(loadedUserProfileProvider.future)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Guna apa yang sudah ada dalam konteks app.
    }
    saved ??= UserProfile(
      uid: ctx.uid,
      dietType: ctx.dietType,
      halalPreference: ctx.halalPreference,
      budgetMin: ctx.budgetMin,
      budgetMax: ctx.budgetMax,
      favoriteCuisines: ctx.favoriteCuisines,
      spicyPreference: ctx.spicyPreference,
    );
    return TasteProfile.from(saved,
        moreAllergies: ctx.allergies, distanceKm: ctx.preferredDistanceKm);
  }

  /// Penyusun dan kedai sekitar. [fresh] membaca semula (spin); jika tidak,
  /// bacaan yang belum lama digunakan semula.
  Future<(TasteRanker, TastePool)> _around(
      {String? mood, bool fresh = false}) async {
    final loc = await _ref.read(locationContextProvider.future);
    final lat = loc.lat, lng = loc.lng;
    if (!loc.hasLocation || lat == null || lng == null) {
      throw const TasteUnavailable(TasteProblem.noLocation);
    }
    final profile = await _profile();
    final radius = loc.radiusMeters > 0 ? loc.radiusMeters : 3000;
    final moment = TasteMoment(
      now: _now,
      mood: mood ?? _ref.read(makanManaUserContextProvider).selectedMood,
      radiusKm: radius / 1000,
    );
    final random = _ref.read(tasteRandomProvider);
    final ranker = TasteRanker(profile, memory, moment, random: random);
    final wanted = TasteRanker.wanted(profile, memory, moment);
    final key = [
      (lat * 1000).round(),
      (lng * 1000).round(),
      radius,
      moment.meal?.name,
      ...wanted,
    ].join('|');
    final cached = _cache;
    if (!fresh &&
        cached != null &&
        cached.key == key &&
        moment.now.difference(cached.at).abs() < _fresh) {
      return (ranker, cached.pool);
    }
    try {
      Future<TastePool> read() =>
          _ref.read(tasteShopsRepositoryProvider).near(lat, lng,
              radiusMeters: radius,
              wanted: wanted,
              meal: moment.meal,
              seed: '${random.nextInt(1 << 31)}');
      var pool = await read();
      // Kebanyakannya sudah dilihat: ambil sekali lagi dengan nasib lain.
      if (fresh &&
          pool.total > pool.shops.length &&
          _usable(ranker, pool).length < spinCards) {
        final more = await read();
        final byId = {for (final s in pool.shops) s.id: s}
          ..addAll({for (final s in more.shops) s.id: s});
        pool = (shops: byId.values.toList(), total: more.total);
      }
      _cache = (key: key, at: moment.now, pool: pool);
      if (_known.length > 2000) _known.clear();
      for (final s in pool.shops) {
        _known[s.id] = s;
      }
      return (ranker, pool);
    } catch (e) {
      debugPrint('MakanMana: kedai selera tidak dapat dibaca: $e');
      throw const TasteUnavailable(TasteProblem.unavailable);
    }
  }

  static List<TasteShop> _usable(TasteRanker r, TastePool pool) => [
        for (final s in pool.shops)
          if (r.suits(s) && !r.resting(s)) s
      ];

  /// Susunan kad baru. [first] ialah kad yang sudah terbuka, jika ada.
  /// Melontar [TasteUnavailable] jika tiada satu pun untuk ditunjuk.
  Future<TasteDeck> open(
      {required int cards,
      String? mood,
      bool fresh = false,
      PlaceSummary? first}) async {
    final (ranker, pool) = await _around(mood: mood, fresh: fresh);
    if (first == null && _usable(ranker, pool).isEmpty) {
      throw TasteUnavailable(pool.shops.isEmpty
          ? TasteProblem.empty
          : pool.shops.any(ranker.suits)
              ? TasteProblem.allSeen
              : TasteProblem.noneSuit);
    }
    final opened = first == null ? null : _known[first.placeId];
    return TasteDeck(
        this, ranker, pool.shops, cards, [if (opened != null) opened]);
  }

  /// Senarai berdekatan: yang dekat dan kena selera dahulu. Kedai yang sudah
  /// dilihat tetap disenaraikan.
  Future<List<PlaceSummary>> nearby() async =>
      [for (final s in await nearbyWithTags()) s.place];

  /// Seperti [nearby], bersama jenis makanan setiap kedai (untuk jurulatih).
  Future<List<({PlaceSummary place, Set<String> tags})>> nearbyWithTags(
      {int limit = nearbyPlaces}) async {
    final (ranker, pool) = await _around();
    final picks = [
      for (final s in pool.shops)
        if (ranker.suits(s)) ranker.score(s)
    ];
    if (picks.isEmpty) {
      throw TasteUnavailable(
          pool.shops.isEmpty ? TasteProblem.empty : TasteProblem.noneSuit);
    }
    double order(TastePick p) =>
        p.score - 0.12 * p.shop.meters / 1000 - (p.lastResort ? 1 : 0);
    picks.sort((a, b) => order(b).compareTo(order(a)));
    return [
      for (final p in picks.take(limit))
        (place: _summary(p), tags: p.shop.tags)
    ];
  }

  PlaceSummary _summary(TastePick pick) {
    final base = placeSummaryFromOwnData(pick.shop.place);
    return PlaceSummary(
      placeId: base.placeId,
      canonicalPlaceId: base.canonicalPlaceId,
      name: base.name,
      cuisine: base.cuisine,
      emoji: base.emoji,
      rating: 0,
      userRatingCount: 0,
      priceLevel: base.priceLevel,
      distanceKm: pick.shop.meters / 1000,
      isOpen: pick.open ?? base.isOpen,
      address: base.address,
      matchScore: pick.match,
      matchReasonKeys: pick.reasons,
      negativeSignals: pick.cautions,
      source: base.source,
      lat: base.lat,
      lng: base.lng,
    );
  }

  Set<String> _tags(String id) => _known[id]?.tags ?? const {};

  void shown(PlaceSummary p) {
    memory.shown(p.placeId, _now);
    _save();
  }

  void like(PlaceSummary p) {
    memory.like(p.placeId, _tags(p.placeId), _now);
    _save();
  }

  void ate(PlaceSummary p) {
    memory.ate(p.placeId, _tags(p.placeId), _now);
    _save();
  }

  /// Pulangkan ingatan sebelum penolakan ini, supaya ia boleh dibatalkan.
  TasteMemory reject(PlaceSummary p, String reason) {
    final before = memory.copy();
    memory.reject(p.placeId, _tags(p.placeId), _now, reason: reason);
    _save();
    return before;
  }

  void restore(TasteMemory before) {
    // Penyusun yang sedang digunakan memegang objek yang sama.
    memory.replaceWith(before);
    _save();
  }
}
