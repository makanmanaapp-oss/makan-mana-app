import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import 'shop_review_panel.dart';
import 'shop_reviews.dart';

/// Ulasan delivery dan ulasan yang dilaporkan. Pelayan yang menentukan siapa
/// pentadbir; skrin ini tidak memberi apa-apa kuasa.
class WaitingReviewsScreen extends ConsumerStatefulWidget {
  const WaitingReviewsScreen({super.key});
  @override
  ConsumerState<WaitingReviewsScreen> createState() => _WaitingReviewsState();
}

class _WaitingReviewsState extends ConsumerState<WaitingReviewsScreen> {
  final _busy = <String>{};

  Future<void> _decide(ShopReview review, {required bool show}) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy.add(review.id));
    try {
      await ref.read(shopReviewActionsProvider).decide(review, show: show);
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l.t('reviewShopsErr'))));
      // Mungkin penulisnya sudah memadam ulasan itu.
      ref.invalidate(waitingReviewsProvider);
    }
    if (mounted) setState(() => _busy.remove(review.id));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final read = ref.watch(waitingReviewsProvider);
    final reviews = read.valueOrNull ?? const <ShopReview>[];
    return Scaffold(
      appBar: AppBar(title: Text(l.t('shopReviewQueueTitle'))),
      body: RefreshIndicator(
        onRefresh: () => ref
            .refresh(waitingReviewsProvider.future)
            .then((_) {}, onError: (_) {}),
        child: ListView(
          key: const Key('waiting-reviews'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (read.isLoading) const LinearProgressIndicator(),
            if (read.hasError && !read.isLoading) ...[
              Text(l.t('shopReviewLoadFailed')),
              TextButton(
                onPressed: () => ref.invalidate(waitingReviewsProvider),
                child: Text(l.t('retry')),
              ),
            ] else if (reviews.isEmpty && !read.isLoading)
              Text(
                l.t('shopReviewQueueEmpty'),
                style: theme.textTheme.titleMedium,
              ),
            for (final r in reviews) _card(l, theme, r),
          ],
        ),
      ),
    );
  }

  Widget _card(AppLocalizations l, ThemeData theme, ShopReview r) {
    final busy = _busy.contains(r.id);
    return Card(
      key: ValueKey('waiting-${r.id}'),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              r.place,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(r.author),
                ReviewStars(rating: r.rating, size: 16),
              ],
            ),
            if (r.words.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(r.words),
            ],
            const SizedBox(height: 6),
            Text(
              r.reports > 0
                  ? l
                      .t('shopReviewQueueReports')
                      .replaceAll('{n}', '${r.reports}')
                  : l.t('actDelivery'),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: context.mm.onCardMuted),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: ValueKey('waiting-hide-${r.id}'),
                    onPressed:
                        busy ? null : () => unawaited(_decide(r, show: false)),
                    child: Text(
                      l.t('reviewShopsReject'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: ValueKey('waiting-show-${r.id}'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                    ),
                    onPressed:
                        busy ? null : () => unawaited(_decide(r, show: true)),
                    child: Text(
                      l.t('reviewShopsApprove'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
