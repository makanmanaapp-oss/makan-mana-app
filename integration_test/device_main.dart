import 'dart:io';

import 'package:flutter/widgets.dart';

import 'eye_check.dart';

/// Semakan yang sama sebagai app biasa, supaya binaan release juga boleh diuji.
/// CI membaca hasilnya daripada log Android atau output app pada iPhone.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox());
  _say('FOOD EYE started');
  try {
    _say('FOOD EYE OK ${await checkFoodEye()}');
  } catch (e) {
    _say('FOOD EYE FAILED $e');
  }
}

void _say(String line) {
  // ignore: avoid_print
  print(line);
  // Pada iPhone, print() hanya masuk ke log sistem.
  if (Platform.isIOS) stdout.writeln(line);
}
