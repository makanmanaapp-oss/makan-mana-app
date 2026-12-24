/// Ringkasan tempat makan. Milestone 1: data dummy sahaja.
/// Diisi oleh pelayan daripada data kedai MakanMana.
class PlaceSummary {
  const PlaceSummary({
    required this.placeId,
    required this.name,
    required this.cuisine,
    required this.emoji,
    required this.rating,
    required this.userRatingCount,
    required this.priceLevel,
    required this.distanceKm,
    required this.isOpen,
    required this.address,
    required this.matchScore,
    required this.matchReasonKeys,
    this.priceEstimate = '',
    this.photoUrl,
    this.negativeSignals = const [],
    this.source,
    this.dataSource,
    this.canonicalPlaceId,
    this.lat,
    this.lng,
  });

  final String placeId;
  final String name;
  final String cuisine;
  final String emoji;
  final double rating;
  final int userRatingCount;
  final int priceLevel; // 1-4; 0 = tidak diketahui
  final double distanceKm;
  final bool isOpen;
  final String address;
  final int matchScore; // 0-100
  final List<String> matchReasonKeys; // kunci l10n cth. withinBudget
  final String priceEstimate;

  /// Foto sebenar kedai daripada MakanMana (null = guna monogram).
  final String? photoUrl;

  /// Prompt 6: isyarat negatif jujur (cth. possible_allergy_conflict,
  /// price_unknown). Bukan jaminan keselamatan.
  final List<String> negativeSignals;

  /// Sumber data: area_pool | own_text_search | firestore_cache | mock_fallback |
  /// demo_preview | offline_fallback | null.
  final String? source;

  /// Phase 1.14G: sumber data per-tempat untuk kohort dalaman —
  /// 'canonical' (server-mediated) | 'legacy' | null (laluan awam biasa).
  final String? dataSource;

  /// Phase 1.14G: ID kanonikal (kohort sahaja) untuk penghalaan stabil.
  final String? canonicalPlaceId;

  /// Koordinat kedai untuk navigasi tepat; null bila pelayan tidak memberinya.
  final double? lat;
  final double? lng;

  bool get isCanonicalData => dataSource == 'canonical';

  /// true jika data ini contoh/sampel (bukan cadangan live sebenar).
  /// WAVE 4A: `qa_synthetic` (data ujian QA berlabel) dan `dummy` (sandaran
  /// rekaan legasi) turut dikira sampel. Sebelum ini kedua-duanya dipaparkan
  /// sebagai kad restoran SEBENAR.
  bool get isSample =>
      source == 'mock_fallback' ||
      source == 'demo_preview' ||
      source == 'offline_fallback' ||
      source == 'qa_synthetic' ||
      source == 'dummy';

  /// NET-01: fallback tempatan bila Functions/rangkaian tidak sampai.
  bool get isOfflineFallback => source == 'offline_fallback';

  String get priceLabel => r'$' * priceLevel;

  /// Salinan dengan sumber baharu (untuk cop fallback offline).
  PlaceSummary copyWithSource(String newSource) => PlaceSummary(
        placeId: placeId,
        name: name,
        cuisine: cuisine,
        emoji: emoji,
        rating: rating,
        userRatingCount: userRatingCount,
        priceLevel: priceLevel,
        distanceKm: distanceKm,
        isOpen: isOpen,
        address: address,
        matchScore: matchScore,
        matchReasonKeys: matchReasonKeys,
        priceEstimate: priceEstimate,
        photoUrl: photoUrl,
        negativeSignals: negativeSignals,
        source: newSource,
        dataSource: dataSource,
        canonicalPlaceId: canonicalPlaceId,
        lat: lat,
        lng: lng,
      );

  /// Dari respons Cloud Function getSuggestions (Milestone 3+).
  factory PlaceSummary.fromMap(Map<String, dynamic> map) => PlaceSummary(
        placeId: map['placeId'] as String? ?? '',
        name: map['name'] as String? ?? '',
        cuisine: map['cuisine'] as String? ?? '',
        emoji: map['emoji'] as String? ?? '🍽️',
        rating: (map['rating'] as num?)?.toDouble() ?? 0,
        userRatingCount: (map['userRatingCount'] as num?)?.toInt() ?? 0,
        priceLevel: (map['priceLevel'] as num?)?.toInt() ?? 0,
        distanceKm: (map['distanceKm'] as num?)?.toDouble() ?? 0,
        isOpen: map['isOpen'] as bool? ?? true,
        address: map['address'] as String? ?? '',
        matchScore: (map['matchScore'] as num?)?.toInt() ?? 0,
        matchReasonKeys:
            (map['matchReasonKeys'] as List?)?.cast<String>() ?? const [],
        priceEstimate: map['priceEstimate'] as String? ?? '',
        photoUrl: map['photoUrl'] as String?,
        negativeSignals:
            (map['negativeSignals'] as List?)?.cast<String>() ?? const [],
        source: map['source'] as String?,
        dataSource: map['dataSource'] as String?,
        canonicalPlaceId: map['canonicalPlaceId'] as String?,
        lat: (map['lat'] as num?)?.toDouble(),
        lng: (map['lng'] as num?)?.toDouble(),
      );
}
