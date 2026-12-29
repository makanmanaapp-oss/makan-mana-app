import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/services/event_logger.dart';

void main() {
  test('activity keeps an area of about 2 km, never the finer search grid', () {
    // Two points about 600 m apart fall in the same recorded area.
    expect(EventLogger.coarseArea(3.2301, 101.4203), '3.24,101.42');
    expect(EventLogger.coarseArea(3.2349, 101.4241), '3.24,101.42');
    for (final p in [(3.14789, 101.69531), (5.41412, 100.32881), (-1.234, 110.987)]) {
      final area = EventLogger.coarseArea(p.$1, p.$2)!;
      for (final part in area.split(',')) {
        expect(part, matches(RegExp(r'^-?\d+\.\d[02468]$')));
      }
    }
    expect(EventLogger.coarseArea(null, 101.4), isNull);
    expect(EventLogger.coarseArea(3.2, null), isNull);
  });
}
