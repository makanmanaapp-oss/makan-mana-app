import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:makan_mana/features/pro/food_eye/food_eye_model.dart';

import 'sample_photo.dart';

/// Buka model dalam app, baca gambar contoh dan banding dengan pengiraan
/// rujukan. Pulangkan ringkasan, atau lempar ralat jika jawapannya berbeza.
Future<String> checkFoodEye() async {
  final photo = base64Decode(samplePhoto);
  final want = Int8List.sublistView(base64Decode(sampleVector));
  final eye = ModelFoodReader();

  final first = Stopwatch()..start();
  final got = await eye.vector(photo);
  first.stop();
  var dot = 0.0, a = 0.0, b = 0.0;
  for (var i = 0; i < want.length; i++) {
    dot += got[i] * want[i];
    a += got[i] * got[i];
    b += want[i] * want[i];
  }
  final same = dot / math.sqrt(a * b);

  final next = Stopwatch()..start();
  final look = await eye.read(photo);
  next.stop();
  eye.close();

  final top = look.guesses.first.first.id;
  final report = 'similarity ${same.toStringAsFixed(4)}, '
      'first ${first.elapsedMilliseconds} ms, '
      'next ${next.elapsedMilliseconds} ms, top $top';
  if (got.length != want.length ||
      same < 0.99 ||
      !look.isFood ||
      top != 'char_kuetiau') {
    throw StateError(report);
  }
  return report;
}
