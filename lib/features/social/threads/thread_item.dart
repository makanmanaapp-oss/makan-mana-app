import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../post_card.dart';
import '../saved_posts.dart';
import '../social_providers.dart';

/// Pelayan menolak siaran ini: ia disorok, atau dijadikan peribadi.
bool isDenied(Object? error) =>
    error is FirebaseException && error.code == 'permission-denied';

/// Satu siaran dalam senarai, dengan garis di bawahnya.
class ThreadItem extends ConsumerWidget {
  const ThreadItem({
    super.key,
    required this.post,
    this.follow = false,
    this.highlight = const [],
    this.distanceKm,
  });

  final FeedPostData post;

  /// Benar bagi siaran yang dibaca sekali sahaja (siaran lama dan hasil
  /// carian): kiraannya dikemas kini semasa ia di skrin, dan siaran yang sudah
  /// dipadam tidak lagi dipaparkan.
  final bool follow;
  final List<String> highlight;
  final double? distanceKm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var shown = post;
    if (follow) {
      final live = ref.watch(postByIdProvider(post.id));
      if (isDenied(live.error)) return const SizedBox.shrink();
      if (live is AsyncData<FeedPostData?>) {
        final now = live.value;
        if (now == null) return const SizedBox.shrink();
        shown = now;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PostCard(post: shown, highlight: highlight, distanceKm: distanceKm),
        Divider(height: 1, thickness: 0.6, color: AppColors.threadsBorder),
      ],
    );
  }
}
