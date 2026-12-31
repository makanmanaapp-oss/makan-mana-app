import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/mood/availability_label.dart';
import '../../core/entitlement/entitlement.dart';
import '../../core/own_data/own_data_place.dart' show OwnDataPlace;
import '../../core/own_data/shop_submission.dart';
import '../../core/entitlement/plan_tier.dart';
import '../../core/events/event_types.dart';
import '../../core/providers.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../../core/services/restaurant_profile_v2_service.dart';
import '../../core/utils/map_navigation.dart';
import '../../core/utils/place_actions.dart';
import '../../core/utils/place_display_format.dart';
import '../../core/utils/shop_labels.dart';
import '../../core/widgets/location_preview_card.dart';
import '../../core/widgets/place_image.dart';
import '../../models/place_summary.dart';
import '../explore/own_data/own_data_map_providers.dart'
    show ownDataSettingsProvider;
import '../explore/own_data/shop_data_credit.dart';
import '../home/home_palette.dart';
import '../place_migration/cohort_diagnostics_overlay.dart';
import '../reviews/rating_page.dart';
import '../reviews/shop_review_panel.dart';
import '../reviews/shop_reviews.dart';
import '../saved_places/saved_places_providers.dart'
    show ownMyShopsProvider, savedOutletDetailProvider;
import '../shop_hours/shop_hours_panel.dart';
import '../vouches/place_vouch_panel.dart';
import 'canonical/canonical_restaurant_detail_screen.dart';
import 'canonical/restaurant_detail_adapter.dart';
import 'canonical/restaurant_detail_view_model.dart';
import 'canonical/restaurant_profile_v2_adapter.dart';
import '../place_corrections/correction_providers.dart';
import '../place_corrections/correction_snapshot.dart';
import '../groups/wall_share.dart';
import '../place_corrections/report_entry_sheet.dart';
import '../promotions/promotion.dart';
import 'canonical/restaurant_detail_flags.dart';
import 'engagement/menu_comment_sheet.dart';
import 'engagement/restaurant_follow_button.dart';

class RestaurantDetailScreen extends ConsumerStatefulWidget {
  const RestaurantDetailScreen(
      {super.key, required this.placeId, this.initialPlace});

  final String placeId;

  /// Ringkasan legasi pilihan yang dihantar oleh pemanggil (cth. cip check-in
  /// dalam suapan) supaya pengepala boleh dilukis serta-merta. Ia HANYA
  /// menyemai fallback legasi; resolusi kanonikal Restaurant Profile V2 di
  /// bawah tetap berjalan pada [placeId] dan kekal sumber kebenaran identiti.
  final PlaceSummary? initialPlace;

  @override
  ConsumerState<RestaurantDetailScreen> createState() =>
      _RestaurantDetailScreenState();
}

class _RestaurantDetailScreenState
    extends ConsumerState<RestaurantDetailScreen> {
  String get placeId => widget.placeId;

  Future<RestaurantDetailViewModel?>? _canonicalProfileFuture;
  String? _canonicalProfilePlaceId;

  /// WAVE 3D Gate 2 — the RESOLVED canonical restaurant identity for the
  /// profile currently displayed, or null when no canonical publication was
  /// resolved. Engagement (follow / menu comments) is mounted ONLY when this is
  /// non-null, so an alias or provider place id can never be used as the
  /// restaurant identity: `getRestaurantProfileV2` resolves alias -> canonical
  /// server-side and we keep what it actually returned.
  String? _resolvedCanonicalPlaceId;

  /// WAVE 6 HOTFIX — `restaurant_detail_viewed` is emitted HERE, by the detail
  /// surface itself, so every legitimate entry route counts: Spin/suggestion,
  /// Explore, search, a check-in chip, a deep link. It used to be emitted only
  /// by the suggestion screen, which meant a view arriving from Explore was
  /// invisible and a merchant was quietly told fewer people looked than did.
  ///
  /// Once per page: guarded by this flag and fired after the frame, so a
  /// preloaded or off-screen construction is not mistaken for someone looking
  /// at the restaurant. The server additionally deduplicates per user per day.
  bool _detailViewLogged = false;

  /// Emit the view exactly once, preferring the identity the SERVER proved.
  /// When no canonical identity was proven we still pass the requested id: the
  /// backend resolves it through the same proven resolver and drops it if it
  /// cannot be attributed, rather than aggregating under a provider id.
  void _logDetailViewOnce(String? canonicalPlaceId) {
    if (_detailViewLogged) return;
    _detailViewLogged = true;
    final attributionId =
        (canonicalPlaceId != null && canonicalPlaceId.isNotEmpty)
            ? canonicalPlaceId
            : placeId;
    if (attributionId.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(eventLoggerProvider).logEvent(
            EventType.restaurantDetailViewed,
            placeId: attributionId,
            sourceScreen: SourceScreen.restaurantDetail,
          );
    });
  }

  /// WAVE 4 — active public offers returned alongside the profile. The
  /// server already applied the window and the viewer's eligibility, so
  /// this is rendered as-is and never re-filtered on the device clock.
  List<Promotion> _promotions = const [];

  /// GATE 3F — resolve IDENTITY and CONTENT independently.
  ///
  /// The canonical id is recorded whenever the SERVER proves it, even when the
  /// restaurant has no published profile. Previously the id was only kept when
  /// a profile came back, so a restaurant with a real canonical identity but no
  /// publication lost its Follow button.
  Future<RestaurantDetailViewModel?> _loadCanonicalProfile(
      String requestedPlaceId) async {
    // Kedai yang belum disemak tidak mungkin ada profil terbitan peniaga.
    if (isUnverifiedShop(requestedPlaceId)) return null;
    final lookup = await RestaurantProfileV2Service().lookup(requestedPlaceId);
    _resolvedCanonicalPlaceId =
        lookup.hasCanonicalIdentity ? lookup.canonicalPlaceId : null;
    _promotions = lookup.promotions;
    final profile = lookup.profile;
    if (profile == null) return null;
    return restaurantDetailFromPublicProfile(profile);
  }

  Future<RestaurantDetailViewModel?> _canonicalFuture() {
    if (_canonicalProfileFuture == null ||
        _canonicalProfilePlaceId != placeId) {
      _canonicalProfilePlaceId = placeId;
      _resolvedCanonicalPlaceId = null;
      _promotions = const [];
      _canonicalProfileFuture = _loadCanonicalProfile(placeId);
    }
    return _canonicalProfileFuture!;
  }

  /// Ke dinding grup, Feed Makan atau aplikasi lain.
  Future<void> _share(BuildContext context, PlaceSummary place) {
    final share = WallShare.place(place);
    Future<void> outside() => _shareOutside(context, place);
    return share.valid
        ? showWallShareSheet(context, share, otherApps: outside)
        : outside();
  }

  Future<void> _shareOutside(BuildContext context, PlaceSummary place) async {
    if (!context.mounted) return;
    // Selesaikan sebelum jurang async - context mungkin hilang selepas await.
    final l = AppLocalizations.of(context);
    final copiedMessage = l.t('copiedToClipboard');
    // Templat statik dilokalkan; nama kedai, masakan, rating dan pautan
    // kekal dinamik dan tidak diterjemah.
    final text = [
      '🍽️ ${place.name} (${place.cuisine})'
          '${place.rating > 0 ? ' — ⭐ ${place.rating}' : ''}',
      if (place.address.isNotEmpty) place.address,
      l.t('shareInviteText'),
      if (shareMapLink(place.lat, place.lng) case final link?) link,
    ].join('\n');
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (e) {
      // Fallback: salin ke clipboard supaya pengguna tetap boleh kongsi.
      debugPrint('MakanMana: share gagal, fallback clipboard: $e');
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(copiedMessage)),
        );
      }
    }
  }

  /// Check-in di kedai (bukti dine-in >= 5 minit untuk rating walk-in).
  Future<void> _checkIn(PlaceSummary place) async {
    final l = AppLocalizations.of(context);
    final pos = await ref.read(locationServiceProvider).getPosition();
    if (pos == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('postFailed'))),
        );
      }
      return;
    }
    try {
      await ref.read(reviewServiceProvider).checkIn(
            placeId: place.placeId,
            placeName: place.name,
            lat: pos.latitude,
            lng: pos.longitude,
          );
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('checkinDone'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('postFailed'))),
        );
      }
    }
  }

  /// Simpan/buang kegemaran (ciri Plus - gate lembut ke paywall).
  Future<void> _toggleFavorite(PlaceSummary place, bool isFav) async {
    final l = AppLocalizations.of(context);
    final ent = ref.read(entitlementProvider);
    if (!ent.isPlusOrAbove) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.t('lockedPlus'))),
      );
      context.push(
        RoutePaths.paywall,
        extra: ent.buildPaywallArgs(
          featureId: FeatureId.favoritesFull,
          sourceScreen: 'restaurant_detail',
          requiredPlan: PlanTier.plus,
        ),
      );
      return;
    }
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    final docRef = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('favorites')
        .doc(place.placeId);
    if (isFav) {
      await docRef.delete();
    } else {
      await docRef.set({
        'placeId': place.placeId,
        'name': place.name,
        'emoji': place.emoji,
        'cuisine': place.cuisine,
        'addedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('favoriteAdded'))),
        );
      }
    }
  }

  void _rate(PlaceSummary place, String source) {
    context.push(
      '/rate',
      extra: RatingArgs(
        placeId: place.placeId,
        placeName: place.name,
        emoji: place.emoji,
        cuisine: place.cuisine,
        source: source,
      ),
    );
  }

  void _logMeal(PlaceSummary place) {
    context.push(
      '/meal-wallet/add',
      extra: <String, String?>{
        'placeId': place.placeId,
        'placeName': place.name,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // Phase 1.14F-R: strip diagnostik kohort DEBUG-ONLY (tidak dalam keluaran).
    // Kini juga digate oleh flag kebolehlihatan (default OFF) supaya paparan
    // biasa BERSIH; hidupkan eksplisit untuk QA. Logik produksi tak berubah.
    final String? diagUid =
        ref.read(authRepositoryProvider).currentUser?.uid;
    Widget diag(Widget w, String surface) =>
        (kDebugMode && RestaurantDetailFlags.cohortDiagnosticsVisible)
            ? CohortDiagnosticsOverlay(
                uid: diagUid, surfaceSourceLabel: surface, child: w)
            : w;
    final current = ref.watch(currentSuggestionProvider);
    // WAVE 4A — utamakan tempat semasa jika ID sepadan (tempat sebenar).
    // Contoh demo dicari HANYA dalam mod demo eksplisit; dalam produksi, ID
    // yang tidak dikenali memaparkan keadaan "tidak dijumpai" dan BUKAN
    // restoran rekaan yang dibentangkan sebagai perniagaan sebenar.
    final demoMode = !ref.watch(firebaseReadyProvider);
    // Dibuka tanpa ringkasan (kegemaran, notifikasi, pautan): baca butiran
    // semasa daripada Supabase. Jangan sekali-kali paparkan kedai LAIN.
    final own = ref.watch(ownDataSettingsProvider).configured &&
        widget.initialPlace == null &&
        current?.placeId != placeId &&
        current?.canonicalPlaceId != placeId;
    final ownDetail = own ? ref.watch(savedOutletDetailProvider(placeId)) : null;
    if (ownDetail != null && !ownDetail.hasValue) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: ownDetail.isLoading
              ? const CircularProgressIndicator()
              : TextButton.icon(
                  onPressed: () =>
                      ref.invalidate(savedOutletDetailProvider(placeId)),
                  icon: const Icon(Icons.refresh),
                  label: Text(l.t('ownMapUnavailable')),
                ),
        ),
      );
    }
    final ownPlace = ownDetail?.value;
    if (ownDetail != null && ownPlace == null) {
      return RestaurantDetailNotFound(onBack: () => context.pop());
    }
    final place = ownPlace != null
        ? placeSummaryFromOwnData(ownPlace)
        : widget.initialPlace ??
            ((current != null && current.placeId == placeId)
                ? current
                : (demoMode
                        ? ref.read(dummySuggestionServiceProvider).byId(placeId)
                        : null) ??
                    current);

    final ownHours = ref.watch(ownDataSettingsProvider).configured;

    // WAVE 2 Restaurant Profile V2: hanya apabila flag canonical ON, cuba baca
    // ACTIVE published canonical profile melalui callable server-only. Flutter
    // tidak pernah membaca place_publications / place_publication_heads terus.
    // Jika tiada publication atau callable gagal, PlaceSummary legasi kekal
    // fallback supaya skrin produksi tidak menjadi kosong.
    if (RestaurantDetailFlags.canonicalRestaurantDetailEnabled) {
      final legacyVm = place == null ? null : restaurantDetailFromSummary(place);
      return FutureBuilder<RestaurantDetailViewModel?>(
        future: _canonicalFuture(),
        builder: (context, snapshot) {
          final publishedVm = snapshot.data;
          final vm = publishedVm ?? legacyVm;

          if (vm == null) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Scaffold(
                appBar: AppBar(),
                body: const Center(child: CircularProgressIndicator()),
              );
            }
            return RestaurantDetailNotFound(onBack: () => context.pop());
          }

          // Engagement is anchored to the CANONICAL restaurant identity, which
          // the server proves INDEPENDENTLY of whether a publication exists.
          // It is deliberately NOT gated on publishedVm: a restaurant with a
          // proven identity but no published profile still shows Follow, while
          // its content falls back to legacy. Unproven identity stays null and
          // engagement stays hidden.
          final canonicalId = snapshot.connectionState == ConnectionState.done
              ? _resolvedCanonicalPlaceId
              : null;

          // The page is genuinely resolved and about to be shown to the user.
          if (snapshot.connectionState == ConnectionState.done) {
            _logDetailViewOnce(canonicalId);
          }

          return diag(
            CanonicalRestaurantDetailScreen(
              vm: vm,
              // WAVE 4 — only once the lookup finished, so a half-loaded page
              // never flashes an offer it has not actually confirmed.
              promotions: snapshot.connectionState == ConnectionState.done
                  ? _promotions
                  : const [],
              // WAVE 5 — the same PROVEN canonical identity that gates Follow.
              // Unproven identity means no CMS, exactly as it means no Follow.
              cmsCanonicalPlaceId: canonicalId,
              hoursPanel: place == null || !ownHours
                  ? null
                  : ShopHoursPanel(
                      placeId: place.placeId,
                      placeName: place.name,
                      closedForNow: !place.isOpen,
                    ),
              engagement: canonicalId == null || canonicalId.isEmpty
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RestaurantFollowButton(
                          canonicalPlaceId: canonicalId,
                          onError: (message) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(message)),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        PlaceVouchPanel(canonicalId: canonicalId),
                      ],
                    ),
              onOpenMenuItemComments:
                  canonicalId == null || canonicalId.isEmpty
                      ? null
                      : (item) {
                          // WAVE 6 — opening an item's comments is a real,
                          // deliberate interaction with that dish.
                          ref.read(eventLoggerProvider).logEvent(
                                EventType.menuItemViewed,
                                placeId: canonicalId,
                                sourceScreen: SourceScreen.restaurantDetail,
                                metadata: {'menuItemId': item.id},
                              );
                          showMenuCommentSheet(
                            context,
                            canonicalPlaceId: canonicalId,
                            menuItemId: item.id,
                            menuItemName: item.name,
                          );
                        },
              // GATE 3F — the Ulasan tab shows MakanMana community reviews ONLY,
              // reusing the EXISTING placeReviewsProvider (place_reviews,
              // approved only). The average is derived from those real reviews
              // and is null when none of them carry a usable rating — it is
              // never borrowed from the external/general rating.
              communityReviews:
                  place == null || _ownReviews(place) != null
                      ? null
                      : _communityReviews(ref, place.placeId),
              reviewsPanel: place == null ? null : _reviewsPanel(place),
              callbacks: RestaurantDetailCallbacks(
                onBack: () => context.pop(),
                // WAVE 6 — the Menu tab. Fired from the customer's tap, never from a build, so an eagerly-constructed TabBarView
                // child cannot be mistaken for menu interest.
                onMenuTabOpened: canonicalId == null || canonicalId.isEmpty
                    ? null
                    : (index) {
                        if (index !=
                            CanonicalRestaurantDetailBody.menuTabIndex) {
                          return;
                        }
                        ref.read(eventLoggerProvider).logEvent(
                              EventType.menuOpened,
                              placeId: canonicalId,
                              sourceScreen: SourceScreen.restaurantDetail,
                            );
                      },
                // WAVE 6 — `visible: true` is the assertion the aggregator
                // requires before it will count an impression at all.
                onPromotionsShown: canonicalId == null || canonicalId.isEmpty
                    ? null
                    : () => ref.read(eventLoggerProvider).logEvent(
                          EventType.promotionImpression,
                          placeId: canonicalId,
                          sourceScreen: SourceScreen.restaurantDetail,
                          metadata: const {'visible': true},
                        ),
                onOpenMaps: place == null
                    ? null
                    : () => openPlaceInMaps(
                          ref,
                          place,
                          source: 'restaurant_detail',
                        ),
                onSave:
                    place == null ? null : () => _toggleFavorite(place, false),
                onShare:
                    place == null ? null : () => _share(context, place),
                onRate: place == null ? null : () => _rate(place, 'checkin'),
                onLogMeal: place == null ? null : () => _logMeal(place),
                // Laporan pembetulan sentiasa menggunakan VM yang sedang
                // dipapar, termasuk published canonical publication.
                onReportIncorrectInformation: () => showReportEntrySheet(
                  context,
                  snapshot: captureSnapshot(vm, capturedAt: DateTime.now()),
                  repository: ref.read(placeCorrectionRepositoryProvider),
                ),
              ),
            ),
            publishedVm != null
                ? 'detail:canonical_publication (backend)'
                : 'detail:${place?.dataSource ?? "legacy"} (fallback)',
          );
        },
      );
    }

    if (place == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Icon(Icons.error_outline)),
      );
    }

    // WAVE 6 HOTFIX — the LEGACY path is what PRODUCTION renders: the canonical
    // flag is QA only, so a release build never enters the branch above.
    // Emitting the view only there would have made the fix invisible in every
    // build that matters. Both paths call the same once-guarded helper, so a
    // page cannot be counted twice, and this sits AFTER the not-found guard so
    // a restaurant we could not load is not reported as a view.
    _logDetailViewOnce(_resolvedCanonicalPlaceId);

    // ================= REDESIGN (Image 3) — laluan LEGASI (produksi) =========
    // Hero → nama → metrik → waktu → aksi, kemudian tab Info | Menu | Komen.
    final palette = HomePalette.of(context);

    // Kedai pada peta kita diulas dalam Supabase sendiri.
    final reviewed = _ownReviews(place);

    // Check-in dinamik (semantik sama: check-in → tunggu 5 min → rate).
    final checkinAt =
        ref.read(reviewServiceProvider).checkinTime(place.placeId);
    final int? checkinMinutes = checkinAt == null
        ? null
        : DateTime.now().difference(checkinAt).inMinutes;

    return diag(
      Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          backgroundColor: palette.background,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: palette.text,
        ),
        body: FutureBuilder<RestaurantDetailViewModel?>(
          // Menu dan maklumat yang diterbitkan oleh kedai, jika ada.
          future: demoMode ? null : _canonicalFuture(),
          builder: (context, snapshot) {
            final canonicalId =
                snapshot.connectionState == ConnectionState.done
                    ? _resolvedCanonicalPlaceId
                    : null;
            return CanonicalRestaurantDetailBody(
              vm: snapshot.data ?? restaurantDetailFromSummary(place),
              header: _legacyHeader(l, place, checkinMinutes),
              infoTop: _infoTop(l, place),
              locationCard:
                  LocationPreviewCard(place: place, source: 'restaurant_detail'),
              showProfileActions: false,
              omitHoursWithoutSchedule: true,
              communityReviews: reviewed == null
                  ? _communityReviews(ref, place.placeId)
                  : null,
              reviewsPanel: _reviewsPanel(place),
              onOpenMenuItemComments: canonicalId == null
                  ? null
                  : (item) => showMenuCommentSheet(
                        context,
                        canonicalPlaceId: canonicalId,
                        menuItemId: item.id,
                        menuItemName: item.name,
                      ),
              callbacks: RestaurantDetailCallbacks(
                // Pelayan menolak ulasan sebelum 5 minit selepas check-in.
                onRate: checkinMinutes != null && checkinMinutes >= 5
                    ? () => _rate(place, 'checkin')
                    : null,
              ),
            );
          },
        ),
      ),
      'detail:${place.dataSource ?? "legacy"} (backend)',
    );
  }

  /// Sebab dipilih, konteks pencarian, kemudian syor komuniti untuk kedai dalam
  /// rekod MakanMana.
  Widget _infoTop(AppLocalizations l, PlaceSummary place) {
    final palette = HomePalette.of(context);
    final String moodId = ref.watch(selectedMoodProvider);
    final int radiusKm =
        ref.watch(makanManaUserContextProvider).effectiveRadiusKm.round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (place.matchReasonKeys.isNotEmpty) ...[
          Text(
            l.t('whyFits'),
            key: const Key('restaurant-why-fits'),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: palette.text,
            ),
          ),
          const SizedBox(height: 10),
          for (final key in place.matchReasonKeys)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  const Icon(Icons.check_circle,
                      color: AppColors.primaryRed, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child:
                        Text(l.t(key), style: TextStyle(color: palette.text)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
        ],
        // Konteks pencarian: mood dan radius.
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            if (moodId.isNotEmpty)
              _SoftChip(
                icon: Icons.mood,
                label: '${l.t('moodLabel')}: ${l.t(moodId)}',
              ),
            if (radiusKm > 0)
              _SoftChip(
                icon: Icons.my_location,
                label: '${l.t('withinRadius')} ${radiusKm}km',
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (_vouchId(place) case final id?) ...[
          PlaceVouchPanel(canonicalId: id),
          const SizedBox(height: 22),
        ],
      ],
    );
  }

  /// Kedai yang boleh disyorkan: ada rekod MakanMana, atau ada pada peta kita.
  String? _vouchId(PlaceSummary place) {
    final canonical = place.canonicalPlaceId ?? '';
    if (canonical.isNotEmpty) return canonical;
    return place.placeId.startsWith(OwnDataPlace.sourceIdPrefix) &&
            canVouch(ref, hasMakanManaRecord: false)
        ? place.placeId
        : null;
  }

  /// Kedai ini seperti yang diulas dalam Supabase sendiri, atau null jika ia
  /// tiada pada peta kita (laluan lama kemudian digunakan).
  ReviewedShop? _ownReviews(PlaceSummary place) {
    if (ref.watch(ownMyShopsProvider) == null) return null;
    final id = _vouchId(place);
    if (id == null) return null;
    if (ref.watch(currentUidProvider).isNotEmpty) {
      if (ref.watch(shopReviewsProvider(id)).error
          case ShopException(problem: ShopProblem.unavailable)) {
        return null;
      }
    }
    return (id: id, name: place.name, kind: place.cuisine);
  }

  Widget? _reviewsPanel(PlaceSummary place) => switch (_ownReviews(place)) {
        final shop? => ShopReviewPanel(shop: shop),
        null => null,
      };

  /// Hero, nama, fakta ringkas, waktu dan butang tindakan di atas tab.
  Widget _legacyHeader(
      AppLocalizations l, PlaceSummary place, int? checkinMinutes) {
    final palette = HomePalette.of(context);
    final bool ownHours = ref.watch(ownDataSettingsProvider).configured;
    final own = _ownReviews(place);
    final bool showMatch = place.matchScore > 0; // badge hanya bila autoritatif
    final bool hasRating = place.rating > 0 && place.userRatingCount > 0;
    final bool open = showsOpenNow(place);
    final String? priceText = placePriceText(
      priceEstimate: place.priceEstimate,
      priceLevel: place.priceLevel,
      t: l.t,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 2. Hero — foto sebenar / monogram jujur. BoxFit.cover
          //    dikendali oleh PlaceImage; peraturan fallback kanonikal kekal.
          PlaceImage(
            name: place.name,
            category: place.cuisine,
            photoUrl: place.photoUrl,
            width: double.infinity,
            height: 160,
            borderRadius: 26,
          ),
          const SizedBox(height: 16),
          // 3–4. Nama penuh + badge padanan. Nama restoran ialah
          // identiti utama dan tidak boleh dipotong hanya untuk memuatkan badge.
          Text(
            place.name,
            softWrap: true,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: palette.text,
            ),
          ),
          if (showMatch) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: _MatchBadge(
                label: '${place.matchScore}% ${l.t('matchLabel')}',
              ),
            ),
          ],
          const SizedBox(height: 6),
          // 5. Baris kategori (masakan) — tidak diulang di tempat lain.
          Row(
            children: [
              Icon(Icons.circle, size: 8, color: palette.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  shopTypeLabel(l, place),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.subtext,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          if (isUnverifiedShop(place.placeId)) ...[
            const SizedBox(height: 12),
            Text(
              l.t('ownMapUnverifiedNote'),
              key: const Key('detail-unverified'),
              style: TextStyle(
                  color: palette.subtext, fontSize: 12.5, height: 1.35),
            ),
            const ShopDataCredit(),
          ],
          SizedBox(height: isUnverifiedShop(place.placeId) ? 4 : 16),
          // 6. Kad metrik padat (jujur; tiada 0.0 palsu / "buka" palsu).
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (hasRating)
                _MetricCard(
                  icon: Icons.star_rounded,
                  iconColor: AppColors.warmYellow,
                  text: '${place.rating} (${place.userRatingCount})',
                ),
              if (formatPlaceDistance(place.distanceKm) case final distance?)
                _MetricCard(
                  icon: Icons.location_on_outlined,
                  text: distance,
                ),
              // Kedai Supabase memaparkan waktunya sendiri di bawah.
              if (!ownHours)
                _MetricCard(
                  icon: open
                      ? Icons.circle
                      : Icons.schedule_outlined,
                  iconColor: open
                      ? AppColors.openGreen
                      : palette.subtext,
                  text: l.t(availabilityLabelKey(place)),
                  textColor: open ? AppColors.openGreen : null,
                ),
              if (priceText != null)
                _MetricCard(
                  icon: Icons.receipt_long_outlined,
                  text: priceText,
                ),
              // Rating komuniti MakanMana (verified) — jika autoritatif.
              if (own != null)
                switch (ref.watch(shopReviewsProvider(own.id)).valueOrNull) {
                  final data? when data.count > 0 => _MetricCard(
                      icon: Icons.star_rounded,
                      iconColor: AppColors.warmYellow,
                      text: reviewCountText(l, data),
                    ),
                  _ => const SizedBox.shrink(),
                }
              else
              ref
                  .watch(placeCommunityProvider(place.placeId))
                  .maybeWhen(
                    data: (details) {
                      final rating =
                          details?['communityRating'] as num?;
                      final count = details?['communityCount'] as num?;
                      if (rating == null) return const SizedBox.shrink();
                      return _MetricCard(
                        icon: Icons.verified_outlined,
                        iconColor: AppColors.openGreen,
                        text: '★ $rating '
                            '${l.t('communityRatingLabel')} '
                            '(${count ?? 0})',
                        textColor: AppColors.openGreen,
                      );
                    },
                    orElse: () => const SizedBox.shrink(),
                  ),
            ],
          ),
          const SizedBox(height: 12),
          if (ownHours) ...[
            ShopHoursPanel(
              key: ValueKey('hours-${place.placeId}'),
              placeId: place.placeId,
              placeName: place.name,
              closedForNow: !place.isOpen,
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 6),
          // 7. Baris aksi — semua callback kekal; nama pendek di bawah ikon,
          //    ayat penuh dalam Tooltip dan untuk pembaca skrin.
          _ActionGrid(
            children: [
              _IconAction(
                icon: Icons.directions_outlined,
                tooltip: l.t('openMap'), label: l.t('actMap'),
                filled: true,
                onTap: () => openPlaceInMaps(ref, place,
                    source: 'restaurant_detail'),
              ),
              ref.watch(isFavoriteProvider(place.placeId)).maybeWhen(
                    data: (isFav) => _IconAction(
                      icon: isFav
                          ? Icons.bookmark
                          : Icons.bookmark_border,
                      tooltip: l.t('save'), label: l.t('save'),
                      onTap: () => _toggleFavorite(place, isFav),
                    ),
                    orElse: () => _IconAction(
                      icon: Icons.bookmark_border,
                      tooltip: l.t('save'), label: l.t('save'),
                      onTap: () => _toggleFavorite(place, false),
                    ),
                  ),
              _IconAction(
                icon: Icons.share_outlined,
                tooltip: l.t('share'), label: l.t('share'),
                onTap: () => _share(context, place),
              ),
              // Check-in, delivery dan borang ada dalam panel ulasan.
              if (own != null)
                _IconAction(
                  icon: Icons.rate_review_outlined,
                  tooltip: l.t('writeReview'), label: l.t('shopReviewAct'),
                  onTap: () => unawaited(showShopReviews(context, own)),
                )
              // Check-in dinamik dlm bentuk ikon (semantik dikekalkan).
              else if (checkinMinutes == null)
                _IconAction(
                  icon: Icons.where_to_vote_outlined,
                  tooltip: l.t('checkinAction'), label: l.t('checkinAction'),
                  onTap: () => _checkIn(place),
                )
              else if (checkinMinutes < 5)
                _IconAction(
                  icon: Icons.hourglass_top,
                  tooltip: '${l.t('rateWaitPrefix')} '
                      '${5 - checkinMinutes} min',
                  label: '${5 - checkinMinutes} min',
                  onTap: null, // masih tunggu (disabled)
                )
              else
                _IconAction(
                  icon: Icons.star_rounded,
                  tooltip: l.t('rateAction'), label: l.t('actRate'),
                  onTap: () => _rate(place, 'checkin'),
                ),
              // Ordered / rate penghantaran.
              if (own == null)
              _IconAction(
                icon: Icons.receipt_long_outlined,
                tooltip: l.t('deliveryRate'), label: l.t('actDelivery'),
                onTap: () => _rate(place, 'delivery'),
              ),
              // Log belanja ke Meal Wallet.
              _IconAction(
                icon: Icons.account_balance_wallet_outlined,
                tooltip: l.t('logSpendToWallet'), label: l.t('actSpend'),
                onTap: () => _logMeal(place),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Badge padanan merah padat (autoritatif sahaja — nilai dari place.matchScore).
class _MatchBadge extends StatelessWidget {
  const _MatchBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.primaryRed,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.auto_awesome, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kad metrik padat (rating/jarak/status/harga). Saiz ikut kandungan (Wrap).
class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.text,
    this.iconColor,
    this.textColor,
  });

  final IconData icon;
  final String text;
  final Color? iconColor;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    // Wrap memberi anak lebar TAK TERBATAS → hadkan setiap kad kepada lebar
    // kandungan Home (skrin − padding 20×2) supaya teks panjang (skala 1.3)
    // ellipsis, bukan melimpah lajur.
    final double maxW =
        (MediaQuery.sizeOf(context).width - 40).clamp(120.0, 640.0);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxW),
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(14),
        border: palette.isDark ? Border.all(color: palette.border) : null,
        boxShadow: palette.isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF7A3B1E).withValues(alpha: 0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: iconColor ?? palette.primary),
          const SizedBox(width: 7),
          // Fleksibel + ellipsis: teks status panjang (cth. jam tak disahkan)
          // pada skala 1.3 tidak melimpah lebar baris Wrap.
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: textColor ?? palette.text,
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Cip lembut merah untuk konteks (mood / radius).
class _SoftChip extends StatelessWidget {
  const _SoftChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: palette.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: palette.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: palette.primary,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Enam aksi dalam lajur sama lebar: sebaris jika namanya muat, atau 3 + 3.
class _ActionGrid extends StatelessWidget {
  const _ActionGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final word = MediaQuery.textScalerOf(context).scale(50);
    return LayoutBuilder(builder: (context, box) {
      final columns =
          box.maxWidth / children.length >= word ? children.length : 3;
      return Column(
        children: [
          for (var i = 0; i < children.length; i += columns)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final child in children.skip(i).take(columns))
                    Expanded(child: child),
                ],
              ),
            ),
        ],
      );
    });
  }
}

/// Satu aksi: ikon dengan nama pendek di bawahnya. `onTap == null` => keadaan
/// dilumpuhkan.
class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.tooltip,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;

  /// Ayat penuh, untuk tekan lama dan pembaca skrin.
  final String tooltip;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(MMRadius.button),
          onTap: onTap,
          child: Opacity(
            opacity: enabled ? 1 : 0.45,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: filled ? palette.primary : palette.card,
                    borderRadius: BorderRadius.circular(MMRadius.button),
                    border:
                        filled ? null : Border.all(color: palette.border),
                  ),
                  child: Icon(icon,
                      color: filled ? Colors.white : palette.primary,
                      size: 22),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: palette.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// GATE 3F — build the Ulasan tab payload from the EXISTING approved
/// `place_reviews` stream. Count and average both come from real data; when no
/// review carries a usable rating the average stays null rather than invented.
CommunityReviewsData? _communityReviews(WidgetRef ref, String placeId) {
  return ref.watch(placeReviewsProvider(placeId)).maybeWhen(
        data: (reviews) {
          if (reviews.isEmpty) return const CommunityReviewsData(count: 0);
          final ratings = reviews
              .map((r) => (r['rating'] as num?)?.toDouble())
              .whereType<double>()
              .where((value) => value > 0)
              .toList();
          final average = ratings.isEmpty
              ? null
              : ratings.reduce((a, b) => a + b) / ratings.length;
          return CommunityReviewsData(
            count: reviews.length,
            average: average,
            list: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children:
                  reviews.map((r) => _ReviewTile(review: r)).toList(growable: false),
            ),
          );
        },
        orElse: () => null,
      );
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review});

  final Map<String, dynamic> review;

  @override
  Widget build(BuildContext context) {
    final name = review['displayName'] as String? ?? 'Foodie';
    final rating = (review['rating'] as num?)?.toInt() ?? 0;
    final text = review['text'] as String?;
    final source = review['source'] as String?;

    final mm = context.mm;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: mm.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: mm.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: mm.onCard,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (source != 'delivery')
                const Padding(
                  padding: EdgeInsets.only(right: 3),
                  child: Icon(Icons.verified_outlined,
                      size: 13, color: AppColors.openGreen),
                ),
              Text(
                '★' * rating,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.warmYellow),
              ),
            ],
          ),
          if (text != null && text.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              text,
              style: TextStyle(
                  fontSize: 13.5, height: 1.3, color: mm.onCardMuted),
            ),
          ],
        ],
      ),
    );
  }
}
