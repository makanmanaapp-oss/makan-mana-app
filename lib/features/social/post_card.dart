import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/constants/app_colors.dart';
import '../../core/events/event_types.dart';
import '../../core/providers.dart';
import '../../core/utils/clean_words.dart';
import '../../core/widgets/icon_text.dart';
import '../../core/widgets/makan_avatar.dart';
import '../groups/group_providers.dart' show groupProvider;
import '../groups/wall_cards.dart';
import '../groups/wall_share.dart';
import '../../models/place_summary.dart';
import '../groups/bill_attach.dart';
import 'checkin_utils.dart';
import 'checkin_place.dart';
import 'comment_sheet.dart';
import 'feed_poll_card.dart';
import 'food_profile.dart';
import 'live_identity.dart';
import 'post_image.dart';
import 'post_media.dart';
import 'post_media_carousel.dart';
import 'repost.dart';
import 'saved_posts.dart';
import 'social_providers.dart';
import 'social_time.dart';
import 'social_ui.dart';
import 'threads/post_text.dart';
import 'visibility.dart';

/// Kad siaran gaya Threads: tiada kotak, avatar kiri, aksi ringkas bawah.
class PostCard extends ConsumerStatefulWidget {
  const PostCard({
    super.key,
    required this.post,
    this.expanded = false,
    this.highlight = const [],
    this.distanceKm,
    this.onReply,
    this.showFollow = true,
  });

  final FeedPostData post;

  /// Halaman siaran: teks penuh, dan ketikan tidak membuka halaman lagi.
  final bool expanded;

  /// Perkataan carian untuk ditonjolkan dalam teks.
  final List<String> highlight;

  /// Jarak ke kedai yang disebut, jika diketahui.
  final double? distanceKm;

  /// Menggantikan sheet komen apabila butang balas ditekan.
  final VoidCallback? onReply;

  /// Pautan "Ikut" di sebelah nama. Dimatikan pada profil, yang sudah ada
  /// butangnya sendiri.
  final bool showFollow;

  @override
  ConsumerState<PostCard> createState() => _PostCardState();
}

class _PostCardState extends ConsumerState<PostCard> {
  bool? _likedOverride;
  int _likeDelta = 0;

  /// Baru ditekan "Ikut": pautan hilang terus, dan kembali jika gagal.
  bool _justFollowed = false;

  Map<String, dynamic> get data => widget.post.data;

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Data baru dari stream Firestore = kebenaran muktamad;
    // reset override optimistik supaya kiraan tidak berganda.
    if (!identical(oldWidget.post.data, widget.post.data)) {
      _likedOverride = null;
      _likeDelta = 0;
    }
  }

  String _timeAgo(BuildContext context) {
    final clock = ref.watch(socialClockProvider).valueOrNull;
    final resolved = resolvePostCreatedAt(data);
    return relativePostTime(
      AppLocalizations.of(context),
      resolved.value,
      pending: widget.post.pending,
      now: clock,
    );
  }

  Future<void> _showExactTimestamp(BuildContext context) {
    final l = AppLocalizations.of(context);
    final resolved = resolvePostCreatedAt(data);
    final exact = exactPostPublicationTime(l, resolved.value);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.t('socialPublicationTime')),
        content: Text(exact ?? l.t('timeUnavailable')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l.t('closeAction')),
          ),
        ],
      ),
    );
  }

  Widget _timestampLabel(BuildContext context) => InkWell(
        onTap: () => _showExactTimestamp(context),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Text(
            _timeAgo(context),
            style: TextStyle(color: AppColors.threadsMuted, fontSize: 13),
          ),
        ),
      );

  Future<void> _toggleLike() async {
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    final likedBy = (data['likedBy'] as List?)?.cast<String>() ?? const [];
    final currentlyLiked = _likedOverride ?? likedBy.contains(uid);
    // Optimistic UI; stream akan betulkan bila pelayan sahkan.
    setState(() {
      _likedOverride = !currentlyLiked;
      _likeDelta += currentlyLiked ? -1 : 1;
    });
    ref.read(eventLoggerProvider).logEvent(
          currentlyLiked ? EventType.postUnliked : EventType.postLiked,
          sourceScreen: 'feed',
          metadata:
              postEventMetadata(widget.post.id, data, sourceScreen: 'feed'),
        );
    try {
      await ref.read(socialServiceProvider).toggleLike(widget.post.id);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _likedOverride = currentlyLiked;
        _likeDelta += currentlyLiked ? 1 : -1;
      });
      // Berbalik SAHAJA ialah kegagalan senyap: di luar talian panggilan
      // ditolak dalam milisaat, jadi hati berkelip dan kembali tanpa
      // sebarang penjelasan. Kiraan tetap berbalik seperti dahulu - ini
      // hanya MENAMBAH maklum balas.
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context).t('actionFailed')),
      ));
    }
  }

  /// Kongsi melalui OS share sheet. Ini "Share", BUKAN repost —
  /// tiada dokumen/kiraan dicipta (model repost = prompt akan datang).
  /// Siaran awam boleh dikongsi ke grup saya; yang lain hanya ke luar app.
  Future<void> _sharePost() => canShareToWall(data)
      ? showWallShareSheet(context, WallShare.post(widget.post.id),
          otherApps: _shareOutside)
      : _shareOutside();

  Future<void> _shareOutside() async {
    ref.read(eventLoggerProvider).logEvent(
          EventType.postShared,
          sourceScreen: 'feed',
          metadata:
              postEventMetadata(widget.post.id, data, sourceScreen: 'feed'),
        );
    try {
      await SharePlus.instance.share(ShareParams(text: buildShareText(data)));
    } catch (_) {}
  }

  /// Simpan/nyahsimpan post (users/{uid}/saved_posts). Gagal = snackbar
  /// jujur (contoh: rules belum aktif) — TIDAK pura-pura berjaya.
  Future<void> _toggleSave(bool currentlySaved) async {
    final l = AppLocalizations.of(context);
    try {
      final saved = await toggleSavePost(
        ref,
        postId: widget.post.id,
        postData: data,
        currentlySaved: currentlySaved,
        sourceScreen: 'feed',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(saved ? l.t('postSavedOk') : l.t('postUnsavedOk'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.t('saveFailed'))));
      }
    }
  }

  /// Buka halaman siaran ini, dengan semua balasannya.
  void _openThread(String postId) => context.push('/social/post/$postId',
      extra: postId == widget.post.id ? widget.post : null);

  /// Jalankan tindakan pelayan dan beritahu hasil sebenar, bukan andaian.
  Future<void> _tell(Future<void> Function() action, String doneKey) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    var key = doneKey;
    try {
      await action();
    } catch (_) {
      key = 'actionFailed';
    }
    messenger?.showSnackBar(SnackBar(content: Text(l.t(key))));
  }

  /// Pengarang yang boleh diikut: orang lain, bukan kedai. Null jika saya belum
  /// log masuk.
  String? get _followable {
    final me = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    final author = data['authorUid'];
    return me.isEmpty ||
            _isRestaurantAuthor ||
            author is! String ||
            author.isEmpty ||
            author == me
        ? null
        : author;
  }

  Future<void> _setFollow(String author, String name, bool follow) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final social = ref.read(socialServiceProvider);
    setState(() => _justFollowed = follow);
    var text = l
        .t(follow ? 'threadsFollowed' : 'threadsUnfollowed')
        .replaceFirst('{name}', name);
    try {
      await (follow ? social.followUser(author) : social.unfollowUser(author));
    } catch (e) {
      text = follow
          ? '${l.t('threadsFollowFailed')}${failureCode(e)}'
          : '${l.t('actionFailed')}${failureCode(e)}';
      if (mounted) setState(() => _justFollowed = false);
    }
    messenger?.showSnackBar(SnackBar(content: Text(text)));
  }

  /// Kosong sehingga senarai ikutan saya diketahui, supaya orang yang sudah
  /// diikut tidak sempat kelihatan belum diikut. Pada tulisan sangat besar
  /// nama lebih penting; "Ikut" masih ada dalam menu.
  Widget _followLink(AppLocalizations l, String name, double room) {
    final author = widget.showFollow && !_justFollowed ? _followable : null;
    final mine = ref.watch(myFollowingIdsProvider).valueOrNull;
    if (author == null ||
        mine == null ||
        mine.contains(author) ||
        room < MediaQuery.textScalerOf(context).scale(130)) {
      return const SizedBox.shrink();
    }
    return InkWell(
      key: const Key('post-follow'),
      onTap: () => _setFollow(author, name, true),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Text(
          l.t('follow'),
          maxLines: 1,
          style: TextStyle(
            color: AppColors.threadsLink,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  /// Buka media viewer skrin penuh pada indeks gambar yang ditap (SP8).
  void _openMedia([int index = 0]) {
    context.push('/post/${widget.post.id}/media?i=$index', extra: widget.post);
  }

  Future<void> _maybeDelete() async {
    final l = AppLocalizations.of(context);
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    if (data['authorUid'] != uid) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.t('deletePost')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l.t('cancelAction')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              l.t('deleteAction'),
              style: const TextStyle(color: AppColors.primaryRed),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await _tell(
      () => ref.read(socialServiceProvider).deletePost(widget.post.id),
      'threadsPostDeleted',
    );
  }

  /// WAVE 3D Gate 2 — a restaurant post is authored by the RESTAURANT.
  ///
  /// Identity lock: authorType "restaurant" + canonicalPlaceId/restaurantId.
  /// A restaurant post carries authorUid = null by construction, so it can
  /// never be resolved through a user profile.
  bool get _isRestaurantAuthor => data['authorType'] == 'restaurant';

  /// The canonical restaurant identity of a restaurant post, if present.
  String? get _restaurantCanonicalId {
    for (final key in const ['canonicalPlaceId', 'restaurantId']) {
      final value = data[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  void _openProfile() {
    // Restaurant author -> the EXISTING canonical Restaurant Detail. Never a
    // user profile, and never the acting merchant (which is not in the doc).
    if (_isRestaurantAuthor) {
      final canonicalId = _restaurantCanonicalId;
      if (canonicalId != null) context.push('/restaurant/$canonicalId');
      return;
    }
    final authorUid = data['authorUid'] as String?;
    if (authorUid != null && authorUid.isNotEmpty) {
      context.push('/u/$authorUid');
    }
  }

  CheckinPlace _checkinPlace() => CheckinPlace(
        placeId: data['placeId'] as String?,
        providerPlaceId: data['placeProviderId'] as String?,
        provider: data['placeProvider'] as String? ?? 'manual',
        name: data['placeName'] as String? ?? '',
        areaLabel: data['areaLabel'] as String? ?? '',
        address: data['placeAddress'] as String? ?? '',
        lat: (data['placeLat'] as num?)?.toDouble(),
        lng: (data['placeLng'] as num?)?.toDouble(),
        source: data['placeSource'] as String? ?? 'manual',
        verified: data['placeVerified'] == true,
        isManual: data['isManualPlace'] == true,
      );

  Future<void> _openCheckinPlace() async {
    final place = _checkinPlace();
    // Kedai MakanMana dikenali dengan ID kanonikal; siaran lama mungkin hanya
    // menyimpan ID pembekal.
    final id = place.placeId ?? place.providerPlaceId;
    if (!place.verified || id == null || id.isEmpty) {
      await openCheckinPlaceInMaps(context, place);
      return;
    }
    context.push('/restaurant/$id',
        extra: PlaceSummary(
          placeId: id,
          name: place.name,
          cuisine: '',
          emoji: '🍽️',
          rating: 0,
          userRatingCount: 0,
          priceLevel: 0,
          distanceKm: 0,
          isOpen: true,
          address: place.address,
          matchScore: 0,
          matchReasonKeys: const [],
          source: place.source,
          canonicalPlaceId: place.placeId,
          lat: place.lat,
          lng: place.lng,
        ));
  }

  IconData? _visIcon() => switch (data['visibility']) {
        'followers_only' => Icons.group_outlined,
        'private' => Icons.lock_outline,
        'group_only' => Icons.groups_outlined,
        'unlisted' => Icons.link_off,
        _ => null,
      };

  /// Kad hasil dikongsi (cadangan AI / insight bajet / hasil undian / wallet).
  Widget _shareCard(AppLocalizations l) {
    final postType = data['postType'] as String?;
    final payload = (data['payload'] as Map?)?.cast<String, dynamic>() ?? {};
    if (WallShare.read(payload) case final share?) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: WallCard(share: share),
      );
    }
    final (emoji, title) = switch (postType) {
      'suggestion_result' => ('✨', l.t('shareCardSuggestion')),
      'budget_insight' => ('💸', l.t('shareCardBudget')),
      'group_result' => ('📊', l.t('shareCardGroupResult')),
      'group_poll' => ('🗳️', l.t('shareCardPoll')),
      'meal_wallet_share' => ('🧾', l.t('shareCardWallet')),
      _ => ('🍽️', ''),
    };
    final headline = payload['headline'] as String? ??
        payload['placeName'] as String? ??
        payload['title'] as String? ??
        '';
    final subtitle =
        payload['subtitle'] as String? ?? payload['detail'] as String? ?? '';
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.threadsSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.threadsBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
              Text(title,
                  style: const TextStyle(
                      color: AppColors.primaryRed,
                      fontWeight: FontWeight.w800,
                      fontSize: 12)),
            ],
          ),
          if (headline.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(headline,
                style: TextStyle(
                    color: AppColors.threadsText,
                    fontWeight: FontWeight.w700,
                    fontSize: 15)),
          ],
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(subtitle,
                style:
                    TextStyle(color: AppColors.threadsMuted, fontSize: 12.5)),
          ],
        ],
      ),
    );
  }

  /// Edit kapsyen post sendiri (backend sedia ada: editUserPost).
  Future<void> _editCaption() async {
    final l = AppLocalizations.of(context);
    final controller =
        TextEditingController(text: data['text'] as String? ?? '');
    final newText = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.t('editPostTitle')),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 500,
          minLines: 1,
          maxLines: 5,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l.t('cancelAction')),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(l.t('saveAction')),
          ),
        ],
      ),
    );
    if (newText == null || newText == (data['text'] as String? ?? '')) {
      return;
    }
    if (!mounted || stopFoulWords(context, [newText])) return;
    try {
      await ref
          .read(socialServiceProvider)
          .editPost(postId: widget.post.id, text: newText);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.t('editPostSaved'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.t('postFailed'))));
      }
    }
  }

  /// Tukar keterlihatan post sendiri (backend sedia ada: editUserPost).
  /// Post grup tidak ditawarkan (kekal group_only — jangan bocor keluar).
  Future<void> _changeVisibility() async {
    final l = AppLocalizations.of(context);
    final currentWire = data['visibility'] as String? ?? 'public';
    final current = PostVisibility.values.firstWhere(
      (v) => v.wire == currentWire,
      orElse: () => PostVisibility.public,
    );
    final picked = await showVisibilityPicker(context, current);
    if (picked == null || picked.wire == currentWire) return;
    try {
      await ref
          .read(socialServiceProvider)
          .editPost(postId: widget.post.id, visibility: picked.wire);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.t('editPostSaved'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.t('postFailed'))));
      }
    }
  }

  /// "Tak berminat": sorok post ini (pilihan lokal, boleh buat asal).
  void _notInterested() {
    ref.read(eventLoggerProvider).logEvent(
          EventType.postNotInterested,
          sourceScreen: 'feed',
          metadata:
              postEventMetadata(widget.post.id, data, sourceScreen: 'feed'),
        );
    ref.read(hiddenPostIdsProvider.notifier).update(
          (ids) => {...ids, widget.post.id},
        );
  }

  /// SP6: buka aliran cipta bil dari post/check-in grup (prefill).
  void _createBillFromPost(String groupId) {
    ref.read(eventLoggerProvider).logEvent(
          EventType.billCreateFromPostTapped,
          sourceScreen: 'group_feed',
          metadata: postEventMetadata(widget.post.id, data,
              sourceScreen: 'group_feed'),
        );
    context.push('/groups/$groupId/bills/create', extra: {
      'placeName': data['placeName'] as String? ?? '',
      'total': data['totalSpend'],
      'postId': widget.post.id,
    });
  }

  Future<void> _moreMenu() async {
    final l = AppLocalizations.of(context);
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    final mine = data['authorUid'] == uid;
    final isGroupPost = data['groupId'] != null;
    final groupId = data['groupId'] as String? ?? '';
    // SP6: bil terpaut (jika ada) — menu tunjuk Buka vs Buat/Lekat.
    final attachedBill = isGroupPost
        ? ref.read(
            billForPostProvider((groupId: groupId, postId: widget.post.id)))
        : null;
    // Pemilik dan admin grup menjaga dindingnya (pelayan sendiri sahaja).
    final manages = !mine &&
        groupId.isNotEmpty &&
        ref.read(ownGroupsProvider) != null &&
        const {'owner', 'admin'}.contains(
            ref.read(groupProvider(groupId)).valueOrNull?.data['role']);
    final delete = ListTile(
      leading: const Icon(Icons.delete_outline, color: AppColors.primaryRed),
      title: Text(l.t('deleteAction'),
          style: const TextStyle(color: AppColors.primaryRed)),
      onTap: () {
        Navigator.pop(context);
        _maybeDelete();
      },
    );
    ref.read(eventLoggerProvider).logEvent(
          EventType.postMoreOpened,
          sourceScreen: 'feed',
          metadata:
              postEventMetadata(widget.post.id, data, sourceScreen: 'feed'),
        );
    await showModalBottomSheet<void>(
      context: context,
      // FIX 10.6: JANGAN paksa putih — biar bottomSheetTheme (mm.card gelap /
      // cardWhite terang) uruskan supaya teks ListTile tak jadi putih-atas-putih.
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // SP6: aksi Tong-Tong Bill untuk post/check-in grup.
            if (isGroupPost && attachedBill != null)
              ListTile(
                leading: const Text('🧾', style: TextStyle(fontSize: 20)),
                title: Text(l.t('openLinkedBill')),
                onTap: () {
                  Navigator.pop(ctx);
                  ref.read(eventLoggerProvider).logEvent(
                    EventType.billOpenedFromPost,
                    sourceScreen: 'group_feed',
                    metadata: {
                      'groupId': groupId,
                      'postId': widget.post.id,
                      'billId': attachedBill.$1,
                    },
                  );
                  context.push('/tong-tong/${attachedBill.$1}');
                },
              )
            else if (isGroupPost) ...[
              ListTile(
                leading: const Text('🧾', style: TextStyle(fontSize: 20)),
                title: Text(l.t('createBillFromPost')),
                onTap: () {
                  Navigator.pop(ctx);
                  _createBillFromPost(groupId);
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.add_link, color: AppColors.warmYellow),
                title: Text(l.t('attachExistingBill')),
                onTap: () {
                  Navigator.pop(ctx);
                  showAttachBillSheet(context, ref,
                      groupId: groupId, postId: widget.post.id);
                },
              ),
            ],
            if (mine) ...[
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(l.t('editPostTitle')),
                onTap: () {
                  Navigator.pop(ctx);
                  _editCaption();
                },
              ),
              if (!isGroupPost)
                ListTile(
                  leading: const Icon(Icons.visibility_outlined),
                  title: Text(l.t('changeVisibility')),
                  onTap: () {
                    Navigator.pop(ctx);
                    _changeVisibility();
                  },
                ),
              delete,
            ] else ...[
              if (manages) delete,
              if (_followable case final author?)
                Consumer(builder: (_, menuRef, __) {
                  final following = menuRef
                      .watch(myFollowingIdsProvider)
                      .valueOrNull
                      ?.contains(author);
                  if (following == null) return const SizedBox.shrink();
                  return ListTile(
                    leading: Icon(following
                        ? Icons.person_remove_outlined
                        : Icons.person_add_alt),
                    title: Text(l.t(following ? 'threadsUnfollow' : 'follow')),
                    onTap: () {
                      Navigator.pop(ctx);
                      final name = data['displayName'];
                      _setFollow(
                          author,
                          name is String && name.trim().isNotEmpty
                              ? name.trim()
                              : 'Foodie',
                          !following);
                    },
                  );
                }),
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: Text(l.t('notInterested')),
                onTap: () {
                  Navigator.pop(ctx);
                  _notInterested();
                },
              ),
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: Text(l.t('report')),
                onTap: () {
                  ref.read(eventLoggerProvider).logEvent(
                        EventType.postReportTapped,
                        sourceScreen: 'feed',
                        metadata: postEventMetadata(widget.post.id, data,
                            sourceScreen: 'feed'),
                      );
                  Navigator.pop(ctx);
                  _tell(
                    () => ref.read(socialServiceProvider).reportContent(
                          targetType: 'post',
                          targetId: widget.post.id,
                          targetUid: data['authorUid'] as String?,
                        ),
                    'reportSent',
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.volume_off_outlined),
                title: Text(l.t('mute')),
                onTap: () {
                  Navigator.pop(ctx);
                  final au = data['authorUid'] as String?;
                  if (au != null) {
                    _tell(() => ref.read(socialServiceProvider).muteUser(au),
                        'threadsMuted');
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.block_outlined,
                    color: AppColors.primaryRed),
                title: Text(l.t('block'),
                    style: const TextStyle(color: AppColors.primaryRed)),
                onTap: () {
                  Navigator.pop(ctx);
                  final au = data['authorUid'] as String?;
                  if (au != null) {
                    _tell(() => ref.read(socialServiceProvider).blockUser(au),
                        'blockedProfileNote');
                  }
                },
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// SP8: kad repost biasa — "🔁 {nama} repost semula" + post asal.
  Widget _plainRepostCard(AppLocalizations l, String name) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.repeat, size: 15, color: AppColors.threadsMuted),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: _openProfile,
                  child: Text(
                    '$name ${l.t('repostedSuffix')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: AppColors.threadsMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              _timestampLabel(context),
              InkWell(
                onTap: _moreMenu,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: EdgeInsets.only(left: 6, top: 2, bottom: 2),
                  child: Icon(Icons.more_horiz,
                      size: 18, color: AppColors.threadsMuted),
                ),
              ),
            ],
          ),
          EmbeddedOriginalCard(
            originalPostId: data['repostOfPostId'] as String,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // "Tak berminat": kad runtuh kepada tile kecil + buat asal.
    final hidden = ref.watch(hiddenPostIdsProvider);
    if (hidden.contains(widget.post.id)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(Icons.visibility_off_outlined,
                size: 16, color: AppColors.threadsMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(l.t('postHidden'),
                  style: TextStyle(
                      color: AppColors.threadsMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ),
            InkWell(
              onTap: () => ref
                  .read(hiddenPostIdsProvider.notifier)
                  .update((ids) => {...ids}..remove(widget.post.id)),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(l.t('undoAction'),
                    style: const TextStyle(
                        color: AppColors.warmYellow,
                        fontSize: 13,
                        fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      );
    }
    final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
    // ISSUE 004: identiti pengarang LIVE - profil semasa diutamakan,
    // snapshot post lama sebagai fallback (tiada penulisan semula massa).
    final author = resolveAuthorIdentity(
      ref,
      l,
      // A restaurant post resolves its author from the post's own public
      // restaurant identity. Passing an empty uid keeps resolveAuthorIdentity
      // from doing ANY user-profile lookup for restaurant content.
      uid: _isRestaurantAuthor ? '' : (data['authorUid'] as String? ?? ''),
      snapshotName: data['displayName'] as String?,
      snapshotPhotoUrl: data['photoUrl'] as String?,
      snapshotPreset: data['avatarPreset'] as String?,
    );
    final name = author.displayName;
    // SP8: repost biasa = label kompak + kad post asal (tiada kandungan
    // sendiri, tiada baris aksi — kiraan milik post asal, bukan palsu).
    if (data['postType'] == 'repost' && data['repostOfPostId'] is String) {
      return _plainRepostCard(l, name);
    }
    final emoji = data['emoji'] as String? ?? '😋';
    final text = data['text'] as String?;
    final mediaUrls = postMediaUrls(data);
    final placeName = data['placeName'] as String?;
    final cuisine = data['cuisine'] as String?;
    final isAuto =
        data['type'] == 'auto' || (data['type'] == null && placeName != null);
    final likedBy = (data['likedBy'] as List?)?.cast<String>() ?? const [];
    final liked = _likedOverride ?? likedBy.contains(uid);
    final likeCount = ((data['likeCount'] as num?)?.toInt() ?? 0) + _likeDelta;
    final saved = (ref.watch(mySavedPostIdsProvider).valueOrNull ?? const {})
        .contains(widget.post.id);

    return GestureDetector(
      onTap: widget.expanded ? null : () => _openThread(widget.post.id),
      onLongPress: _maybeDelete,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ISSUE 004: avatar LIVE diutamakan (resolveAuthorIdentity),
            // snapshot post lama kekal fallback.
            MakanAvatar(
              radius: 19,
              photoUrl: author.photoUrl,
              presetId: author.avatarPreset,
              displayName: name,
              emoji: emoji,
              onTap: _openProfile,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (_isRestaurantAuthor) ...[
                        // Official restaurant identity, in the app's existing
                        // chip/badge design language.
                        Padding(
                          key: const Key('post-restaurant-badge'),
                          padding: const EdgeInsets.only(right: 5),
                          child: Icon(Icons.verified_rounded,
                              size: 15, color: AppColors.primaryRed),
                        ),
                      ],
                      // Nama mengambil semua ruang selebihnya, supaya masa
                      // dan menu sebaris pada setiap kad.
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) => Row(
                            children: [
                              Flexible(
                                child: GestureDetector(
                                  onTap: _openProfile,
                                  child: Text(
                                    name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: AppColors.threadsText,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              if (_visIcon() != null) ...[
                                const SizedBox(width: 6),
                                Icon(_visIcon(),
                                    size: 13, color: AppColors.threadsMuted),
                              ],
                              _followLink(l, name, box.maxWidth),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _timestampLabel(context),
                      InkWell(
                        onTap: _moreMenu,
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: EdgeInsets.only(left: 6, top: 2, bottom: 2),
                          child: Icon(Icons.more_horiz,
                              size: 18, color: AppColors.threadsMuted),
                        ),
                      ),
                    ],
                  ),
                  if (isAuto && placeName != null) ...[
                    const SizedBox(height: 2),
                    IconText(
                      Icons.place_outlined,
                      '${l.t('feedAteAt')} $placeName'
                      '${cuisine != null ? ' • $cuisine' : ''}',
                      style: TextStyle(
                        color: AppColors.threadsMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  // Social Prompt 4: metadata check-in (kompak).
                  if (data['type'] == 'checkin') ...[
                    if (placeName != null && placeName.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Row(children: [
                        Expanded(
                          child: InkWell(
                            onTap: _openCheckinPlace,
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: IconText(
                                Icons.place,
                                '${l.t('checkinBadge')} $placeName',
                                style: TextStyle(
                                  color: AppColors.threadsPlace,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: l.t('checkinDirections'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              openCheckinPlaceInMaps(context, _checkinPlace()),
                          icon: Icon(Icons.directions_outlined,
                              size: 18, color: AppColors.threadsPlace),
                        ),
                      ]),
                    ],
                    if (checkinSummaryLine(data).isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        checkinSummaryLine(data),
                        style: TextStyle(
                          color: AppColors.threadsText,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    if ((data['areaLabel'] as String?)?.isNotEmpty ??
                        false) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${l.t('areaPrefix')} ${data['areaLabel']}',
                        style: TextStyle(
                          color: AppColors.threadsMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if ((data['moodTags'] as List?)?.isNotEmpty ?? false) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in (data['moodTags'] as List)
                              .whereType<String>()
                              .take(6))
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.threadsSurface,
                                borderRadius: BorderRadius.circular(12),
                                border:
                                    Border.all(color: AppColors.threadsBorder),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  color: AppColors.threadsText,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                  if (widget.distanceKm case final km?) ...[
                    const SizedBox(height: 2),
                    Text(
                      l.t('threadsAway').replaceFirst('{km}',
                          km < 10 ? km.toStringAsFixed(1) : '${km.round()}'),
                      style: TextStyle(
                        color: AppColors.threadsMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  // Siaran rating: bintang + kedai yang dinilai.
                  if (data['type'] == 'review' &&
                      data['reviewRating'] != null) ...[
                    const SizedBox(height: 3),
                    IconText(
                      Icons.star_rounded,
                      placeName ?? '',
                      count: (data['reviewRating'] as num).toInt(),
                      iconColor: AppColors.warmYellow,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.threadsText,
                      ),
                    ),
                  ],
                  // Siaran berstatus 'hidden' hanya boleh dibaca oleh
                  // pengarangnya (rules WAVE 3C), tetapi ia dirender sama
                  // seperti siaran aktif - pemilik tidak tahu orang lain
                  // tidak nampaknya. Label sahaja; tiada tingkah laku lain
                  // berubah. Semakan pengarang dikekalkan supaya label ini
                  // tidak pernah mendakwa sesuatu tentang siaran orang lain.
                  if (data['status'] == 'hidden' &&
                      data['authorUid'] ==
                          ref.read(authRepositoryProvider).currentUser?.uid)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          Icon(Icons.visibility_off_outlined,
                              size: 14, color: AppColors.threadsMuted),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              l.t('postStatusHidden'),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.threadsMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (text != null && text.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    PostText(
                      text,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.35,
                        color: AppColors.threadsText,
                      ),
                      highlight: widget.highlight,
                      collapseTo: widget.expanded ? null : 8,
                    ),
                  ],
                  if (const {
                    'suggestion_result',
                    'budget_insight',
                    'group_result',
                    'group_poll',
                    'meal_wallet_share',
                  }.contains(data['postType']))
                    _shareCard(l),
                  // QA-DEV17: feed poll interaktif (postType:"poll"). Post lama
                  // tanpa medan `poll` gagal syarat → kekal render biasa.
                  if (data['postType'] == 'poll' && data['poll'] is Map)
                    FeedPollCard(
                      postId: widget.post.id,
                      poll: (data['poll'] as Map).cast<String, dynamic>(),
                    ),
                  // SP8: media — 1 gambar seperti dulu, 2-6 = carousel.
                  if (mediaUrls.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    PostMediaCarousel(
                      postId: widget.post.id,
                      urls: mediaUrls,
                      onOpen: _openMedia,
                    ),
                  ],
                  // SP8: kad asal terbenam untuk quote repost.
                  if (data['postType'] == 'quote_repost' &&
                      data['quotedPostId'] is String)
                    EmbeddedOriginalCard(
                      originalPostId: data['quotedPostId'] as String,
                    ),
                  // SP6: ringkasan Tong-Tong Bil terpaut (post grup
                  // sahaja — kiraan selamat, tiada nama penghutang).
                  if (data['groupId'] != null)
                    PostBillSummaryCard(
                      groupId: data['groupId'] as String,
                      postId: widget.post.id,
                    ),
                  const SizedBox(height: 8),
                  // Baris aksi sosial: like/komen dengan kiraan sebenar
                  // (default 0 — tiada kiraan palsu), kongsi, simpan.
                  // saveCount/shareCount global TIDAK dipapar sebab medan
                  // itu belum wujud (jangan fake).
                  // FIX 4: baris engagement melalui SocialActionButton DIKONGSI
                  // (saiz/sasaran-sentuh/semantik seragam). Logik, warna aktif
                  // dan kiraan KEKAL sama (freeze Fix 1/2).
                  Row(
                    children: [
                      // Kiraan besar pada skrin kecil dengan teks besar
                      // mengecilkan baris ini, bukan terkeluar dari tepi.
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SocialActionButton(
                                icon: liked
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                color: liked
                                    ? AppColors.primaryRed
                                    : AppColors.threadsText,
                                semanticLabel:
                                    l.t(liked ? 'unlikeAction' : 'likeAction'),
                                label: '${likeCount < 0 ? 0 : likeCount}',
                                onTap: _toggleLike,
                              ),
                              const SizedBox(width: 10),
                              SocialActionButton(
                                icon: Icons.mode_comment_outlined,
                                color: AppColors.threadsText,
                                semanticLabel: l.t('replyAction'),
                                label:
                                    '${(data['commentCount'] as num?)?.toInt() ?? 0}',
                                onTap: () {
                                  ref.read(eventLoggerProvider).logEvent(
                                        EventType.postCommentOpened,
                                        sourceScreen: 'feed',
                                        metadata: postEventMetadata(
                                            widget.post.id, data,
                                            sourceScreen: 'feed'),
                                      );
                                  if (widget.onReply case final reply?) {
                                    reply();
                                  } else {
                                    showCommentsSheet(context, widget.post.id);
                                  }
                                },
                              ),
                              const SizedBox(width: 10),
                              // SP8: repost/quote — kiraan sebenar dari pelayan.
                              SocialActionButton(
                                icon: Icons.repeat,
                                color: AppColors.threadsText,
                                semanticLabel: l.t('repostAction'),
                                label:
                                    '${((data['repostCount'] as num?)?.toInt() ?? 0) + ((data['quoteCount'] as num?)?.toInt() ?? 0)}',
                                onTap: () => showRepostSheet(context, ref,
                                    post: widget.post),
                              ),
                              const SizedBox(width: 10),
                              SocialActionButton(
                                icon: Icons.send_outlined,
                                color: AppColors.threadsText,
                                semanticLabel: l.t('shareAction'),
                                onTap: _sharePost,
                              ),
                            ],
                          ),
                        ),
                      ),
                      SocialActionButton(
                        icon: saved ? Icons.bookmark : Icons.bookmark_border,
                        color: saved
                            ? AppColors.warmYellow
                            : AppColors.threadsText,
                        semanticLabel:
                            l.t(saved ? 'removeSavedAction' : 'saveAction'),
                        onTap: () => _toggleSave(saved),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
