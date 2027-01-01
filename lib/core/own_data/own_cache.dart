import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/foundation.dart';

typedef OwnAsk = Future<Map<String, dynamic>> Function(String action,
    [Map<String, Object?> item]);

/// Jawapan pelayan sendiri yang disimpan dalam ingatan, supaya setiap skrin
/// menunjukkan perkara yang sama: satu perubahan kelihatan di mana-mana.
///
/// Tiada sambungan hidup. Yang sudah diketahui dipapar terus, kemudian jawapan
/// terkini; skrin yang perlu sentiasa baharu memanggil [refresh].
abstract class OwnCache {
  OwnCache({required this.uid, required this.photos, DateTime Function()? now})
      : now = now ?? DateTime.now;

  final String uid;

  /// Alamat simpanan gambar; laluan gambar disambung selepasnya.
  final String photos;

  @protected
  final DateTime Function() now;

  /// Cukup untuk beberapa skrin yang dibuka serentak berkongsi satu jawapan.
  static const together = Duration(seconds: 2);

  final _changes = StreamController<void>.broadcast(sync: true);

  /// Yang sedang dipapar, dan cara membacanya semula.
  final _shown = <String, (int, Future<void> Function())>{};
  final _loading = <String, Future<void>>{};
  final _loaded = <String, DateTime>{};

  void dispose() => unawaited(_changes.close());

  @protected
  bool get closed => _changes.isClosed;

  @protected
  void tell() {
    if (!closed) _changes.add(null);
  }

  /// Baca semula yang sedang dipapar, atau hanya yang dipilih [only]. Yang
  /// gagal kekal seperti sedia ada. Kunci `of:` menjaga umurnya sendiri.
  Future<void> refresh(
          {Duration olderThan = Duration.zero,
          bool Function(String key)? only}) =>
      Future.wait([
        for (final MapEntry(:key, value: (_, load)) in _shown.entries.toList())
          if (!key.startsWith('of:') &&
              (only == null || only(key)) &&
              !fresh(key, olderThan))
            _load(key, load).catchError((Object _) {}),
      ]);

  /// [key] sudah lapuk: dibaca semula sekarang jika sedang dipapar, atau
  /// apabila ia dipapar semula.
  @protected
  void stale(String key) {
    _loaded.remove(key);
    if (_shown[key] case (_, final load)?) {
      unawaited(_load(key, load).catchError((Object _) {}));
    }
  }

  @protected
  bool fresh(String key, Duration within) {
    final at = _loaded[key];
    return at != null && now().difference(at) < within;
  }

  /// [key] baru sahaja diterima bersama jawapan lain.
  @protected
  void received(String key) => _loaded[key] = now();

  Future<void> _load(String key, Future<void> Function() load) {
    if (_loading[key] case final running?) return running;
    final Future<void> work =
        load().then((_) => received(key)).whenComplete(() {
      // Bukan `=>`: whenComplete menunggu apa yang dipulangkan, iaitu dirinya.
      _loading.remove(key);
    });
    _loading[key] = work;
    return work;
  }

  /// Yang sudah diketahui dipapar terus, kemudian jawapan terkini. Ralat hanya
  /// dipapar jika tiada apa-apa untuk ditunjuk.
  @protected
  Stream<T> watch<T extends Object>(
          String key, T? Function() pick, Future<void> Function() load,
          {Duration lasts = together}) =>
      Stream.multi((out) {
        T? last;
        void emit() {
          final now = pick();
          if (out.isClosed || now == null || same(now, last)) return;
          last = now;
          out.add(now);
        }

        final changes = _changes.stream.listen((_) => emit());
        _shown[key] = ((_shown[key]?.$1 ?? 0) + 1, load);
        out.onCancel = () {
          final (count, load) = _shown[key]!;
          count == 1 ? _shown.remove(key) : _shown[key] = (count - 1, load);
          return changes.cancel();
        };
        emit();
        if (fresh(key, lasts)) return;
        _load(key, load).then((_) => emit(),
            onError: (Object error, StackTrace stack) {
          if (last == null && !out.isClosed) out.addError(error, stack);
        });
      });

  @protected
  bool same(Object a, Object? b) =>
      a is List<Object?> && b is List<Object?> ? listEquals(a, b) : a == b;

  // ----------------------------------------------------------- jawapan

  static Iterable<Map<String, dynamic>> maps(Object? list) =>
      (list as List? ?? const []).cast<Map<String, dynamic>>();

  /// Bentuk yang sama seperti rekod lama: masa sebagai [Timestamp], gambar
  /// sebagai alamat penuh, yang kosong tidak disebut.
  @protected
  Map<String, dynamic> data(Map<String, dynamic> map) => {
        for (final MapEntry(:key, :value) in map.entries)
          if (value != null)
            key: switch (key) {
              'createdAt' ||
              'editedAt' ||
              'updatedAt' ||
              'joinedAt' =>
                Timestamp.fromDate(DateTime.parse(value as String)),
              'photoUrl' || 'imageUrl' => photo(value as String),
              'imageUrls' => [
                  for (final path in value as List) photo(path as String)
                ],
              _ => value,
            },
      };

  @protected
  String photo(String path) =>
      path.startsWith('https://') ? path : '$photos/$path';

  static bool equal(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.entries
              .every((e) => b.containsKey(e.key) && equal(e.value, b[e.key]));
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!equal(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  /// [old] jika isinya sama, jadi yang memaparnya tidak dilukis semula.
  static T kept<T>(T? old, T now) => old != null && equal(old, now) ? old : now;
}
