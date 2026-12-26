import 'dart:convert';

enum OwnDataProblem { unavailable, invalidResponse, areaTooLarge }

class OwnDataException implements Exception {
  const OwnDataException(this.problem);
  final OwnDataProblem problem;
}

class OwnDataBounds {
  const OwnDataBounds(this.south, this.north, this.west, this.east);
  final double south, north, west, east;
  bool get valid =>
      [south, north, west, east].every((v) => v.isFinite) &&
      south >= -90 &&
      north <= 90 &&
      west >= -180 &&
      east <= 180 &&
      north > south &&
      east > west;
  bool get searchable => valid && north - south <= 1 && east - west <= 1;
  bool contains(OwnDataPlace p) =>
      p.latitude >= south &&
      p.latitude <= north &&
      p.longitude >= west &&
      p.longitude <= east;
  @override
  bool operator ==(Object other) =>
      other is OwnDataBounds &&
      south == other.south &&
      north == other.north &&
      west == other.west &&
      east == other.east;
  @override
  int get hashCode => Object.hash(south, north, west, east);
}

/// Typed public projection, with no retained source/private payload.
class OwnDataPlace {
  const OwnDataPlace({
    required this.publicationId,
    required this.canonicalId,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.businessStatus,
    required this.halalStatus,
    required this.publishedAt,
    required this.reviewed,
    this.branch,
    this.address,
    this.category,
    this.priceRange,
  });
  final String publicationId, canonicalId, name, businessStatus, halalStatus;
  final String? branch, address, category, priceRange;
  final double latitude, longitude;
  final DateTime publishedAt;

  /// False for a shop taken from open data that nobody at MakanMana has checked.
  final bool reviewed;

  /// IDs of shops from open data. They have no MakanMana record behind them, so
  /// anything that needs one (such as a vouch) is not offered.
  static const sourceIdPrefix = 'src-';
  bool get hasMakanManaRecord =>
      reviewed && !canonicalId.startsWith(sourceIdPrefix);
  factory OwnDataPlace.fromJson(Map<String, dynamic> row) {
    Never invalid() =>
        throw const OwnDataException(OwnDataProblem.invalidResponse);
    String? text(String key, int max, {bool required = false}) {
      final v = row[key];
      if (v == null && !required) return null;
      if (v is! String || v.trim().isEmpty || v.length > max) invalid();
      return v;
    }

    final id = text('canonical_place_id', 256, required: true)!;
    final publication = text('publication_id', 36, required: true)!;
    if (id.trim() != id ||
        !RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(publication)) {
      invalid();
    }
    final lat = row['latitude'], lng = row['longitude'];
    if (lat is! num ||
        lng is! num ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180 ||
        (lat == 0 && lng == 0)) {
      invalid();
    }
    final business = text('business_status', 30, required: true)!;
    final halal = text('halal_status', 30, required: true)!;
    final price = text('price_range', 30);
    if (!['active', 'temporarily_closed'].contains(business) ||
        ![
          'verified_halal',
          'muslim_owned',
          'pork_free',
          'not_halal',
          'unknown',
        ].contains(halal) ||
        (price != null &&
            ![
              'budget',
              'mid',
              'premium',
              'luxury',
              'unknown',
            ].contains(price))) {
      invalid();
    }
    final review = text('review_state', 30, required: true)!;
    if (!['reviewed', 'source'].contains(review)) invalid();
    final published = DateTime.tryParse(
      text('published_at', 64, required: true)!,
    );
    if (published == null) invalid();
    return OwnDataPlace(
      publicationId: publication,
      canonicalId: id,
      name: text('display_name', 200, required: true)!,
      latitude: lat.toDouble(),
      longitude: lng.toDouble(),
      businessStatus: business,
      halalStatus: halal,
      publishedAt: published,
      reviewed: review == 'reviewed',
      branch: text('branch_name', 512),
      address: text('address', 4096),
      category: text('primary_category', 256),
      priceRange: price,
    );
  }
}

/// PostgreSQL C collation compares UTF-8 bytes, not Dart UTF-16 code units.
int compareCanonicalIds(String a, String b) {
  final x = utf8.encode(a), y = utf8.encode(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return x.length.compareTo(y.length);
}

class OwnDataPage {
  OwnDataPage(List<OwnDataPlace> places, this.nextCursor)
      : places = List.unmodifiable(places);
  final List<OwnDataPlace> places;
  final String? nextCursor;
}

enum OwnDataPriceRange { budget, mid, premium, luxury }

/// Bila kedai itu dibuka untuk makan. Namanya dihantar terus ke pelayan.
enum MealTime { breakfast, lunch, night }

class OwnDataAreaFilters {
  const OwnDataAreaFilters({
    this.term = '',
    this.priceRange,
    this.verifiedHalal = false,
    this.meal,
  });

  final String term;
  final OwnDataPriceRange? priceRange;
  final bool verifiedHalal;

  /// Buka pada waktu itu, atau biasanya begitu. Pelayan yang menentukan; baris
  /// peta tidak menyebut sebabnya.
  final MealTime? meal;

  OwnDataAreaFilters copyWith({
    String? term,
    OwnDataPriceRange? Function()? priceRange,
    bool? verifiedHalal,
    MealTime? Function()? meal,
  }) =>
      OwnDataAreaFilters(
        term: term ?? this.term,
        priceRange: priceRange == null ? this.priceRange : priceRange(),
        verifiedHalal: verifiedHalal ?? this.verifiedHalal,
        meal: meal == null ? this.meal : meal(),
      );

  static const maxTermLength = 80;
  bool get validTerm => term.trim().runes.length <= maxTermLength;
  bool get active =>
      term.trim().isNotEmpty ||
      priceRange != null ||
      verifiedHalal ||
      meal != null;

  bool acceptsPublishedFlags(OwnDataPlace place) =>
      (priceRange == null || place.priceRange == priceRange!.name) &&
      (!verifiedHalal || place.halalStatus == 'verified_halal');

  @override
  bool operator ==(Object other) =>
      other is OwnDataAreaFilters &&
      term == other.term &&
      priceRange == other.priceRange &&
      verifiedHalal == other.verifiedHalal &&
      meal == other.meal;

  @override
  int get hashCode => Object.hash(term, priceRange, verifiedHalal, meal);
}

abstract interface class OwnDataRepository {
  Future<OwnDataPage> area(
    OwnDataBounds bounds, {
    String after = '',
    int limit = 50,
    OwnDataAreaFilters filters = const OwnDataAreaFilters(),
  });
  Future<OwnDataPlace?> detail(String canonicalId);
}
