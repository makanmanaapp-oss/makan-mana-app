import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/theme.dart';
import '../../../core/own_data/own_data_place.dart';
import '../../../core/utils/map_navigation.dart';
import '../../../core/utils/place_display_format.dart';
import '../../../core/utils/shop_labels.dart';
import '../../../core/widgets/place_image.dart';
import '../../reviews/shop_review_panel.dart';
import '../../saved_places/save_outlet_button.dart';
import '../../shop_facts/shop_halal_panel.dart';
import '../../shop_hours/shop_hours_panel.dart';
import '../../vouches/place_vouch_panel.dart';
import 'own_data_map_controller.dart';
import 'own_data_map_view.dart';
import 'shop_data_credit.dart';

/// Hanya nilai yang diterbitkan; status tidak diketahui tidak pernah diteka.
String halalLabelKey(String status) => switch (status) {
      'verified_halal' => 'ownMapVerifiedHalal',
      'muslim_owned' => 'ownMapHalalOwned',
      'pork_free' => 'ownMapPorkFree',
      'not_halal' => 'ownMapNotHalal',
      _ => 'ownMapHalalUnknown',
    };

String? _priceText(AppLocalizations l, OwnDataPlace p) {
  final i = OwnDataPriceRange.values.indexWhere((r) => r.name == p.priceRange);
  return i < 0 ? null : l.t(priceCategoryKey(i + 1)!);
}

/// Jarak garis lurus dari kedudukan yang pengguna minta, dalam km.
double ownPlaceDistanceKm(OwnDataFocus from, OwnDataPlace to) =>
    ownDataDistanceKm(
      (latitude: from.latitude, longitude: from.longitude),
      (latitude: to.latitude, longitude: to.longitude),
    );

/// Terdekat dahulu selepas pengguna meminta lokasi; jika tidak, susunan pelayan.
List<OwnDataPlace> nearestFirst(List<OwnDataPlace> places, OwnDataFocus? from) {
  if (from == null) return places;
  final km = {for (final p in places) p: ownPlaceDistanceKm(from, p)};
  return [...places]..sort((a, b) => km[a]!.compareTo(km[b]!));
}

MapDestination _destination(OwnDataPlace p) => MapDestination(
      name: p.name,
      address: p.address ?? '',
      lat: p.latitude,
      lng: p.longitude,
    );

/// Kad kedai untuk senarai dan karusel peta.
class OwnPlaceCard extends StatelessWidget {
  const OwnPlaceCard({
    super.key,
    required this.place,
    required this.onTap,
    this.selected = false,
    this.origin,
    this.compact = false,
    this.note,
  });

  final OwnDataPlace place;
  final VoidCallback onTap;
  final bool selected, compact;
  final OwnDataFocus? origin;

  /// Satu baris tambahan di bawah fakta kedai.
  final Widget? note;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final distance = origin == null
        ? null
        : formatPlaceDistance(ownPlaceDistanceKm(origin!, place));
    final facts = [
      if (distance != null) distance,
      if (place.category != null) place.category!,
      if (_priceText(l, place) case final price?) price,
      if (place.halal case final halal? when !place.reviewed)
        halalLabel(l, halal)
      else if (place.halalStatus != 'unknown')
        l.t(halalLabelKey(place.halalStatus)),
    ];
    // Telefon kecil perlu ruang untuk nama kedai.
    final picture =
        compact || MediaQuery.sizeOf(context).width < 360 ? 64.0 : 84.0;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? theme.colorScheme.primary : context.mm.border,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              PlaceImage(
                name: place.name,
                category: place.category,
                width: picture,
                height: picture,
                borderRadius: 14,
                monogramFontSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      place.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (place.branch != null && !compact)
                      Text(place.branch!, style: theme.textTheme.bodySmall),
                    if (facts.isNotEmpty)
                      Text(
                        facts.join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    if (place.address != null && !compact)
                      Text(
                        shopAddressText(l, place.address!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: context.mm.onCardMuted),
                      ),
                    if (note != null) note!,
                    if (!place.reviewed)
                      // Satu perkataan panjang dalam bahasa Tamil: mengecil
                      // sedikit pada telefon kecil, tidak patah di tengah.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          l.t('ownMapUnverified'),
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: context.mm.onCardMuted),
                        ),
                      ),
                    if (place.businessStatus == 'temporarily_closed')
                      Text(
                        l.t('ownMapClosed'),
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.error),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: ValueKey('own-place-go-${place.canonicalId}'),
                tooltip: l.t('navigateGo'),
                icon: const Icon(Icons.directions_outlined),
                onPressed: () => unawaited(
                  showNavigationSheet(context, _destination(place)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Isi butiran satu kedai, dikongsi oleh peta dan simpanan.
class OwnPlaceDetailContent extends ConsumerStatefulWidget {
  const OwnPlaceDetailContent({super.key, required this.place});
  final OwnDataPlace place;
  @override
  ConsumerState<OwnPlaceDetailContent> createState() => _OwnPlaceDetailState();
}

class _OwnPlaceDetailState extends ConsumerState<OwnPlaceDetailContent> {
  final _reviews = GlobalKey();

  void _toReviews() {
    if (_reviews.currentContext case final target?) {
      unawaited(Scrollable.ensureVisible(
        target,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    Widget fact(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(text)),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        PlaceImage(
          name: place.name,
          category: place.category,
          height: 160,
          width: double.infinity,
          borderRadius: 18,
        ),
        const SizedBox(height: 14),
        Text(place.name, style: theme.textTheme.headlineSmall),
        if (place.branch != null) Text(place.branch!),
        ShopReviewSummary(placeId: place.canonicalId, onTap: _toReviews),
        if (!place.reviewed)
          Container(
            key: const Key('own-place-unverified'),
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${l.t('ownMapUnverified')}. ${l.t('ownMapUnverifiedNote')}',
            ),
          ),
        if (!place.reviewed) const ShopDataCredit(),
        if (place.address != null)
          fact(Icons.place_outlined, shopAddressText(l, place.address!)),
        if (place.category != null)
          fact(Icons.restaurant_outlined, place.category!),
        if (_priceText(l, place) case final price?)
          fact(Icons.payments_outlined, price),
        if (place.businessStatus == 'temporarily_closed')
          fact(Icons.block, l.t('ownMapClosed')),
        // Tindakan utama dahulu; yang lain boleh dibaca selepas itu.
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('own-place-navigate'),
          onPressed: () =>
              unawaited(showNavigationSheet(context, _destination(place))),
          icon: const Icon(Icons.directions_outlined),
          label: Text(l.t('navigateGo')),
        ),
        const SizedBox(height: 8),
        SaveOutletButton(place: place),
        const SizedBox(height: 16),
        ShopHalalPanel(
          placeId: place.canonicalId,
          placeName: place.name,
          known: place.halal,
          reviewed: place.reviewed && place.halalStatus != 'unknown'
              ? place.halalStatus
              : null,
        ),
        const SizedBox(height: 4),
        ShopHoursPanel(
          placeId: place.canonicalId,
          placeName: place.name,
          closedForNow: place.businessStatus == 'temporarily_closed',
        ),
        const SizedBox(height: 20),
        ShopReviewPanel(
          key: _reviews,
          shop: (
            id: place.canonicalId,
            name: place.name,
            kind: place.category ?? '',
          ),
        ),
        if (canVouch(ref, hasMakanManaRecord: place.hasMakanManaRecord)) ...[
          const SizedBox(height: 20),
          PlaceVouchPanel(canonicalId: place.canonicalId),
        ],
      ],
    );
  }
}
