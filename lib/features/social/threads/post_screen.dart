import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../comment_sheet.dart';
import '../post_card.dart';
import '../saved_posts.dart';
import '../social_providers.dart';
import 'thread_item.dart';

/// Satu siaran dengan semua balasannya. Dibuka dari feed, carian dan notifikasi.
class PostScreen extends ConsumerStatefulWidget {
  const PostScreen({super.key, required this.postId, this.initial});

  final String postId;

  /// Siaran yang sudah ada pada skrin sebelumnya, dipapar sementara memuat.
  final FeedPostData? initial;

  @override
  ConsumerState<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends ConsumerState<PostScreen> {
  final _reply = FocusNode();

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  void _toFeed() =>
      context.canPop() ? context.pop() : context.go(RoutePaths.social);

  Widget _message(String text, String button, VoidCallback onTap) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: AppColors.threadsMuted,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              TextButton(onPressed: onTap, child: Text(button)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final live = ref.watch(postByIdProvider(widget.postId));
    final gone = live is AsyncData<FeedPostData?> && live.value == null ||
        isDenied(live.error);
    final post = live.valueOrNull ?? widget.initial;
    return Scaffold(
      backgroundColor: AppColors.threadsBg,
      appBar: AppBar(
        backgroundColor: AppColors.threadsBg,
        foregroundColor: AppColors.threadsText,
        surfaceTintColor: Colors.transparent,
        // Dibuka terus daripada notifikasi: tiada skrin sebelumnya.
        leading: BackButton(onPressed: _toFeed),
        title: Text(l.t('threadsPost'),
            style: TextStyle(
                color: AppColors.threadsText, fontWeight: FontWeight.w800)),
      ),
      body: gone
          ? _message(l.t('threadsPostGone'), l.t('threadsBackToFeed'),
              () => context.go(RoutePaths.social))
          : post != null
              ? CommentThread(
                  postId: widget.postId,
                  focus: _reply,
                  header: _header(l, post),
                )
              : live.hasError && !live.isLoading
                  ? _message(l.t('threadsPostFailed'), l.t('retryAction'),
                      () => ref.invalidate(postByIdProvider(widget.postId)))
                  : const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _header(AppLocalizations l, FeedPostData post) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: PostCard(
              post: post,
              expanded: true,
              onReply: _reply.requestFocus,
            ),
          ),
          Divider(height: 1, thickness: 0.6, color: AppColors.threadsBorder),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            child: Text(
              l.t('commentsTitle'),
              style: TextStyle(
                  color: AppColors.threadsText,
                  fontSize: 15,
                  fontWeight: FontWeight.w800),
            ),
          ),
        ],
      );
}
