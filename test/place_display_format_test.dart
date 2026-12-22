// Step9R A05 finding: Master Registry candidates showed "0.2109165682934049 km"
// and "Harga tidak pasti" despite a known price level. These tests pin the
// rounded distance, the price-category fallback and the honest unknown state.
import 'dart:io';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/core/utils/place_display_format.dart';
import 'package:makan_mana/models/place_summary.dart';

String _t(String key) => '<$key>';
String _read(String path) => File(path).readAsStringSync();

void main() {
  group('formatPlaceDistance', () {
    test('under 1 km is whole metres', () {
      expect(formatPlaceDistance(0.2109165682934049), '211 m');
      expect(formatPlaceDistance(0.05), '50 m');
      expect(formatPlaceDistance(0.9994), '999 m');
      expect(formatPlaceDistance(0.0004), '1 m');
    });

    test('from 1 km is one decimal, including values that round up to 1 km', () {
      expect(formatPlaceDistance(0.9996), '1.0 km');
      expect(formatPlaceDistance(1.2345), '1.2 km');
      expect(formatPlaceDistance(2.2049), '2.2 km');
      expect(formatPlaceDistance(12.34), '12.3 km');
    });

    test('missing, zero, negative or non-finite distances are not shown', () {
      for (final km in [0.0, -1.0, double.nan, double.infinity]) {
        expect(formatPlaceDistance(km), isNull, reason: '$km');
      }
    });
  });

  group('placePriceText', () {
    test('the server estimate wins when present', () {
      expect(placePriceText(priceEstimate: ' RM8 - RM15 ', priceLevel: 3, t: _t),
          'RM8 - RM15');
    });

    test('an empty estimate falls back to the category of a valid priceLevel', () {
      expect(placePriceText(priceEstimate: '', priceLevel: 1, t: _t),
          '<priceCategoryBudget>');
      expect(placePriceText(priceEstimate: '  ', priceLevel: 2, t: _t),
          '<priceCategoryMid>');
      expect(placePriceText(priceEstimate: '', priceLevel: 3, t: _t),
          '<priceCategoryPremium>');
      expect(placePriceText(priceEstimate: '', priceLevel: 4, t: _t),
          '<priceCategoryLuxury>');
    });

    test('neither an estimate nor a valid level means no price evidence', () {
      for (final level in [0, -1, 5]) {
        expect(placePriceText(priceEstimate: '', priceLevel: level, t: _t), isNull,
            reason: '$level');
      }
    });

    test('a response without priceLevel is unknown, not budget', () {
      final missing = PlaceSummary.fromMap({'placeId': 'p', 'name': 'n'});
      expect(missing.priceLevel, 0);
      expect(
          placePriceText(
              priceEstimate: missing.priceEstimate,
              priceLevel: missing.priceLevel,
              t: _t),
          isNull);
      final budget = PlaceSummary.fromMap({'placeId': 'p', 'name': 'n', 'priceLevel': 1});
      expect(budget.priceLevel, 1);
    });

    test('every category has its own string in all four languages', () {
      // t() falls back to Malay, so a missing translation would equal the ms text.
      final ms = AppLocalizations(const Locale('ms'));
      for (final level in [1, 2, 3, 4]) {
        final key = priceCategoryKey(level)!;
        expect(ms.t(key), isNot(key), reason: 'ms $key');
        for (final lang in ['en', 'zh', 'ta']) {
          expect(AppLocalizations(Locale(lang)).t(key), isNot(ms.t(key)),
              reason: '$lang $key');
        }
      }
    });
  });

  group('wiring (source guards)', () {
    const screens = [
      'lib/features/home/home_screen.dart',
      'lib/features/suggestions/suggestion_screen.dart',
      'lib/core/widgets/location_preview_card.dart',
    ];

    test('no raw distance is printed on Home, the suggestion screen or its location card', () {
      for (final path in screens) {
        final src = _read(path);
        expect(src.contains(r"'${place.distanceKm} km'"), isFalse, reason: path);
        expect(src, contains('formatPlaceDistance('), reason: path);
      }
    });

    test('Home and the suggestion screen use the shared price rule, with no menu data', () {
      for (final path in screens.take(2)) {
        final src = _read(path);
        expect(src, contains('placePriceText('), reason: path);
        expect(src.contains('menuItems'), isFalse, reason: path);
      }
      final suggestion = _read(screens[1]);
      expect(suggestion, contains("l.t('priceRangeUnknown')"));
    });
  });
}
