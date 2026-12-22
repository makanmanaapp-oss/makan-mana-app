/// Distance and price text for place cards and the suggestion screen.
///
/// Pure functions, so the rules are unit-tested directly instead of through
/// widgets.
library;

/// Rounded distance: whole metres under 1 km ("211 m"), otherwise one decimal
/// ("1.2 km").
///
/// Master Registry candidates arrive with full precision (for example
/// 0.2109165682934049), which used to be printed as-is. Returns null for a
/// missing, zero, negative or non-finite distance, so each caller keeps its own
/// "unknown" wording.
String? formatPlaceDistance(double km) {
  if (!km.isFinite || km <= 0) return null;
  final metres = (km * 1000).round();
  if (metres < 1000) return '${metres < 1 ? 1 : metres} m';
  return '${(metres / 1000).toStringAsFixed(1)} km';
}

/// Localization key of the price category for a known `priceLevel`, or null.
///
/// Same scale as the server (`priceLevelFromRange` in
/// functions/src/domain/places/canonical/masterRegistryCandidate.ts):
/// 1 budget, 2 mid, 3 premium, 4 luxury. 0 is explicitly unknown and is never
/// shown as cheap.
String? priceCategoryKey(int priceLevel) => switch (priceLevel) {
      1 => 'priceCategoryBudget',
      2 => 'priceCategoryMid',
      3 => 'priceCategoryPremium',
      4 => 'priceCategoryLuxury',
      _ => null,
    };

/// Price text for a place: the server's `priceEstimate` when present, else the
/// category of a valid `priceLevel`, else null (no price evidence; the caller
/// decides whether to show "Harga tidak pasti" or nothing).
///
/// It takes no menu data on purpose: one menu item's price is not an estimate
/// for the whole outlet.
String? placePriceText({
  required String priceEstimate,
  required int priceLevel,
  required String Function(String key) t,
}) {
  final estimate = priceEstimate.trim();
  if (estimate.isNotEmpty) return estimate;
  final key = priceCategoryKey(priceLevel);
  return key == null ? null : t(key);
}
