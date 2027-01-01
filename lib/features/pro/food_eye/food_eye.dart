import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../coach/foods.dart';
import 'food_eye_model.dart';

/// Ukuran gambar yang dibaca model.
const kEyeSide = 384;

/// Hasil membaca satu gambar makanan.
class FoodLook {
  const FoodLook(
      {required this.isFood, required this.guesses, this.sure = false});

  final bool isFood;

  /// Tekaan paling hampir dahulu. Setiap tekaan ialah satu jenis hidangan
  /// dengan pilihannya, contohnya nasi lemak biasa atau berlauk ayam.
  final List<List<Food>> guesses;

  /// Tekaan pertama jauh mendahului yang lain.
  final bool sure;
}

/// Membaca makanan dalam gambar. Ujian menggantikannya dengan tiruan.
abstract class FoodReader {
  Future<FoodLook> read(Uint8List photo);
}

/// Model dibuka semasa gambar pertama dan dilepaskan apabila skrin ditutup.
final foodReaderProvider = Provider.autoDispose<FoodReader>((ref) {
  final reader = ModelFoodReader();
  ref.onDispose(reader.close);
  return reader;
});

/// Vektor rujukan bagi setiap hidangan: huraian hidangan, benda yang bukan
/// makanan, dan contoh gambar sebenar. Sumber contoh: docs/FOOD_EYE_SOURCES.csv.
class FoodIndex {
  FoodIndex._(
      this._kinds, this._words, this._other, this._seen, this._seenKind);

  /// [vectors] ialah baris int8 berturut-turut: huraian, bukan makanan, contoh.
  factory FoodIndex.parse(String json, ByteData vectors) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    final dims = m['dims'] as int;
    final kinds = [
      for (final ids in m['kinds'] as List)
        [for (final id in ids as List) foodById(id as String)].nonNulls.toList()
    ];
    final other = m['notFood'] as int;
    final seenKind = (m['examples'] as List).cast<int>();
    final raw = Int8List.sublistView(vectors);
    final rows = [
      for (var at = 0; at < raw.length; at += dims)
        _unit(Int8List.sublistView(raw, at, at + dims))
    ];
    if (rows.length != kinds.length + other + seenKind.length) {
      throw const FormatException('food_eye index');
    }
    final seenAt = kinds.length + other;
    return FoodIndex._(kinds, rows.sublist(0, kinds.length),
        rows.sublist(kinds.length, seenAt), rows.sublist(seenAt), seenKind);
  }

  static Future<FoodIndex> load() async => FoodIndex.parse(
      await rootBundle.loadString('assets/food_eye/index_v1.json'),
      await rootBundle.load('assets/food_eye/index_v1.bin'));

  final List<List<Food>> _kinds;
  final List<Float32List> _words, _other, _seen;
  final List<int> _seenKind;

  /// Susun hidangan mengikut persamaannya dengan vektor gambar.
  FoodLook look(List<num> photo) {
    final p = _unit(photo);
    final words = [for (final w in _words) _dot(w, p)];
    final gap =
        words.reduce(math.max) - _other.map((o) => _dot(o, p)).reduce(math.max);

    // Purata dua contoh yang paling serupa bagi setiap hidangan.
    final best = List.filled(_kinds.length, double.nan);
    final next = List.filled(_kinds.length, double.nan);
    for (final (i, kind) in _seenKind.indexed) {
      final s = _dot(_seen[i], p);
      if (best[kind].isNaN || s > best[kind]) {
        next[kind] = best[kind];
        best[kind] = s;
      } else if (next[kind].isNaN || s > next[kind]) {
        next[kind] = s;
      }
    }
    final seen = [
      for (final (i, b) in best.indexed) next[i].isNaN ? b : (b + next[i]) / 2
    ];

    final byWords = _spread(words), bySeen = _spread(seen);
    final score = [
      for (final (i, w) in byWords.indexed)
        // Tiada contoh gambar: huraian sahaja, dengan had supaya ia tidak
        // mengatasi hidangan yang disokong gambar.
        w + (bySeen[i].isNaN ? math.min(w, 0.8) : bySeen[i])
    ];
    final order = [
      for (final (i, k) in _kinds.indexed)
        if (k.isNotEmpty) i
    ]..sort((a, b) => score[b].compareTo(score[a]));
    return FoodLook(
      isFood: gap >= 0.02,
      guesses: [for (final i in order.take(10)) _kinds[i]],
      sure: score[order[0]] - score[order[1]] >= 1,
    );
  }

  static double _dot(Float32List a, Float32List b) {
    var sum = 0.0;
    for (var i = 0; i < a.length; i++) {
      sum += a[i] * b[i];
    }
    return sum;
  }

  static Float32List _unit(List<num> v) {
    var sum = 0.0;
    for (final x in v) {
      sum += x * x;
    }
    final size = math.sqrt(sum);
    final out = Float32List(v.length);
    for (var i = 0; i < v.length; i++) {
      out[i] = v[i] / size;
    }
    return out;
  }

  /// Jarak daripada purata dalam sisihan piawai. NaN dibiarkan.
  static List<double> _spread(List<double> v) {
    final known = v.where((x) => !x.isNaN);
    final mean = known.reduce((a, b) => a + b) / known.length;
    final variance =
        known.fold(0.0, (s, x) => s + (x - mean) * (x - mean)) / known.length;
    final sd = math.sqrt(variance);
    return [for (final x in v) (x - mean) / sd];
  }
}

/// Gambar menjadi angka untuk model: 384×384, tiga warna berasingan, -1..1.
/// Arah putaran daripada telefon sudah diambil kira oleh Flutter.
Future<Float32List> photoNumbers(Uint8List photo) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(photo);
  final codec =
      await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
    final shrink = math.max(w, h) / 1600;
    return shrink <= 1
        ? const ui.TargetImageSize()
        : ui.TargetImageSize(
            width: (w / shrink).round(), height: (h / shrink).round());
  });
  final image = (await codec.getNextFrame()).image;
  try {
    final data = await image.toByteData();
    return await compute(
        _shrink, (data!.buffer.asUint8List(), image.width, image.height));
  } finally {
    image.dispose();
    codec.dispose();
  }
}

Float32List _shrink((Uint8List, int, int) source) {
  final (rgba, width, height) = source;
  const side = kEyeSide;
  final across = _weights(width), down = _weights(height);
  final rows = Float32List(height * side * 3);
  for (var y = 0, o = 0; y < height; y++) {
    for (final (from, weights) in across) {
      var r = 0.0, g = 0.0, b = 0.0;
      var at = (y * width + from) * 4;
      for (final w in weights) {
        r += rgba[at] * w;
        g += rgba[at + 1] * w;
        b += rgba[at + 2] * w;
        at += 4;
      }
      rows[o++] = r;
      rows[o++] = g;
      rows[o++] = b;
    }
  }
  const area = side * side;
  final out = Float32List(area * 3);
  for (final (y, (from, weights)) in down.indexed) {
    for (var x = 0; x < side; x++) {
      for (var c = 0; c < 3; c++) {
        var sum = 0.0;
        var at = (from * side + x) * 3 + c;
        for (final w in weights) {
          sum += rows[at] * w;
          at += side * 3;
        }
        out[c * area + y * side + x] = sum / 127.5 - 1;
      }
    }
  }
  return out;
}

/// Penapis segi tiga yang sama seperti semasa vektor rujukan dibuat, supaya
/// gambar besar tidak menjadi bergerigi.
List<(int, Float32List)> _weights(int size) {
  final scale = size / kEyeSide, reach = math.max(scale, 1.0);
  return [
    for (var i = 0; i < kEyeSide; i++)
      () {
        final centre = (i + 0.5) * scale;
        final from = math.max(0, (centre - reach + 0.5).floor());
        final to = math.min(size, (centre + reach + 0.5).floor());
        final w = Float32List(to - from);
        var sum = 0.0;
        for (var k = from; k < to; k++) {
          final v = math.max(0.0, 1 - ((k + 0.5 - centre) / reach).abs());
          w[k - from] = v;
          sum += v;
        }
        for (var k = 0; k < w.length; k++) {
          w[k] /= sum;
        }
        return (from, w);
      }()
  ];
}
