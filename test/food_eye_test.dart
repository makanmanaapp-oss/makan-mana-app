import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/features/coach/foods.dart';
import 'package:makan_mana/features/pro/food_eye/food_eye.dart';
import 'package:makan_mana/features/pro/food_eye/food_eye_model.dart';

/// Pembaca gambar makanan: penyediaan gambar dan susunan tekaan mesti sama
/// dengan pengiraan yang digunakan untuk mengukur ketepatannya.
void main() {
  final index =
      jsonDecode(File('assets/food_eye/index_v1.json').readAsStringSync())
          as Map;
  final sample =
      jsonDecode(File('test/fixtures/food_eye.json').readAsStringSync()) as Map;

  FoodIndex load() => FoodIndex.parse(
      File('assets/food_eye/index_v1.json').readAsStringSync(),
      ByteData.sublistView(
          File('assets/food_eye/index_v1.bin').readAsBytesSync()));

  test('tekaan sama dengan pengiraan rujukan', () {
    final eye = load();
    for (final s in sample['looks'] as List) {
      final look =
          eye.look(Int8List.sublistView(base64Decode(s['vector'] as String)));
      expect([for (final g in look.guesses) g.first.id], s['top']);
      expect(look.isFood, s['isFood'], reason: '${s['top']}');
      expect(look.sure, s['sure'], reason: '${s['top']}');
    }
  });

  testWidgets('gambar menjadi angka yang sama seperti rujukan', (t) async {
    await t.runAsync(() async {
      final numbers = await photoNumbers(
          File('test/fixtures/food_eye_pattern.png').readAsBytesSync());
      expect(numbers, hasLength(3 * kEyeSide * kEyeSide));
      for (final MapEntry(:key, :value)
          in (sample['pattern'] as Map<String, dynamic>).entries) {
        // Satu aras warna ialah 1/127.5.
        expect(numbers[int.parse(key)], closeTo(value as num, 0.012),
            reason: key);
      }
    });
  });

  test('setiap tekaan ialah makanan yang ada dalam senarai', () {
    final kinds = index['kinds'] as List;
    expect(kinds.length, greaterThan(200));
    for (final ids in kinds) {
      expect(ids as List, isNotEmpty);
      for (final id in ids) {
        expect(foodById(id as String), isNotNull, reason: id);
      }
    }
  });

  test('model dibawa bersama app dan setiap contoh ada sumbernya', () {
    expect(File(kEyeModel).lengthSync(), inInclusiveRange(20 << 20, 40 << 20));
    final sources = File('docs/FOOD_EYE_SOURCES.csv').readAsLinesSync();
    expect(sources, hasLength((index['examples'] as List).length + 1));
    for (final line in sources.skip(1)) {
      expect(line, matches(RegExp(r',(CC|Public domain)[^,]*$')));
    }
  });

  test('gambar tidak meninggalkan telefon', () {
    final code = [
      File('lib/features/pro/calorie_scan_screen.dart'),
      ...Directory('lib/features/pro/food_eye').listSync().cast<File>(),
    ].map((f) => f.readAsStringSync()).join();
    expect(
        code,
        isNot(matches(RegExp(
            'cloud_functions|firebase_|package:http|HttpClient|supabase',
            caseSensitive: false))));
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      expect(f.readAsStringSync(),
          isNot(matches(RegExp('scanCalories|saveScanMeal|Gemini|Vertex AI'))),
          reason: f.path);
    }
  });
}
