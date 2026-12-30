import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_states.dart';
import '../../explore/own_data/own_data_map_controller.dart';
import '../../explore/own_data/own_data_map_providers.dart';
import '../food_profile.dart';
import '../social_providers.dart';
import 'feed_parts.dart';
import 'thread_item.dart';
import 'thread_pages.dart';
import 'thread_places.dart';

/// Tab "Berdekatan": siaran tentang kedai yang benar-benar dekat, dengan jarak.
///
/// Tanpa data kedai kita sendiri (binaan yang belum menghidupkannya) jarak tidak
/// dapat dikira, jadi tab ini memaparkan siaran yang menyebut kedai sahaja.
class NearbyFeed extends ConsumerStatefulWidget {
  const NearbyFeed({super.key});

  @override
  ConsumerState<NearbyFeed> createState() => _NearbyFeedState();
}

class _NearbyFeedState extends ConsumerState<NearbyFeed>
    with AutomaticKeepAliveClientMixin {
  /// Halaman siaran lama yang dibaca sendiri sebelum menunggu pengguna.
  static const _pagesAlone = 2, _enough = 5;

  OwnDataPoint? _here;
  bool _asking = false, _notFound = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _here = ref.read(ownDataLocationHintProvider)();
  }

  Future<void> _ask() async {
    setState(() => _asking = true);
    OwnDataPoint? at;
    try {
      at = await ref.read(ownDataLocationReaderProvider)();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _asking = false;
      _here = at ?? _here;
      _notFound = at == null;
    });
  }

  VoidCallback _locate(List<FeedPostData> posts) => () =>
      unawaited(ref.read(threadPlacesProvider.notifier).locate(posts, _here!));

  void _loadOlder() {
    final head = ref.read(publicFeedProvider).valueOrNull;
    if (head != null && head.isNotEmpty) {
      unawaited(ref
          .read(olderPublicPostsProvider.notifier)
          .more(after: head.last, limit: 60));
    }
  }

  Future<void> _refresh() async {
    setState(() => _here = ref.read(ownDataLocationHintProvider)() ?? _here);
    ref.invalidate(publicFeedProvider);
    try {
      await ref
          .read(publicFeedProvider.future)
          .timeout(const Duration(seconds: 12));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context).t('staleDataNotice'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l = AppLocalizations.of(context);
    final feed = ref.watch(publicFeedProvider);
    final head = feed.valueOrNull;
    if (head == null) {
      return feed.isLoading
          ? const Center(child: CircularProgressIndicator())
          : FeedMessage(
              face: MoodFace.lost,
              text: l.t('feedUnavailable'),
              button: l.t('retryAction'),
              onTap: () => ref.invalidate(publicFeedProvider),
            );
    }
    final older = ref.watch(olderPublicPostsProvider);
    final hidden = {
      ...?ref.watch(myBlockedIdsProvider).valueOrNull,
      ...?ref.watch(myMutedIdsProvider).valueOrNull,
    };
    final fresh = {for (final p in head) p.id};
    final aboutShops = [
      for (final p in joinPosts(head, older.posts))
        if (shopOf(p.data) != null && !hidden.contains(p.data['authorUid'])) p,
    ];
    final measured = ref.watch(ownDataSettingsProvider).enabled;
    final here = _here;

    if (measured && here == null) {
      return _asking
          ? const Center(child: CircularProgressIndicator())
          : FeedMessage(
              text: l.t(
                  _notFound ? 'threadsNearbyNoLocation' : 'threadsNearbyAsk'),
              note: l.t('threadsNearbyWhy'),
              button: l.t(_notFound ? 'retryAction' : 'threadsNearbyUse'),
              onTap: () => unawaited(_ask()),
              second: _notFound ? l.t('exploreOpenSettings') : null,
              onSecond: () =>
                  unawaited(ref.read(ownDataLocationSettingsProvider)()),
            );
    }
    final places = ref.watch(threadPlacesProvider);
    final shown = <(FeedPostData, double?)>[
      for (final p in aboutShops)
        if (!measured)
          (p, null)
        else if (places.distanceOf(p.data, here!) case final km?)
          (p, km),
    ];
    final unread = !places.failed &&
        shown.length < _enough &&
        older.read < _pagesAlone &&
        !older.done &&
        !older.failed;
    final locating = measured &&
        !places.failed &&
        (places.busy ||
            !places.covers(here!) ||
            aboutShops.any((p) => !places.knows(p.data)));
    if (measured && here != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (locating) {
          unawaited(
              ref.read(threadPlacesProvider.notifier).locate(aboutShops, here));
        } else if (unread) {
          _loadOlder();
        }
      });
    }
    if (shown.isEmpty &&
        (locating || (unread && head.isNotEmpty) || older.busy)) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      color: AppColors.primaryRed,
      child: shown.isEmpty
          ? places.failed
              ? FeedMessage(
                  face: MoodFace.lost,
                  text: l.t('threadsNearbyFailed'),
                  button: l.t('retryAction'),
                  onTap: _locate(aboutShops),
                )
              : FeedMessage(
                  text: measured
                      ? l
                          .t('threadsNearbyEmpty')
                          .replaceFirst('{km}', '${nearbyKm.round()}')
                      : l.t('nearbyEmpty'),
                  button: older.done ? null : l.t('threadsSearchOlder'),
                  onTap: _loadOlder,
                )
          : NotificationListener<ScrollNotification>(
              onNotification: (n) {
                // Selepas bingkai: tatal boleh berubah semasa layout, ketika
                // provider belum boleh diubah.
                if (n.metrics.extentAfter < 900 &&
                    !older.failed &&
                    !older.busy &&
                    !older.done) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _loadOlder();
                  });
                }
                return false;
              },
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
                itemCount: shown.length + 1,
                itemBuilder: (context, i) {
                  if (i == shown.length) {
                    return places.failed
                        ? FeedProblem(
                            text: l.t('threadsNearbyFailed'),
                            onRetry: _locate(aboutShops))
                        : FeedFooter(
                            state: older, onMore: _loadOlder, showEnd: false);
                  }
                  final (p, km) = shown[i];
                  return ThreadItem(
                    key: ValueKey(p.id),
                    post: p,
                    follow: !fresh.contains(p.id),
                    distanceKm: km,
                  );
                },
              ),
            ),
    );
  }
}
