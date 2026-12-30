import 'package:flutter/material.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import 'thread_pages.dart';
import '../../../core/widgets/app_states.dart';
import '../../../core/widgets/food_avatar.dart';

/// Keadaan kosong atau gagal bagi satu senarai. Masih boleh ditarik untuk
/// dikemas kini.
class FeedMessage extends StatelessWidget {
  const FeedMessage({
    super.key,
    this.face = MoodFace.chat,
    required this.text,
    this.note,
    this.button,
    this.onTap,
    this.second,
    this.onSecond,
  });

  final FoodAvatarSpec face;
  final String text;
  final String? note, button, second;
  final VoidCallback? onTap, onSecond;

  @override
  Widget build(BuildContext context) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(32, 72, 32, 120),
        children: [
          Center(
            child: ExcludeSemantics(child: FoodAvatar(spec: face, radius: 46)),
          ),
          const SizedBox(height: 18),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: AppColors.threadsText,
                fontSize: 16,
                height: 1.4,
                fontWeight: FontWeight.w700),
          ),
          if (note != null) ...[
            const SizedBox(height: 8),
            Text(
              note!,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: AppColors.threadsMuted, fontSize: 14, height: 1.45),
            ),
          ],
          if (button != null) ...[
            const SizedBox(height: 18),
            Center(child: FilledButton(onPressed: onTap, child: Text(button!))),
          ],
          if (second != null)
            Center(
                child: TextButton(onPressed: onSecond, child: Text(second!))),
        ],
      );
}

/// Hujung senarai: memuat, gagal dengan cuba lagi, atau sudah habis.
class FeedFooter extends StatelessWidget {
  const FeedFooter({
    super.key,
    required this.state,
    required this.onMore,
    this.showEnd = true,
  });

  final OlderPostsState state;
  final VoidCallback onMore;
  final bool showEnd;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final quiet = TextStyle(color: AppColors.threadsMuted, fontSize: 13);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: state.busy
          ? const Center(
              child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2)))
          : state.failed
              ? FeedProblem(text: l.t('threadsOlderFailed'), onRetry: onMore)
              : state.done && showEnd
                  ? Text(l.t('threadsEnd'),
                      textAlign: TextAlign.center, style: quiet)
                  : const SizedBox.shrink(),
    );
  }
}

/// Satu bahagian yang gagal, dengan jalan untuk mencuba lagi.
class FeedProblem extends StatelessWidget {
  const FeedProblem({super.key, required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.threadsMuted, fontSize: 13)),
          TextButton(
              onPressed: onRetry,
              child: Text(AppLocalizations.of(context).t('retryAction'))),
        ],
      );
}
