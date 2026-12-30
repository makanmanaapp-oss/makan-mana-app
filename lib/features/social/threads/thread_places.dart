/// Jarak dari pengguna ke kedai yang disebut dalam siaran.
///
/// Siaran sengaja tidak menyimpan koordinat. Kedudukan kedai dicari dalam data
/// kedai kita sendiri mengikut nama dan alamat yang dipaparkan pada siaran.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../explore/own_data/own_data_map_controller.dart';
import '../../explore/own_data/own_data_map_providers.dart';
import '../checkin_place.dart';
import '../checkin_place_service.dart';
import '../social_providers.dart';
import 'threads_text.dart';

/// Sejauh mana kedai masih dikira berdekatan.
const nearbyKm = 15.0;

/// Paling banyak kedai dicari dalam satu masa.
const _perRound = 24, _together = 4;

typedef Shop = ({String name, String area});

typedef ShopFinder = Future<List<CheckinPlace>>
    Function(String name, OwnDataPoint near, {required bool everywhere});

final shopFinderProvider = Provider.autoDispose<ShopFinder>((ref) {
  final service = CheckinPlaceService(ref.watch(ownDataSettingsProvider));
  return (name, near, {required everywhere}) => service.search(
        // "Nama (Cawangan)": kurungan itu ditambah oleh app, bukan nama kedai.
        name.replaceAll(RegExp('[()]'), ' '),
        near: near,
        withinKm: everywhere ? null : nearbyKm,
        limit: 20,
      );
});

/// Kedai yang disebut siaran ini, atau null jika siaran tidak menyebut kedai.
Shop? shopOf(Map<String, dynamic> d) {
  final name = (d['placeName'] as String? ?? '').trim();
  if (name.isEmpty) return null;
  final address = (d['placeAddress'] as String? ?? '').trim();
  final area = (d['areaLabel'] as String? ?? '').trim();
  return (name: name, area: address.isNotEmpty ? address : area);
}

/// Pilih kedai yang betul daripada [found]. Banyak kedai berkongsi nama, jadi
/// tanpa alamat yang sepadan nama itu mesti satu-satunya di seluruh negara.
CheckinPlace? sameShop(
  List<CheckinPlace> found, {
  required String name,
  required String area,
}) {
  String key(String s) => foldedWords(s).join(' ');
  final wanted = key(name);
  final named = [
    for (final p in found)
      if (p.lat != null && p.lng != null && key(p.name) == wanted) p,
  ];
  if (area.isEmpty) return named.length == 1 ? named.single : null;
  final at = key(area);
  if (at.isEmpty) return null;
  final here = [
    for (final p in named)
      if (key(p.address) == at ||
          (at.length >= 8 && key(p.address).startsWith(at)))
        p,
  ];
  return here.isEmpty ? null : here.first;
}

class ThreadPlacesState {
  const ThreadPlacesState({
    this.from,
    this.shops = const {},
    this.busy = false,
    this.failed = false,
  });

  /// Kedudukan pengguna semasa kedai dicari.
  final OwnDataPoint? from;

  /// Setiap kedai yang sudah dicari; null bermaksud tiada dalam jangkauan.
  final Map<String, OwnDataPoint?> shops;
  final bool busy, failed;

  static String keyOf(Shop shop) =>
      '${foldText(shop.name)}|${foldText(shop.area)}';

  /// Kedai dalam siaran ini sudah dicari, dijumpai atau tidak.
  bool knows(Map<String, dynamic> post) {
    final shop = shopOf(post);
    return shop == null || shops.containsKey(keyOf(shop));
  }

  /// Carian yang dibuat dari [from] masih sah bagi pengguna di [here].
  bool covers(OwnDataPoint here) =>
      from != null && ownDataDistanceKm(from!, here) <= 2;

  /// Jarak dalam kilometer, atau null jika tidak diketahui atau terlalu jauh.
  double? distanceOf(Map<String, dynamic> post, OwnDataPoint here) {
    final shop = shopOf(post);
    if (shop == null) return null;
    final at = shops[keyOf(shop)];
    if (at == null) return null;
    final km = ownDataDistanceKm(here, at);
    return km <= nearbyKm ? km : null;
  }
}

class ThreadPlaces extends StateNotifier<ThreadPlacesState> {
  ThreadPlaces(this._find) : super(const ThreadPlacesState());

  final ShopFinder _find;
  int _generation = 0;

  /// Cari kedai yang belum dicari bagi [posts], dilihat dari [here].
  Future<void> locate(List<FeedPostData> posts, OwnDataPoint here) async {
    final moved = !state.covers(here);
    if (state.busy && !moved) return;
    final known = moved ? <String, OwnDataPoint?>{} : {...state.shops};
    final todo = <String, Shop>{};
    for (final p in posts) {
      final shop = shopOf(p.data);
      if (shop == null) continue;
      final key = ThreadPlacesState.keyOf(shop);
      if (!known.containsKey(key)) todo[key] = shop;
      if (todo.length == _perRound) break;
    }
    if (todo.isEmpty && !moved) return;
    final mine = ++_generation;
    state = ThreadPlacesState(from: here, shops: known, busy: todo.isNotEmpty);
    var failed = false;
    final queue = todo.entries.toList();
    Future<void> work() async {
      while (queue.isNotEmpty && !failed) {
        final MapEntry(:key, :value) = queue.removeAt(0);
        try {
          final shop = sameShop(
            await _find(value.name, here, everywhere: value.area.isEmpty),
            name: value.name,
            area: value.area,
          );
          known[key] =
              shop == null ? null : (latitude: shop.lat!, longitude: shop.lng!);
        } catch (_) {
          failed = true;
        }
      }
    }

    await Future.wait([for (var i = 0; i < _together; i++) work()]);
    if (!mounted || mine != _generation) return;
    state = ThreadPlacesState(from: here, shops: known, failed: failed);
  }
}

final threadPlacesProvider =
    StateNotifierProvider<ThreadPlaces, ThreadPlacesState>((ref) {
  ref.watch(currentUidProvider);
  return ThreadPlaces((name, near, {required everywhere}) =>
      ref.read(shopFinderProvider)(name, near, everywhere: everywhere));
});
