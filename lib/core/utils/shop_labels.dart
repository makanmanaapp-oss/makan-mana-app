import '../../app/localization/app_localizations.dart';
import '../../models/place_summary.dart';
import '../own_data/own_data_place.dart';
import '../own_data/shop_halal.dart';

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

const _near = 'Berhampiran ';

/// Alamat yang dikira daripada peta bermula dengan "Berhampiran" dalam pangkalan
/// data; di sini ia mengikut bahasa pengguna.
String shopAddressText(AppLocalizations l, String address) =>
    address.startsWith(_near)
        ? l.t('nearRoad').replaceAll('{x}', address.substring(_near.length))
        : address;

/// Status halal dalam beberapa perkataan. Pengakuan tidak pernah berbunyi
/// seperti sijil.
String halalLabel(AppLocalizations l, ShopHalal h) => l.t(switch (h.status) {
      HalalStatus.certified when h.checked => 'halalChecked',
      HalalStatus.certified when h.origin == HalalOrigin.jakim => 'halalListed',
      HalalStatus.certified => 'halalSeen',
      HalalStatus.claimed when h.origin == HalalOrigin.openstreetmap =>
        'halalClaimedMap',
      HalalStatus.claimed => 'halalClaimed',
      HalalStatus.muslimOwned => 'ownMapHalalOwned',
      HalalStatus.porkFree => 'ownMapPorkFree',
      HalalStatus.notHalal => 'ownMapNotHalal',
    });

String _date(DateTime d) =>
    '${'${d.day}'.padLeft(2, '0')}/${'${d.month}'.padLeft(2, '0')}/${d.year}';

/// Siapa yang mengatakannya.
String halalSourceText(AppLocalizations l, ShopHalal h) => switch (h.origin) {
      HalalOrigin.jakim => [
          l.t('halalByJakim'),
          if ((h.expiresOn, h.checkedOn) case (final until?, final checked?))
            l
                .t('halalJakimUntil')
                .replaceAll('{until}', _date(until))
                .replaceAll('{checked}', _date(checked)),
        ].join(' '),
      HalalOrigin.website =>
        l.t('halalByWebsite').replaceAll('{source}', h.source ?? '-'),
      HalalOrigin.page => l.t('halalByPage'),
      HalalOrigin.openstreetmap => l.t('halalByMap'),
      HalalOrigin.community =>
        l.t('halalByPeople').replaceAll('{n}', '${h.answers}'),
      HalalOrigin.makanmana => l.t('halalByTeam'),
    };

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
