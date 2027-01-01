import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/constants/app_colors.dart';
import '../../core/providers.dart';
import '../../core/widgets/makan_avatar.dart';
import '../social/food_profile.dart';
import '../social/live_identity.dart';
import '../social/own/own_threads.dart' show groupPostIds;
import '../social/social_providers.dart';

/// Dua komen pertama sesebuah siaran, untuk dinding grup.
final commentPreviewProvider = StreamProvider.autoDispose
    .family<List<FeedPostData>, String>((ref, postId) {
  if (!ref.watch(firebaseReadyProvider) || postId.isEmpty) {
    return Stream.value(const []);
  }
  if (ref.watch(ownThreadsProvider) case final own?
      when !groupPostIds.contains(postId)) {
    return own.comments(postId).map((all) => all.take(2).toList());
  }
  return FirebaseFirestore.instance
      .collection('feed_posts')
      .doc(postId)
      .collection('comments')
      .where('status', isEqualTo: kCommentStatusActive)
      .orderBy('createdAt', descending: false)
      .limit(2)
      .snapshots()
      .map((snap) => [
            for (final d in snap.docs) FeedPostData(id: d.id, data: d.data()),
          ]);
});

/// Komen di bawah satu siaran pada dinding: dua yang pertama, pautan ke
/// semuanya, dan kotak untuk menulis. [onOpen] membuka perbualan penuh.
class WallComments extends ConsumerWidget {
  const WallComments({
    super.key,
    required this.post,
    required this.onOpen,
    required this.canComment,
  });

  final FeedPostData post;
  final void Function({required bool write}) onOpen;
  final bool canComment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final total = (post.data['commentCount'] as num?)?.toInt() ?? 0;
    final hidden = {
      ...?ref.watch(myBlockedIdsProvider).valueOrNull,
      ...?ref.watch(myMutedIdsProvider).valueOrNull,
    };
    final comments = total <= 0
        ? const <FeedPostData>[]
        : [
            for (final c
                in ref.watch(commentPreviewProvider(post.id)).valueOrNull ??
                    const <FeedPostData>[])
              if (!hidden.contains(c.data['authorUid'])) c,
          ];
    if (total <= 0 && !canComment) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(50, 0, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final c in comments) _comment(ref, l, c),
          if (total > comments.length)
            TextButton(
              onPressed: () => onOpen(write: false),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.threadsMuted,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(48, 40),
                textStyle:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              child: Text(l.t('wallAllComments').replaceFirst('{n}', '$total')),
            ),
          if (canComment) _write(ref, l),
        ],
      ),
    );
  }

  Widget _comment(WidgetRef ref, AppLocalizations l, FeedPostData c) {
    final who = resolveAuthorIdentity(
      ref,
      l,
      uid: c.data['authorUid'] as String? ?? '',
      snapshotName: c.data['displayName'] as String?,
      snapshotPhotoUrl: c.data['photoUrl'] as String?,
      snapshotPreset: c.data['avatarPreset'] as String?,
    );
    return InkWell(
      onTap: () => onOpen(write: false),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MakanAvatar(
              radius: 13,
              photoUrl: who.photoUrl,
              presetId: who.avatarPreset,
              displayName: who.displayName,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  // Permukaan sama putih dengan latar dalam mod cerah.
                  color: AppColors.threadsBorder.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: '${who.displayName}  ',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    TextSpan(text: c.data['text'] as String? ?? ''),
                  ]),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: AppColors.threadsText,
                      fontSize: 13.5,
                      height: 1.3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _write(WidgetRef ref, AppLocalizations l) {
    final me = ref.watch(myUserDocProvider).valueOrNull;
    return Semantics(
      button: true,
      child: InkWell(
        key: Key('tulis-komen-${post.id}'),
        onTap: () => onOpen(write: true),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              MakanAvatar(
                radius: 13,
                photoUrl: me?['photoUrl'] as String?,
                presetId: me?['avatarPreset'] as String?,
                displayName: me?['displayName'] as String?,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 38,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.threadsBorder),
                  ),
                  child: Text(l.t('wallWriteComment'),
                      style: TextStyle(
                          color: AppColors.threadsMuted, fontSize: 13.5)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
