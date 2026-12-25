import '../../app/localization/app_localizations.dart';
import '../../models/place_summary.dart';
import '../own_data/own_data_place.dart';

/// Kedai data terbuka yang belum disemak oleh MakanMana.
bool isUnverifiedShop(String? placeId) =>
    placeId != null && placeId.startsWith(OwnDataPlace.sourceIdPrefix);

/// Teks dengan "Belum disahkan" di hadapan bila perlu. Di hadapan, supaya label
/// itu tidak hilang apabila baris dipotong.
String withShopStatus(AppLocalizations l, String? placeId, String text) => [
      if (isUnverifiedShop(placeId)) l.t('ownMapUnverified'),
      if (text.trim().isNotEmpty) text,
    ].join(' · ');

String shopTypeLabel(AppLocalizations l, PlaceSummary place) =>
    withShopStatus(l, place.placeId, place.cuisine);

/// Butiran awam Supabase sebagai ringkasan yang dikongsi skrin lain.
PlaceSummary placeSummaryFromOwnData(OwnDataPlace p) => PlaceSummary(
      placeId: p.canonicalId,
      canonicalPlaceId: p.hasMakanManaRecord ? p.canonicalId : null,
      name: p.branch == null ? p.name : '${p.name} (${p.branch})',
      cuisine: p.category ?? '',
      emoji: '🍽️',
      rating: 0,
      userRatingCount: 0,
      priceLevel: const ['budget', 'mid', 'premium', 'luxury']
              .indexOf(p.priceRange ?? '') +
          1,
      distanceKm: 0,
      isOpen: p.businessStatus == 'active',
      address: p.address ?? '',
      matchScore: 0,
      matchReasonKeys: const [],
      negativeSignals: const ['hours_unverified'],
      source: 'own_supabase',
      lat: p.latitude,
      lng: p.longitude,
    );
