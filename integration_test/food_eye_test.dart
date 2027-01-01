import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:makan_mana/features/pro/food_eye/food_eye_model.dart';

import 'sample_photo.dart';

/// Dijalankan pada telefon atau simulator sebenar: model dalam app mesti boleh
/// dibuka dan memberi jawapan yang sama seperti pengiraan rujukan.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('model dalam app mengenal kuetiau goreng', (t) async {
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
    // ignore: avoid_print
    print('FOOD EYE similarity $same, first ${first.elapsedMilliseconds} ms, '
        'next ${next.elapsedMilliseconds} ms, '
        'top ${look.guesses.first.first.id}');
    expect(got, hasLength(512));
    expect(same, greaterThan(0.99));
    expect(look.isFood, isTrue);
    expect(look.guesses.first.first.id, 'char_kuetiau');
    eye.close();
  });
}
