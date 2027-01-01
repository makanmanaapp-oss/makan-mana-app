import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'food_eye.dart';

/// Nama fail berubah setiap kali model berubah: telefon menyimpan salinannya.
const kEyeModel = 'assets/food_eye/eye_v1.onnx';

/// Membaca gambar dengan model yang dibawa bersama app. Gambar tidak keluar
/// daripada telefon dan internet tidak diperlukan.
///
/// Model: PE-Core-S-16-384 (Meta, Apache-2.0), dimampatkan kepada 8-bit.
class ModelFoodReader implements FoodReader {
  Future<OrtSession>? _session;
  Future<FoodIndex>? _index;
  Future<void> _last = Future.value();
  bool _closed = false;

  @override
  Future<FoodLook> read(Uint8List photo) async =>
      (await (_index ??= FoodIndex.load())).look(await vector(photo));

  /// Vektor gambar: gambar yang serupa mempunyai vektor yang hampir sama.
  Future<List<double>> vector(Uint8List photo) {
    final work = _last.then((_) => _vector(photo));
    _last = work.then((_) {}, onError: (_) {});
    return work;
  }

  Future<List<double>> _vector(Uint8List photo) async {
    final numbers = await photoNumbers(photo);
    final session = await _open();
    final input = await OrtValue.fromList(numbers, [1, 3, kEyeSide, kEyeSide]);
    try {
      final output = (await session.run({'gambar': input}))['vektor']!;
      try {
        return (await output.asFlattenedList()).cast<double>().toList();
      } finally {
        await output.dispose();
      }
    } finally {
      await input.dispose();
    }
  }

  Future<OrtSession> _open() async {
    if (_closed) throw StateError('closed');
    try {
      return await (_session ??=
          OnnxRuntime().createSessionFromAsset(kEyeModel));
    } catch (_) {
      _session = null; // Cubaan seterusnya membuka semula.
      rethrow;
    }
  }

  /// Model dilepaskan selepas bacaan terakhir selesai.
  void close() {
    _closed = true;
    unawaited(_last.then((_) async {
      final session = _session;
      if (session != null) await (await session).close();
    }).catchError((Object _) {}));
  }
}
