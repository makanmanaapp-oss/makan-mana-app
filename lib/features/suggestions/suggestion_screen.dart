import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/mood/availability_label.dart';
import '../../core/mood/mood_formula.dart';
import '../../core/providers.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../../core/utils/place_actions.dart';
import '../../core/utils/place_display_format.dart';
import '../../core/utils/shop_labels.dart';
import '../../core/widgets/location_preview_card.dart';
import '../../core/widgets/mm_icons.dart';
import '../../core/widgets/place_image.dart';
import '../../core/widgets/primary_cta_button.dart';
import '../../models/place_summary.dart';
import '../groups/wall_share.dart';
import 'suggestion_action_controller.dart';
import 'swipe_card.dart';

/// Sebab reject kanonik (id) -> kunci l10n untuk label chip (Prompt 7).
const List<(String, String)> _rejectReasons = [
  ('too_far', 'tooFar'),
  ('too_expensive', 'tooExpensive'),
  ('not_mood', 'notMood'),
  ('recently_ate', 'recentlyAte'),
  ('want_healthy', 'wantHealthy'),
  ('want_cheaper', 'wantCheaper'),
  ('want_nearby', 'wantNearby'),
  ('halal_uncertain', 'halalUncertain'),
  ('allergy_concern', 'allergyConcern'),
  ('other', 'otherReason'),
];

/// Isyarat negatif (id backend) -> kunci l10n mesej jujur (bukan panik).
/// Termasuk id legasi + id Phase 2.3 (pemarkahan bersatu).
const Map<String, String> _negativeSignalKeys = {
  // Legasi (scoreAndRank)
  'possible_allergy_conflict': 'maybeAllergyConflict',
  'allergy_data_unknown': 'allergyDataUnknown',
  'possible_non_halal': 'halalStatusUnknown',
  'price_unknown': 'priceUnknown',
  // Phase 2.3 (model bersatu) — mesej jujur untuk data tidak disahkan.
  'price_estimated': 'priceEstimated',
  'hours_unverified': 'hoursUnverified',
  'halal_status_unknown': 'halalStatusUnknown',
  'halal_claimed_only': 'halalClaimedOnly',
  'beyond_preferred_distance': 'beyondPreferredDistance',
  'similar_to_recent': 'similarToRecent',
  'nutrition_not_verified': 'nutritionNotVerified',
};

/// Skrin Suggestion Result (Prompt 7): kontrak penuh + Accept/Reject/Next
/// dengan pengendalian selamat untuk spin / preview / sample.
class SuggestionScreen extends ConsumerStatefulWidget {
  const SuggestionScreen({super.key});

  @override
  ConsumerState<SuggestionScreen> createState() => _SuggestionScreenState();
}

class _SuggestionScreenState extends ConsumerState<SuggestionScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Segerak keadaan jika skrin dibuka dari laluan yang hanya set
      // currentSuggestionProvider (explore / meal plan / deep link).
      final current = ref.read(currentSuggestionProvider);
      final st = ref.read(suggestionActionControllerProvider);
      if (current != null && st.place?.placeId != current.placeId) {
        ref
            .read(suggestionActionControllerProvider.notifier)
            .beginFromPlace(current);
      }
      // Log suggestion_viewed (tidak crash jika suggestionId hilang).
      final s = ref.read(suggestionActionControllerProvider);
      final place = s.place ?? current;
      if (place != null) {
        logSuggestionViewed(ref, place,
            source: 'suggestion_card',
            suggestionId: s.suggestionId,
            sessionId: s.sessionId);
      }
    });
  }

  Future<void> _accept() async {
    final l = AppLocalizations.of(context);
    final ok = await ref
        .read(suggestionActionControllerProvider.notifier)
        .accept();
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.t('savedToHistory'))),
      );
      context.pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.t('postFailed'))),
      );
    }
  }

  Future<void> _sampleManualLog() async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(l.t('sampleLogConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l.t('cancelAction')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l.t('logManually')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await ref
        .read(suggestionActionControllerProvider.notifier)
        .logSampleManually();
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.t('savedToHistory'))),
      );
      context.pop();
    }
  }

  final _card = GlobalKey<SwipeCardState>();

  Future<void> _swipedLeft() async {
    await ref
        .read(suggestionActionControllerProvider.notifier)
        .rejectWithReason('swipe');
    if (!mounted) return;
    final s = ref.read(suggestionActionControllerProvider);
    if (!s.noMore && s.place != null) {
      logSuggestionViewed(ref, s.place!,
          source: 'suggestion_card_next', sessionId: s.sessionId);
    }
  }

  /// Berminat: terus ke profil kedai. Kad yang sama menunggu apabila kembali.
  Future<void> _swipedRight(PlaceSummary place) async {
    ref.read(suggestionActionControllerProvider.notifier).like();
    await context.push('/restaurant/${place.placeId}');
  }

  void _openRejectSheet({bool explain = false}) {
    final l = AppLocalizations.of(context);
    final isSample = ref.read(suggestionActionControllerProvider).isSample;
    showModalBottomSheet<void>(
      context: context,
      // FIX 10.6: biar bottomSheetTheme uruskan bg (gelap/terang).
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      // Skrin kecil atau tulisan besar: helaian boleh ditatal.
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.t('whyReject'),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  // FIX 10.6: tajuk ikut tema — darkText dulu tak nampak gelap.
                  color: context.mm.onCard,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _rejectReasons
                    .map(
                      (r) => ActionChip(
                        // Dark: isian kuning gelap + teks tema; Bright:
                        // kuning pucat + teks gelap (dari chipTheme).
                        label: Text(l.t(r.$2)),
                        backgroundColor: sheetContext.mm.softFill,
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          if (explain) {
                            ref
                                .read(suggestionActionControllerProvider
                                    .notifier)
                                .explainReject(r.$1);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l.t('rejectThanks'))),
                            );
                            return;
                          }
                          _doReject(r.$1);
                        },
                      ),
                    )
                    .toList(),
              ),
              if (!explain) const SizedBox(height: 16),
              if (!explain)
                SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    // "Cadangkan yang lain" tanpa sebab spesifik = other.
                    _doReject('other');
                  },
                  style: ElevatedButton.styleFrom(minimumSize: const Size(0, 48)),
                  child: Text(
                    isSample ? l.t('tryLiveSuggestion') : l.t('suggestAnother'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _doReject(String reasonId) async {
    final l = AppLocalizations.of(context);
    await ref
        .read(suggestionActionControllerProvider.notifier)
        .rejectWithReason(reasonId);
    if (!mounted) return;
    final s = ref.read(suggestionActionControllerProvider);
    // SESI ALGORITHM 2: Reject authoritative gagal sementara → keadaan "cuba lagi"
    // JUJUR (kad semasa dikekalkan; TIADA dummy). Pengguna boleh Reject semula.
    if (s.rejectError) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.t('retry'))),
      );
      return;
    }
    // Log paparan calon seterusnya (jika ada).
    if (!s.noMore && s.place != null) {
      logSuggestionViewed(ref, s.place!,
          source: 'suggestion_card_next',
          suggestionId: s.suggestionId,
          sessionId: s.sessionId);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l.t('rejectThanks'))),
    );
  }

  void _openDetail(PlaceSummary place) {
    // WAVE 6 HOTFIX — the view is logged by the Restaurant Detail screen
    // itself now, so every entry route is counted equally. Logging here as
    // well would double-count exactly the suggestion path, making Spin look
    // twice as effective as Explore.
    context.push('/restaurant/${place.placeId}');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(suggestionActionControllerProvider);
    // WAVE 4A — tiada sandaran rekaan. Bila tiada cadangan sebenar, skrin
    // memaparkan keadaan "tiada lagi" yang sedia ada (radius/mood/spin semula).
    final place = s.place ?? ref.watch(currentSuggestionProvider);

    return Scaffold(
      appBar: AppBar(
        // Tajuk penuh, dikecilkan sedikit jika tidak muat di sebelah ikon.
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(l.t('aiPickTitle')),
        ),
        actions: [
          // Tanya kawan dahulu: hantar kedai ini ke dinding grup.
          if (!s.noMore && place != null)
            if (WallShare.place(place) case final share when share.valid)
              IconButton(
                tooltip: l.t('shareAction'),
                icon: const Icon(Icons.ios_share_outlined),
                onPressed: () => showWallShareSheet(context, share),
              ),
        ],
      ),
      body: (s.noMore || place == null)
          ? _NoMoreState(
              onIncreaseRadius: () {
                context.pop();
              },
              onChangeMood: () {
                context.pop();
              },
              onSpinAgain: () => context.pop(),
              onBackHome: () => context.pop(),
              onUndo: s.swipe && s.previous != null
                  ? ref
                      .read(suggestionActionControllerProvider.notifier)
                      .undoReject
                  : null,
            )
          : s.swipe && s.place != null
              ? _buildSwipe(context, l, s, place)
              : _buildResult(context, l, s, place),
    );
  }

  Widget _buildSwipe(BuildContext context, AppLocalizations l,
      SuggestionActionState s, PlaceSummary place) {
    final haptics =
        ref.watch(makanManaUserContextProvider.select((c) => c.hapticEnabled));
    final busy = s.processing || s.accepted;
    final next = s.upNext;
    // Butang di atas latar gelap perlukan warna lebih cerah.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final no = dark ? const Color(0xFFF87171) : AppColors.deepSambalRed;
    final yes = dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    final deck = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: SwipeCard(
        key: _card,
        cardId: place.placeId,
        enabled: !busy,
        haptics: haptics,
        leftLabel: l.t('swipeNo'),
        rightLabel: l.t('swipeYes'),
        leftColor: AppColors.deepSambalRed,
        rightColor: const Color(0xFF15803D),
        onLeft: _swipedLeft,
        onRight: () => _swipedRight(place),
        front: _TasteCard(
            place: place, isDisplayable: (k) => _isDisplayable(l, k)),
        back: next == null
            ? null
            : _TasteCard(
                place: next, isDisplayable: (k) => _isDisplayable(l, k)),
      ),
    );
    final controls = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 36,
            child: s.previous == null
                ? Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        l.t('swipeHint'),
                        style: TextStyle(
                            fontSize: 13, color: context.mm.onCardMuted),
                      ),
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          l.t('swipeRejected').replaceAll(
                              '{name}', s.previous!.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13, color: context.mm.onCardMuted),
                        ),
                      ),
                      TextButton(
                        key: const Key('swipe-why'),
                        onPressed: () => _openRejectSheet(explain: true),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: Text(l.t('swipeWhy'), maxLines: 1),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _RoundAction(
                key: const Key('swipe-no'),
                icon: Icons.close_rounded,
                label: l.t('swipeNo'),
                color: no,
                onPressed: busy ? null : () => _card.currentState?.swipeLeft(),
              ),
              const SizedBox(width: 20),
              _RoundAction(
                key: const Key('swipe-undo'),
                icon: Icons.undo_rounded,
                label: l.t('swipeUndo'),
                color: context.mm.onCardMuted,
                small: true,
                onPressed: busy || s.previous == null
                    ? null
                    : ref
                        .read(suggestionActionControllerProvider.notifier)
                        .undoReject,
              ),
              const SizedBox(width: 20),
              _RoundAction(
                key: const Key('swipe-yes'),
                icon: Icons.favorite_rounded,
                label: l.t('swipeSeeShop'),
                color: yes,
                onPressed: busy ? null : () => _card.currentState?.swipeRight(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: PrimaryCtaButton(
              label: l.t('letsEatHere'),
              onPressed: busy ? null : _accept,
            ),
          ),
        ],
      ),
    );
    return SafeArea(
      top: false,
      child: LayoutBuilder(builder: (context, box) {
        // Skrin rendah (telefon melintang): kad kekal boleh dibaca.
        if (box.maxHeight < 480) {
          return SingleChildScrollView(
            child: Column(children: [
              SizedBox(height: 340, child: deck),
              controls,
            ]),
          );
        }
        return Column(children: [Expanded(child: deck), controls]);
      }),
    );
  }

  Widget _buildResult(BuildContext context, AppLocalizations l,
      SuggestionActionState s, PlaceSummary place) {
    // Prompt 5: sebab mesra-mood didahulukan (2-3 sahaja, tanpa dakwaan palsu).
    final ctx = ref.watch(makanManaUserContextProvider);
    final reasons = <String>{
      ...moodReasonKeys(ctx.selectedMood, place,
          radiusKm: ctx.effectiveRadiusKm.round()),
      ...place.matchReasonKeys,
    }.where((k) => _isDisplayable(l, k)).take(3).toList();

    // Isyarat negatif: papar maksimum 2 pada kad utama (baki di detail).
    // Phase 2.3C — 'hours_unverified' sudah ditunjuk oleh cip status ("Hours not
    // verified"); elak paparan berganda dalam senarai amaran.
    final signals = place.negativeSignals
        .where(_negativeSignalKeys.containsKey)
        .where((s) => s != 'hours_unverified')
        .take(2)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (s.isSample) ...[
            _SampleBanner(l: l, offline: s.source == 'offline_fallback'),
            const SizedBox(height: 12),
          ],
          PlaceImage(
            name: place.name,
            category: place.cuisine,
            photoUrl: place.photoUrl,
            height: 210,
            width: double.infinity,
            borderRadius: 24,
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  place.name,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: context.mm.onCard,
                  ),
                ),
              ),
              _MatchBadge(score: place.matchScore, isSample: s.isSample),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (isUnverifiedShop(place.placeId))
                _InfoBadge(
                  key: const Key('suggestion-unverified'),
                  text: l.t('ownMapUnverified'),
                  color: context.mm.onCardMuted,
                ),
              _InfoBadge(
                text: place.rating > 0
                    ? '★ ${place.rating} (${place.userRatingCount})'
                    : l.t('ratingUnknown'),
              ),
              _InfoBadge(
                text: formatPlaceDistance(place.distanceKm) ??
                    l.t('distanceUnknown'),
              ),
              // Phase 2.3C — status buka BERASAS BUKTI (helper tunggal). "Open
              // now" HANYA bila waktu disahkan + buka; jika tidak → neutral.
              _InfoBadge(
                text: l.t(availabilityLabelKey(place)),
                color: showsOpenNow(place)
                    ? AppColors.openGreen
                    : context.mm.onCardMuted,
              ),
              _InfoBadge(
                text: placePriceText(
                      priceEstimate: place.priceEstimate,
                      priceLevel: place.priceLevel,
                      t: l.t,
                    ) ??
                    l.t('priceRangeUnknown'),
              ),
            ],
          ),
          // Cip mood + radius kecil (Prompt 5/7).
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SoftChip(text: '${l.t('moodLabel')}: ${l.t(ctx.selectedMood)}'),
              _SoftChip(text: '${ctx.effectiveRadiusKm.round()} km'),
            ],
          ),
          if (signals.isNotEmpty) ...[
            const SizedBox(height: 14),
            ...signals.map((sig) => _WarningChip(text: l.t(_negativeSignalKeys[sig]!))),
          ],
          const SizedBox(height: 20),
          Text(
            l.t('whyPicked'),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: context.mm.onCard,
            ),
          ),
          const SizedBox(height: 10),
          ...reasons.map(
            (key) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  const Icon(Icons.check_circle,
                      color: AppColors.healthyGreen, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(l.t(key))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          LocationPreviewCard(place: place, source: 'suggestion_card'),
          const SizedBox(height: 24),
          // CTA utama: accept sebenar, atau log manual untuk sample.
          PrimaryCtaButton(
            label: s.isSample
                ? l.t('logManually')
                : l.t('letsEatHere'),
            onPressed: s.processing
                ? null
                : (s.isSample ? _sampleManualLog : _accept),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: s.processing ? null : _openRejectSheet,
            child: Text(l.t('rejectSuggestion')),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => _openDetail(place),
            child: Text(l.t('viewDetails')),
          ),
        ],
      ),
    );
  }

  /// Elak papar kunci teknikal mentah (cth. some_raw_key tanpa terjemahan).
  bool _isDisplayable(AppLocalizations l, String key) {
    final v = l.t(key);
    if (v == key && !v.contains(' ')) return false;
    return true;
  }
}

/// Isi satu kad leret. Ringkas: butiran penuh ada dalam profil kedai.
class _TasteCard extends StatelessWidget {
  const _TasteCard({required this.place, required this.isDisplayable});
  final PlaceSummary place;
  final bool Function(String key) isDisplayable;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), mm = context.mm;
    final reasons = place.matchReasonKeys.where(isDisplayable).take(3);
    final cautions = place.negativeSignals
        .where((k) => k != 'hours_unverified')
        .map((k) => _negativeSignalKeys[k])
        .nonNulls
        .take(2);
    final distance = formatPlaceDistance(place.distanceKm);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: mm.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: mm.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, box) => ListView(
          padding: EdgeInsets.zero,
          physics: const ClampingScrollPhysics(),
          children: [
            PlaceImage(
              name: place.name,
              category: place.cuisine,
              photoUrl: place.photoUrl,
              height: (box.maxHeight * (box.maxHeight > 560 ? 0.42 : 0.32))
                  .clamp(84.0, 340.0),
              width: double.infinity,
              borderRadius: 0,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          place.name,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 22,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            color: mm.onCard,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _MatchBadge(score: place.matchScore, isSample: false),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (place.cuisine.isNotEmpty) place.cuisine,
                      if (distance != null) distance,
                    ].join(' · '),
                    style: TextStyle(fontSize: 14, color: mm.onCardMuted),
                  ),
                  if (place.address.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        shopAddressText(l, place.address),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: mm.onCardMuted),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (isUnverifiedShop(place.placeId))
                        _InfoBadge(
                          key: const Key('suggestion-unverified'),
                          text: l.t('ownMapUnverified'),
                          color: mm.onCardMuted,
                        ),
                      _InfoBadge(
                        text: l.t(availabilityLabelKey(place)),
                        color: showsOpenNow(place)
                            ? AppColors.openGreen
                            : mm.onCardMuted,
                      ),
                      if (place.priceLevel > 0)
                        _InfoBadge(
                          text: placePriceText(
                                priceEstimate: place.priceEstimate,
                                priceLevel: place.priceLevel,
                                t: l.t,
                              ) ??
                              l.t('priceRangeUnknown'),
                        ),
                    ],
                  ),
                  if (reasons.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    for (final key in reasons)
                      _CardLine(
                        icon: Icons.check_circle,
                        color: AppColors.healthyGreen,
                        text: l.t(key),
                        style: TextStyle(fontSize: 14.5, color: mm.onCard),
                      ),
                  ],
                  if (cautions.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    for (final key in cautions)
                      _CardLine(
                        icon: Icons.info_outline,
                        color: mm.onCardMuted,
                        text: l.t(key),
                        style: TextStyle(fontSize: 13, color: mm.onCardMuted),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardLine extends StatelessWidget {
  const _CardLine(
      {required this.icon,
      required this.color,
      required this.text,
      required this.style});
  final IconData icon;
  final Color color;
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: style)),
          ],
        ),
      );
}

class _RoundAction extends StatelessWidget {
  const _RoundAction(
      {super.key,
      required this.icon,
      required this.label,
      required this.color,
      required this.onPressed,
      this.small = false});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onPressed;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final size = small ? 48.0 : 62.0;
    return IconButton.outlined(
      tooltip: label,
      onPressed: onPressed,
      icon: Icon(icon, size: small ? 22 : 32),
      style: IconButton.styleFrom(
        fixedSize: Size(size, size),
        foregroundColor: color,
        disabledForegroundColor: context.mm.onCardFaint,
        backgroundColor: context.mm.card,
        side: BorderSide(
            color: onPressed == null
                ? context.mm.border
                : color.withValues(alpha: 0.6),
            width: small ? 1 : 2),
      ),
    );
  }
}

class _SampleBanner extends StatelessWidget {
  const _SampleBanner({required this.l, this.offline = false});
  final AppLocalizations l;

  /// NET-01: fallback offline dapat label khusus "Mod offline".
  final bool offline;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.softYellow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warmYellow),
      ),
      child: Row(
        children: [
          Icon(offline ? Icons.wifi_off : Icons.science_outlined,
              size: 18, color: AppColors.warningOrange),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Kad kuning kekal dua-dua mod → teks WAJIB gelap.
                Text(l.t(offline ? 'offlineSample' : 'samplePreview'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: AppColors.darkText)),
                Text(l.t('sampleNote'),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.mutedText)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchBadge extends StatelessWidget {
  const _MatchBadge({required this.score, required this.isSample});
  final int score;
  final bool isSample;

  @override
  Widget build(BuildContext context) {
    // Sample = skor dilembutkan (kelabu + tilde), bukan dakwaan padanan sebenar.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: isSample ? AppColors.mutedText : AppColors.primaryRed,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        isSample ? '~$score%' : '$score%',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 16,
        ),
      ),
    );
  }
}

class _WarningChip extends StatelessWidget {
  const _WarningChip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.softYellow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warmYellow),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 18, color: AppColors.darkText),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                  fontSize: 12.5, height: 1.3, color: AppColors.darkText),
            ),
          ),
        ],
      ),
    );
  }
}

class _SoftChip extends StatelessWidget {
  const _SoftChip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.softYellow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppColors.darkText),
      ),
    );
  }
}

class _InfoBadge extends StatelessWidget {
  const _InfoBadge({super.key, required this.text, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: context.mm.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.mm.border),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: color ?? context.mm.onCard,
        ),
      ),
    );
  }
}

/// Keadaan "tiada lagi cadangan" — pilihan luaskan radius / tukar mood /
/// spin semula / balik Home (Prompt 7).
class _NoMoreState extends StatelessWidget {
  const _NoMoreState({
    required this.onIncreaseRadius,
    required this.onChangeMood,
    required this.onSpinAgain,
    required this.onBackHome,
    this.onUndo,
  });

  final VoidCallback onIncreaseRadius;
  final VoidCallback onChangeMood;
  final VoidCallback onSpinAgain;
  final VoidCallback onBackHome;

  /// Kembalikan kad terakhir yang dileret ke kiri.
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MmIcon(MmIconType.lapar,
                size: 48, color: context.mm.onCardMuted),
            const SizedBox(height: 12),
            Text(
              l.t('noMoreSuggestions'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: context.mm.onCard,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onIncreaseRadius,
                icon: const Icon(Icons.zoom_out_map, size: 20),
                label: Text(l.t('increaseRadius')),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onChangeMood,
                icon: const Icon(Icons.mood, size: 20),
                label: Text(l.t('changeMood')),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onSpinAgain,
                icon: const Icon(Icons.casino, size: 20),
                label: Text(l.t('spinAgain')),
              ),
            ),
            const SizedBox(height: 10),
            if (onUndo != null)
              TextButton(
                key: const Key('swipe-undo-last'),
                onPressed: onUndo,
                child: Text(l.t('swipeUndo')),
              ),
            TextButton(
              onPressed: onBackHome,
              child: Text(l.t('backHome')),
            ),
          ],
        ),
      ),
    );
  }
}
