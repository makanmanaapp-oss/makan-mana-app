import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../explore/own_data/own_data_map_controller.dart';
import '../explore/own_data/own_data_map_providers.dart';
import '../saved_places/saved_places_providers.dart';
import '../../core/providers.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../../core/utils/place_display_format.dart';
import '../../core/utils/shop_labels.dart';
import '../../core/utils/shop_picture.dart';
import '../social/checkin_place.dart';
import '../social/checkin_place_service.dart';

/// Mencari kedai ikut nama. Dipisahkan supaya boleh diganti dalam ujian.
final shopFinderProvider =
    Provider<Future<List<CheckinPlace>> Function(String query)>((ref) {
  return (query) {
    final here = ref.read(makanManaUserContextProvider);
    final lat = here.currentLat, lng = here.currentLng;
    return CheckinPlaceService(ref.read(ownDataSettingsProvider)).search(
      query,
      languageCode: ref.read(languageProvider).languageCode,
      near: lat == null || lng == null ? null : (latitude: lat, longitude: lng),
      limit: 20,
    );
  };
});

/// Sebelum apa-apa ditaip: kedai yang disimpan, dan kedai berdekatan jika
/// lokasi sudah diketahui. Lokasi tidak pernah diminta di sini.
final shopIdeasProvider = FutureProvider.autoDispose<
    ({List<CheckinPlace> saved, List<CheckinPlace> near})>((ref) async {
  final outlets = ref.watch(savedOutletsProvider).valueOrNull ?? const [];
  final here = ref.watch(makanManaUserContextProvider
      .select((c) => (lat: c.currentLat, lng: c.currentLng)));
  var near = const <CheckinPlace>[];
  if (here case (lat: final lat?, lng: final lng?)) {
    try {
      near = await CheckinPlaceService(ref.watch(ownDataSettingsProvider))
          .nearby((latitude: lat, longitude: lng));
    } catch (e) {
      // Cadangan sahaja: carian nama tetap berfungsi.
      debugPrint('MakanMana: kedai berdekatan untuk dinding: $e');
    }
  }
  return (
    saved: [
      for (final o in outlets.take(6))
        CheckinPlace(
          placeId: o.canonicalId,
          provider: 'makanmana',
          name: o.branch == null ? o.name : '${o.name} (${o.branch})',
        ),
    ],
    near: near,
  );
});

/// Cari dan pilih satu kedai. Null jika dibatalkan.
Future<CheckinPlace?> showShopFinder(BuildContext context) =>
    showModalBottomSheet<CheckinPlace>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.mm.card,
      builder: (_) => const ShopFinder(),
    );

class ShopFinder extends ConsumerStatefulWidget {
  const ShopFinder({super.key});

  @override
  ConsumerState<ShopFinder> createState() => _ShopFinderState();
}

class _ShopFinderState extends ConsumerState<ShopFinder> {
  Timer? _wait;
  int _asked = 0;
  String _query = '';
  bool _busy = false, _failed = false;
  List<CheckinPlace> _found = const [];

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  void _changed(String value) {
    _wait?.cancel();
    final query = value.trim();
    final turn = ++_asked;
    setState(() {
      _query = query;
      _failed = false;
      _busy = query.length >= 2;
      if (!_busy) _found = const [];
    });
    if (!_busy) return;
    _wait = Timer(const Duration(milliseconds: 280), () => _search(turn));
  }

  Future<void> _search(int turn) async {
    var failed = false;
    var found = const <CheckinPlace>[];
    try {
      found = [
        for (final p in await ref.read(shopFinderProvider)(_query))
          // Tanpa ID, kad itu tidak dapat dibuka.
          if ((p.placeId ?? '').isNotEmpty) p,
      ];
    } catch (e) {
      debugPrint('MakanMana: cari kedai untuk dinding: $e');
      failed = true;
    }
    if (!mounted || turn != _asked) return;
    setState(() {
      _busy = false;
      _failed = failed;
      _found = found;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final searched = _query.length >= 2 && !_busy;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.62,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(l.t('wallFindShop'),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: mm.onCard)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                key: const Key('cari-kedai-dinding'),
                autofocus: true,
                onChanged: _changed,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.t('wallFindShopHint'),
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: mm.softFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 3,
              child: _busy ? const LinearProgressIndicator() : null,
            ),
            Expanded(
              child: _query.length < 2
                  ? _ideas(l)
                  : _failed || (searched && _found.isEmpty)
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  l.t(_failed
                                      ? 'wallFindShopFailed'
                                      : 'wallFindShopEmpty'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: mm.onCardMuted),
                                ),
                                if (_failed)
                                  TextButton(
                                    onPressed: () => _changed(_query),
                                    child: Text(l.t('retryAction')),
                                  ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
                          itemCount: _found.length,
                          itemBuilder: (_, i) => _shop(l, _found[i]),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ideas(AppLocalizations l) {
    final ideas = ref.watch(shopIdeasProvider).valueOrNull;
    if (ideas == null) return const SizedBox.shrink();
    Widget heading(String key) => Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: Text(l.t(key),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.mm.onCardMuted)),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      children: [
        if (ideas.saved.isNotEmpty) ...[
          heading('savedTitle'),
          for (final place in ideas.saved) _shop(l, place),
        ],
        if (ideas.near.isNotEmpty) ...[
          heading('nearbyTitle'),
          for (final place in ideas.near) _shop(l, place),
        ],
      ],
    );
  }

  /// "1.2 km · Jalan 7", supaya kedai senama boleh dibezakan.
  String _where(CheckinPlace place) {
    final here = ref.read(makanManaUserContextProvider);
    final where = place.address.isEmpty ? place.areaLabel : place.address;
    if ((here.currentLat, here.currentLng, place.lat, place.lng)
        case (final a?, final b?, final c?, final d?)) {
      final far = formatPlaceDistance(ownDataDistanceKm(
          (latitude: a, longitude: b), (latitude: c, longitude: d)));
      return [if (far != null) far, if (where.isNotEmpty) where].join(' · ');
    }
    return where;
  }

  Widget _shop(AppLocalizations l, CheckinPlace place) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(
            ShopPicture.of(place.name).asset,
            width: 52,
            height: 52,
            fit: BoxFit.cover,
            cacheWidth: 156,
            excludeFromSemantics: true,
          ),
        ),
        title: Text(place.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontWeight: FontWeight.w700, color: context.mm.onCard)),
        subtitle: Text(
            [
              if (_where(place) case final w when w.isNotEmpty) w,
              if (isUnverifiedShop(place.placeId)) l.t('ownMapUnverified'),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: context.mm.onCardMuted)),
        trailing: const Icon(Icons.chevron_right, color: AppColors.primaryRed),
        onTap: () => Navigator.pop(context, place),
      );
}
