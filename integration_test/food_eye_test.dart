import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'eye_check.dart';

/// Dijalankan pada telefon atau simulator sebenar: model dalam app mesti boleh
/// dibuka dan memberi jawapan yang sama seperti pengiraan rujukan.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('model dalam app mengenal kuetiau goreng', (t) async {
    final report = await checkFoodEye();
    // ignore: avoid_print
    print('FOOD EYE OK $report');
  });
}
