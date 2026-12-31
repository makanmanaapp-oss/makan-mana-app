import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/own_data/shop_submission.dart';
import '../../core/providers.dart';
import '../saved_places/saved_places_providers.dart';
import '../social/social_time.dart';
import 'rating_page.dart';
import 'shop_reviews.dart';

/// Butang teks yang bermula sebaris dengan teks di atasnya.
final _flush = TextButton.styleFrom(
  padding: EdgeInsets.zero,
  alignment: AlignmentDirectional.centerStart,
);

/// Kedai yang diulas, seperti yang dipaparkan pada borang.
typedef ReviewedShop = ({String id, String name, String kind});

/// Lima bintang yang dilukis, dengan bacaan untuk pembaca skrin.
class ReviewStars extends StatelessWidget {
  const ReviewStars({super.key, required this.rating, this.size = 18});
  final int rating;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: AppLocalizations.of(context)
            .t('shopReviewStars')
            .replaceAll('{n}', '$rating'),
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i <= 5; i++)
                Icon(
                  i <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: size,
                  color:
                      i <= rating ? AppColors.warmYellow : context.mm.iconMuted,
                ),
            ],
          ),
        ),
      );
}

/// "4.3 · 12 ulasan", atau jemputan menulis yang pertama. Dipaparkan dekat
/// dengan nama kedai; ketikan membawa ke panel ulasan.
class ShopReviewSummary extends ConsumerWidget {
  const ShopReviewSummary({super.key, required this.placeId, this.onTap});
  final String placeId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(currentUidProvider).isEmpty ||
        ref.watch(ownMyShopsProvider) == null) {
      return const SizedBox.shrink();
    }
    final data = ref.watch(shopReviewsProvider(placeId)).valueOrNull;
    if (data == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: const Key('shop-review-summary'),
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(48, 48),
          alignment: AlignmentDirectional.centerStart,
        ),
        onPressed: onTap,
        icon: const Icon(Icons.star_rounded, color: AppColors.warmYellow),
        label: Text(
            data.count == 0 ? l.t('shopReviewNone') : reviewCountText(l, data)),
      ),
    );
  }
}

String reviewCountText(AppLocalizations l, ShopReviews data) {
  final count = l.t('shopReviewCount').replaceAll('{n}', '${data.count}');
  final average = data.average;
  return average == null ? count : '${average.toStringAsFixed(1)} · $count';
}

/// Semua tentang ulasan sebuah kedai: baca, check-in, tulis, ubah, lapor.
class ShopReviewPanel extends ConsumerStatefulWidget {
  const ShopReviewPanel({super.key, required this.shop});
  final ReviewedShop shop;
  @override
  ConsumerState<ShopReviewPanel> createState() => _ShopReviewPanelState();
}

class _ShopReviewPanelState extends ConsumerState<ShopReviewPanel> {
  static const _few = 3;

  bool _busy = false, _all = false;
  String? _message;
  final _reported = <String>{};

  /// Menukar "Ulas dalam 3 minit" tepat pada masanya.
  Timer? _tick;

  String get _id => widget.shop.id;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// Minit yang tinggal; 0 bila borang boleh dibuka.
  int _minutesLeft(DateTime readyAt) {
    final left = readyAt.difference(DateTime.now());
    _tick?.cancel();
    if (left <= Duration.zero) return 0;
    final minutes = (left.inMilliseconds / 60000).ceil();
    _tick = Timer(left - Duration(minutes: minutes - 1), () {
      if (mounted) setState(() {});
    });
    return minutes;
  }

  Future<void> _do(Future<String?> Function(ShopReviewActions actions) act) =>
      _run(() => act(ref.read(shopReviewActionsProvider)));

  Future<void> _run(Future<String?> Function() act) async {
    if (_busy) return; // Ketikan kedua tidak menghantar dua kali.
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    try {
      message = await act();
    } catch (e) {
      message = reviewProblemKey(e);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
    });
  }

  Future<void> _write(ReviewProof proof, {MyReview? mine}) async {
    setState(() => _message = null);
    // Di atas helaian butiran, supaya pengguna kembali ke kedai yang sama.
    final message = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<String>(
        fullscreenDialog: true,
        builder: (_) => RatingPage(
          args: RatingArgs(
            placeId: _id,
            placeName: widget.shop.name,
            emoji: '',
            cuisine: widget.shop.kind,
            source: proof.name,
            mine: mine,
            tellCaller: true,
          ),
        ),
      ),
    );
    if (mounted) setState(() => _message = message);
  }

  Future<bool> _sure(String title, String? body, String yes) async {
    final l = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(l.t(title)),
            content: body == null ? null : Text(l.t(body)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialog).pop(false),
                child: Text(l.t('shopReviewKeep')),
              ),
              TextButton(
                key: const Key('shop-review-sure'),
                onPressed: () => Navigator.of(dialog).pop(true),
                child: Text(l.t(yes)),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _remove() async {
    if (!await _sure('shopReviewRemoveAsk', null, 'shopReviewRemove')) return;
    await _do((a) async {
      await a.remove(_id);
      return null;
    });
  }

  Future<void> _report(ShopReview review) async {
    if (!await _sure(
      'shopReviewReport',
      'shopReviewReportAsk',
      'shopReviewReportSend',
    )) {
      return;
    }
    await _do((a) async {
      await a.report(_id, review);
      _reported.add(review.id);
      return 'shopReviewReported';
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    if (ref.watch(ownMyShopsProvider) == null) return const SizedBox.shrink();
    final guest = ref.watch(currentUidProvider).isEmpty;
    final read = guest ? null : ref.watch(shopReviewsProvider(_id));
    // Kedai yang tiada pada peta kita tidak boleh diulas di sini.
    if (read != null && !read.isLoading) {
      if (read.error case ShopException(problem: ShopProblem.unavailable)) {
        return const SizedBox.shrink();
      }
    }
    final data = read?.valueOrNull;
    final muted =
        theme.textTheme.bodyMedium?.copyWith(color: context.mm.onCardMuted);
    return Column(
      key: const Key('shop-review-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l.t('shopReviewTitle'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        if (guest)
          Text(l.t('shopReviewSignIn'), style: muted)
        else if (data != null) ...[
          if (data.count == 0)
            Text(l.t('shopReviewNone'), style: muted)
          else
            Row(
              children: [
                ReviewStars(rating: (data.average ?? 0).round()),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    reviewCountText(l, data),
                    key: const Key('shop-review-count'),
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          ...data.mine == null ? _ask(l, muted, data) : _own(l, muted, data),
        ] else if (read!.hasError) ...[
          Text(l.t('shopReviewLoadFailed'), style: muted),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const Key('shop-review-retry'),
              style: _flush,
              onPressed: () => ref.invalidate(shopReviewsProvider(_id)),
              child: Text(l.t('retry')),
            ),
          ),
        ] else
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: LinearProgressIndicator(),
          ),
        if (_message case final key?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(l.t(key), key: const Key('shop-review-message')),
            ),
          ),
        if (data != null) ..._others(l, muted, data),
      ],
    );
  }

  /// Belum mengulas: check-in dahulu, tunggu, kemudian tulis.
  List<Widget> _ask(AppLocalizations l, TextStyle? muted, ShopReviews data) {
    final readyAt = data.readyAt;
    final left = readyAt == null ? null : _minutesLeft(readyAt);
    final (IconData icon, String label, String how, VoidCallback? go) =
        switch (left) {
      null => (
          Icons.where_to_vote_outlined,
          l.t('shopReviewCheckin'),
          'shopReviewCheckinHow',
          () => unawaited(_do((a) async =>
              await a.checkIn(_id) ? null : 'shopReviewNoLocation')),
        ),
      0 => (
          Icons.rate_review_outlined,
          l.t('writeReview'),
          'shopReviewReady',
          () => unawaited(_write(ReviewProof.checkin)),
        ),
      final minutes => (
          Icons.hourglass_top,
          l.t('shopReviewWait').replaceAll('{n}', '$minutes'),
          'shopReviewWaitHow',
          null,
        ),
    };
    final lead = _busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(icon);
    final words = Text(label, textAlign: TextAlign.center);
    return [
      // "Pergi sekarang" ialah tindakan utama sehingga borang boleh dibuka.
      if (left == null)
        OutlinedButton.icon(
          key: const Key('shop-review-go'),
          onPressed: _busy ? null : go,
          icon: lead,
          label: words,
        )
      else
        FilledButton.icon(
          key: const Key('shop-review-go'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy ? null : go,
          icon: lead,
          label: words,
        ),
      const SizedBox(height: 6),
      Text(l.t(how), style: muted),
      if (left == null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const Key('shop-review-delivery'),
            style: _flush,
            onPressed:
                _busy ? null : () => unawaited(_write(ReviewProof.delivery)),
            child: Text(l.t('shopReviewDelivery')),
          ),
        ),
    ];
  }

  List<Widget> _own(AppLocalizations l, TextStyle? muted, ShopReviews data) {
    final mine = data.mine!;
    final note = switch (mine.status) {
      ReviewStatus.shown => null,
      ReviewStatus.waiting => 'shopReviewWaiting',
      ReviewStatus.hidden => 'shopReviewHidden',
    };
    return [
      Container(
        key: const Key('shop-review-mine'),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        decoration: BoxDecoration(
          color: context.mm.softFill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l.t('shopReviewMine'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                ReviewStars(rating: mine.rating),
              ],
            ),
            if (mine.words.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(mine.words),
            ],
            if (note != null) ...[
              const SizedBox(height: 6),
              Text(l.t(note), style: muted),
            ],
            Wrap(
              spacing: 16,
              children: [
                TextButton(
                  key: const Key('shop-review-edit'),
                  style: _flush,
                  onPressed: _busy
                      ? null
                      : () => unawaited(_write(mine.proof, mine: mine)),
                  child: Text(l.t('shopReviewEdit')),
                ),
                TextButton(
                  key: const Key('shop-review-remove'),
                  style: _flush,
                  onPressed: _busy ? null : () => unawaited(_remove()),
                  child: Text(l.t('shopReviewRemove')),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _others(AppLocalizations l, TextStyle? muted, ShopReviews data) {
    final others = [
      for (final r in data.reviews)
        if (!r.mine) r,
    ];
    final shown = _all ? others : others.take(_few);
    return [
      if (others.isNotEmpty) const SizedBox(height: 6),
      for (final r in shown)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: ShopReviewTile(
            key: ValueKey('shop-review-${r.id}'),
            review: r,
            onReport: _busy || _reported.contains(r.id)
                ? null
                : () => unawaited(_report(r)),
          ),
        ),
      if (others.length > _few && !_all)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const Key('shop-review-all'),
            style: _flush,
            onPressed: () => setState(() => _all = true),
            child: Text(l.t('shopReviewSeeAll')),
          ),
        )
      else if (_all && data.count > data.reviews.length)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            l.t('shopReviewNewest').replaceAll('{n}', '${data.reviews.length}'),
            style: muted,
          ),
        ),
    ];
  }
}

/// Satu ulasan orang lain.
class ShopReviewTile extends StatelessWidget {
  const ShopReviewTile({super.key, required this.review, this.onReport});
  final ShopReview review;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final muted =
        theme.textTheme.bodySmall?.copyWith(color: context.mm.onCardMuted);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 12),
      decoration: BoxDecoration(
        color: context.mm.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.mm.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  review.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(relativePostTime(l, review.at), style: muted),
              IconButton(
                key: ValueKey('shop-review-report-${review.id}'),
                tooltip: l.t('shopReviewReport'),
                onPressed: onReport,
                icon: const Icon(Icons.outlined_flag, size: 20),
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ReviewStars(rating: review.rating, size: 16),
              // Hanya check-in yang benar-benar dibuktikan di kedai.
              if (review.proof == ReviewProof.checkin)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_outlined,
                        size: 15, color: AppColors.openGreen),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(l.t('shopReviewVerified'), style: muted),
                    ),
                  ],
                ),
            ],
          ),
          if (review.words.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 8, end: 10),
              child: Text(review.words),
            ),
        ],
      ),
    );
  }
}

/// Panel yang sama dalam helaian, untuk halaman kedai.
Future<void> showShopReviews(BuildContext context, ReviewedShop shop) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: ShopReviewPanel(shop: shop),
      ),
    );
