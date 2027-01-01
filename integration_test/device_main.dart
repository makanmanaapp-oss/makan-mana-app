import 'package:flutter/widgets.dart';

import 'eye_check.dart';

/// Semakan yang sama sebagai app biasa, supaya binaan release juga boleh diuji.
/// Hasilnya dibaca daripada log telefon oleh CI.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox());
  try {
    final report = await checkFoodEye();
    // ignore: avoid_print
    print('FOOD EYE OK $report');
  } catch (e) {
    // ignore: avoid_print
    print('FOOD EYE FAILED $e');
  }
}
