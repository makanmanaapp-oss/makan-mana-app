import 'dart:convert';
import 'dart:math' as math;

import 'taste_tags.dart';

/// Apa yang orang ini suka dan tak nak, dipelajari daripada leretan dan makan
/// sebenar. Disimpan dalam telefon sahaja, berasingan bagi setiap akaun.
class TasteMemory {
  TasteMemory();

  /// Peraturan produk: kedai yang sudah ditunjuk atau ditolak tidak keluar
  /// lagi dalam 26 jam, walaupun kedai lain tinggal sedikit.
  static const cooldown = Duration(hours: 26);
  static const _halfLife = Duration(days: 45);
  static const _maxShops = 800, _maxMeals = 30;

  final Map<String, _Lean> _tags = {};
  final Map<String, _Seen> _shops = {};
  final List<_Eaten> _meals = [];

  /// Berapa kali "terlalu jauh" berbanding pilihan yang jauh; 0 hingga 1.
  double get stayClose => _stayClose;
  double _stayClose = 0;

  bool get isEmpty => _tags.isEmpty && _shops.isEmpty && _meals.isEmpty;

  /// -1 (tak nak) hingga 1 (suka); 0 jika belum cukup tahu. Beberapa leretan
  /// sahaja tidak cukup untuk menjadi pasti.
  double leaning(String tag, DateTime now) {
    final t = _tags[tag];
    if (t == null) return 0;
    final f = _fade(t.at, now), like = t.like * f, dislike = t.dislike * f;
    return (like - dislike) / (like + dislike + 2.5);
  }

  /// Jenis makanan yang paling disukai, paling kuat dahulu.
  List<String> liked(DateTime now, {double over = 0.15, int limit = 6}) =>
      _strongest(now, (v) => v > over, limit);

  /// Jenis makanan yang kerap ditolak, paling kuat dahulu.
  List<String> disliked(DateTime now, {double over = 0.15, int limit = 6}) =>
      _strongest(now, (v) => v < -over, limit);

  List<String> _strongest(DateTime now, bool Function(double) keep, int limit) {
    final all = [
      for (final tag in _tags.keys)
        if (keep(leaning(tag, now))) (tag, leaning(tag, now).abs())
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (tag, _) in all.take(limit)) tag];
  }

  /// Bila kedai ini boleh dicadangkan semula. Null jika boleh sekarang.
  DateTime? restingUntil(String shopId, DateTime now) {
    final s = _shops[shopId];
    if (s == null) return null;
    final shown = s.shown?.add(cooldown), rejected = s.rejectedUntil;
    final until = shown == null || (rejected != null && rejected.isAfter(shown))
        ? rejected
        : shown;
    return until != null && until.isAfter(now) ? until : null;
  }

  bool likedShop(String shopId) => _shops[shopId]?.liked != null;

  /// Tag makanan yang dimakan sejak [since].
  Set<String> eatenSince(DateTime since) => {
        for (final m in _meals)
          if (m.at.isAfter(since)) ...m.tags
      };

  bool ateAt(String shopId, DateTime since) =>
      _meals.any((m) => m.shopId == shopId && m.at.isAfter(since));

  void shown(String shopId, DateTime now) => _shop(shopId, now).shown = now;

  /// Berminat: leret ke kanan ([weight] 1) atau makan di situ (lebih berat).
  void like(String shopId, Set<String> tags, DateTime now,
      {double weight = 1}) {
    _shop(shopId, now).liked = now;
    _learn(tags, now, like: weight);
  }

  void ate(String shopId, Set<String> tags, DateTime now) {
    like(shopId, tags, now, weight: 2.5);
    _meals.insert(0, _Eaten(now, shopId, tags.where(isTasteTag).toSet()));
    if (_meals.length > _maxMeals) _meals.removeLast();
  }

  /// Ditolak. Leret ke kiri tanpa sebab ("swipe") hanya memberi kesan kecil:
  /// mungkin kedai itu yang tidak kena, bukan jenis makanannya.
  void reject(String shopId, Set<String> tags, DateTime now,
      {String reason = 'swipe'}) {
    final s = _shop(shopId, now);
    s.rejects++;
    final rest = [
      cooldown,
      switch (reason) {
        'recently_ate' => const Duration(days: 3),
        'too_expensive' || 'want_cheaper' => const Duration(days: 2),
        'halal_uncertain' || 'allergy_concern' => const Duration(days: 90),
        _ => cooldown,
      },
      if (s.rejects >= 3) const Duration(days: 30),
    ].reduce((a, b) => a > b ? a : b);
    s.rejectedUntil = now.add(rest);
    switch (reason) {
      case 'too_far' || 'want_nearby':
        _stayClose = math.min(1, _stayClose + 0.25);
      case 'too_expensive' || 'want_cheaper':
        _learn({'pricey'}, now, dislike: 1);
        _learn({'cheap'}, now, like: 0.5);
      case 'want_healthy':
        _learn({'heavy', 'fried'}, now, dislike: 0.5);
        _learn({'light', 'healthy_food'}, now, like: 0.5);
      case 'recently_ate' || 'halal_uncertain' || 'allergy_concern':
        break; // Tiada kaitan dengan selera terhadap jenis makanan ini.
      default:
        _learn(tags, now, dislike: 0.35);
    }
  }

  void _learn(Set<String> tags, DateTime now,
      {double like = 0, double dislike = 0}) {
    for (final tag in tags.where(isTasteTag)) {
      final weight = kKindTags.contains(tag) ? 1.0 : 0.5;
      final t = _tags.putIfAbsent(tag, () => _Lean(0, 0, now));
      final f = _fade(t.at, now);
      t
        ..like = t.like * f + like * weight
        ..dislike = t.dislike * f + dislike * weight
        ..at = now;
    }
  }

  static double _fade(DateTime from, DateTime now) {
    final age = now.difference(from).inMinutes / _halfLife.inMinutes;
    return age <= 0 ? 1 : math.pow(0.5, age).toDouble();
  }

  _Seen _shop(String id, DateTime now) {
    if (!_shops.containsKey(id) && _shops.length >= _maxShops) {
      // Buang yang paling lama; yang masih berehat dibuang terakhir.
      final old = _shops.entries.toList()
        ..sort((a, b) => a.value.latest.compareTo(b.value.latest));
      for (final e in old.take(_maxShops ~/ 8)) {
        _shops.remove(e.key);
      }
    }
    return _shops.putIfAbsent(id, _Seen.new);
  }

  String encode() => jsonEncode({
        'v': 1,
        'far': _stayClose,
        'tags': {
          for (final e in _tags.entries)
            e.key: [
              _short(e.value.like),
              _short(e.value.dislike),
              e.value.at.millisecondsSinceEpoch,
            ]
        },
        'shops': {
          for (final e in _shops.entries)
            e.key: [
              e.value.shown?.millisecondsSinceEpoch,
              e.value.rejectedUntil?.millisecondsSinceEpoch,
              e.value.rejects,
              e.value.liked?.millisecondsSinceEpoch,
            ]
        },
        'meals': [
          for (final m in _meals)
            [m.at.millisecondsSinceEpoch, m.shopId, m.tags.toList()]
        ],
      });

  static double _short(double v) => (v * 1000).roundToDouble() / 1000;

  /// Simpanan yang rosak atau daripada versi lain bermula kosong.
  factory TasteMemory.decode(String? raw) {
    if (raw == null) return TasteMemory();
    DateTime? time(Object? v) =>
        v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      if (map['v'] != 1) return TasteMemory();
      final m = TasteMemory()
        .._stayClose = (map['far'] as num).toDouble().clamp(0.0, 1.0);
      (map['tags'] as Map<String, dynamic>).forEach((tag, v) {
        final [like as num, dislike as num, at] = v as List;
        if (isTasteTag(tag)) {
          m._tags[tag] = _Lean(like.toDouble(), dislike.toDouble(), time(at)!);
        }
      });
      (map['shops'] as Map<String, dynamic>).forEach((id, v) {
        final [shown, until, rejects as int, liked] = v as List;
        m._shops[id] = _Seen()
          ..shown = time(shown)
          ..rejectedUntil = time(until)
          ..rejects = rejects
          ..liked = time(liked);
      });
      for (final v in map['meals'] as List) {
        final [at, id as String, tags as List] = v as List;
        m._meals.add(_Eaten(time(at)!, id, tags.cast<String>().toSet()));
      }
      return m;
    } catch (_) {
      return TasteMemory();
    }
  }

  TasteMemory copy() => TasteMemory.decode(encode());

  void replaceWith(TasteMemory other) {
    final m = other.copy();
    _stayClose = m._stayClose;
    _tags
      ..clear()
      ..addAll(m._tags);
    _shops
      ..clear()
      ..addAll(m._shops);
    _meals
      ..clear()
      ..addAll(m._meals);
  }
}

class _Lean {
  _Lean(this.like, this.dislike, this.at);
  double like, dislike;
  DateTime at;
}

class _Seen {
  DateTime? shown, rejectedUntil, liked;
  int rejects = 0;

  DateTime get latest => [
        DateTime.fromMillisecondsSinceEpoch(0),
        if (shown != null) shown!,
        if (rejectedUntil != null) rejectedUntil!,
        if (liked != null) liked!,
      ].reduce((a, b) => a.isAfter(b) ? a : b);
}

class _Eaten {
  _Eaten(this.at, this.shopId, this.tags);
  final DateTime at;
  final String shopId;
  final Set<String> tags;
}
