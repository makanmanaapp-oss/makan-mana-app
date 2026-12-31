import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/widgets/food_badge.dart';
import '../groups/wall_share.dart';
import 'badge_board.dart';
import 'badge_catalog.dart';

/// Gambar badge pada peringkat [level]; 0 kelabu dan berkunci.
class BadgePicture extends StatelessWidget {
  const BadgePicture(this.art, this.level, {super.key, this.size = 88});

  final BadgeArt art;
  final int level;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FoodBadge(
      art: art,
      tier: art.tierAt(level),
      size: size,
      semanticLabel: '${l.t(art.nameKey)}, '
          '${l.t(level == 0 ? 'badgeNotYet' : art.levelKey(level))}',
    );
  }
}

/// Emas di atas ungu, untuk kad badge khas.
const kSpecialGold = Color(0xFFFFE27A);

/// Kiraan menuju KPI, contohnya "3 / 5 malam", dengan bar.
class BadgeKpi extends StatelessWidget {
  const BadgeKpi(this.badge, this.level,
      {super.key, this.center = true, this.onDark = false});

  final BadgeState badge;
  final int level;
  final bool center;

  /// Di atas kad ungu badge khas.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), mm = context.mm;
    final goal = badge.goalOf(level);
    return Column(
      crossAxisAlignment:
          center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: badge.progressTo(level),
              minHeight: 6,
              color: onDark ? kSpecialGold : AppColors.primaryRed,
              backgroundColor: onDark ? Colors.white24 : mm.border,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          '${badgeNumber(context, badge.done.clamp(0, goal))} / '
          '${badgeNumber(context, goal)} ${l.t(badge.art.unitKey)}',
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: TextStyle(
              fontSize: 12.5,
              height: 1.25,
              fontWeight: FontWeight.w600,
              color: onDark ? Colors.white : mm.onCardMuted),
        ),
      ],
    );
  }
}

String badgeDate(BuildContext context, DateTime at) =>
    MaterialLocalizations.of(context).formatShortDate(at);

Future<void> shareBadge(BuildContext context, BadgeArt art, int level) {
  final l = AppLocalizations.of(context);
  return showWallShareSheet(
      context,
      WallShare.badge(art, level,
          name: l.t(art.nameKey), levelName: l.t(art.levelKey(level))));
}

/// Butiran satu badge: apa yang dikira dan KPI setiap peringkatnya.
Future<void> showBadgeDetail(BuildContext context, BadgeArt art) =>
    // [context] halaman di belakang: helaian kongsi dibuka selepas ini ditutup.
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      // Sedikit halaman di belakang sentiasa nampak untuk menutup helaian.
      constraints: BoxConstraints(
          maxWidth: 640, maxHeight: MediaQuery.sizeOf(context).height * .92),
      backgroundColor: context.mm.card,
      builder: (sheet) => _BadgeDetail(art, onShare: (level) {
        Navigator.pop(sheet);
        shareBadge(context, art, level);
      }),
    );

class _BadgeDetail extends ConsumerStatefulWidget {
  const _BadgeDetail(this.art, {required this.onShare});
  final BadgeArt art;
  final void Function(int level) onShare;

  @override
  ConsumerState<_BadgeDetail> createState() => _BadgeDetailState();
}

class _BadgeDetailState extends ConsumerState<_BadgeDetail> {
  bool _saving = false;
  String? _problem;

  Future<void> _show(BadgeBoard board, bool on) async {
    final now = [for (final b in board.shown) b.art];
    if (on && now.length >= kBadgesShown) {
      setState(() => _problem = 'badgeShowFull');
      return;
    }
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      await ref.read(badgeBoardProvider.notifier).show([
        for (final a in now)
          if (a != widget.art) a,
        if (on) widget.art,
      ]);
    } catch (_) {
      _problem = 'badgeShowFailed';
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), mm = context.mm;
    final board = ref.watch(badgeBoardProvider).valueOrNull;
    final badge = board?[widget.art] ?? BadgeState.none(widget.art);
    final muted = TextStyle(fontSize: 14, height: 1.4, color: mm.onCardMuted);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: BadgePicture(badge.art, badge.level, size: 132)),
          const SizedBox(height: 12),
          Text(l.t(badge.art.nameKey),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 22,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: mm.onCard)),
          const SizedBox(height: 4),
          Text(
              l.t(badge.level == 0
                  ? 'badgeNotYet'
                  : badge.art.levelKey(badge.level)),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryRed)),
          const SizedBox(height: 18),
          Text(l.t('badgeCounted'), style: _heading(mm)),
          const SizedBox(height: 4),
          Text(l.t(badge.art.howKey), style: muted),
          const SizedBox(height: 16),
          Text(l.t('badgeKpi').replaceFirst('{unit}', l.t(badge.art.unitKey)),
              style: _heading(mm)),
          const SizedBox(height: 2),
          for (var level = 1; level <= badge.goals.length; level++)
            _LevelRow(badge, level),
          if (!badge.complete) ...[
            const SizedBox(height: 10),
            BadgeKpi(badge, badge.level + 1, center: false),
          ],
          if (badge.level > 0 && board != null) ...[
            const SizedBox(height: 14),
            Material(
              color: Colors.transparent,
              child: SwitchListTile(
                key: const Key('badge-show'),
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.primaryRed,
                title: Text(l.t('badgeShow'),
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: mm.onCard)),
                value: badge.shown != null,
                onChanged: _saving ? null : (on) => _show(board, on),
              ),
            ),
            if (_problem case final problem?)
              Semantics(
                liveRegion: true,
                child: Text(l.t(problem),
                    style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryRed)),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('badge-share'),
              onPressed: () => widget.onShare(badge.level),
              icon: const Icon(Icons.ios_share_outlined, size: 20),
              label: Text(l.t('badgeShare')),
            ),
          ],
        ],
      ),
    );
  }

  static TextStyle _heading(MMColors mm) =>
      TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: mm.onCard);
}

class _LevelRow extends StatelessWidget {
  const _LevelRow(this.badge, this.level);
  final BadgeState badge;
  final int level;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), mm = context.mm;
    final got = badge.level >= level;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Icon(got ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 22, color: got ? AppColors.openGreen : mm.iconMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.t(badge.art.levelKey(level)),
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: mm.onCard)),
                  if (got)
                    Text(
                        l.t('badgeDoneOn').replaceFirst('{date}',
                            badgeDate(context, badge.reached[level - 1])),
                        style:
                            TextStyle(fontSize: 12.5, color: mm.onCardMuted)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(badgeNumber(context, badge.goalOf(level)),
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: mm.onCard)),
          ],
        ),
      ),
    );
  }
}

/// Ucapan apabila badge atau peringkat baharu dicapai.
Future<void> showNewBadges(BuildContext context, List<BadgeState> fresh) {
  HapticFeedback.mediumImpact();
  return showDialog<void>(
      context: context,
      builder: (dialog) => _NewBadges(fresh, onShare: (badge) {
            Navigator.pop(dialog);
            shareBadge(context, badge.art, badge.level);
          }));
}

class _NewBadges extends StatelessWidget {
  const _NewBadges(this.fresh, {required this.onShare});
  final List<BadgeState> fresh;
  final void Function(BadgeState badge) onShare;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), mm = context.mm;
    final one = fresh.length == 1 ? fresh.single : null;
    final still = MediaQuery.disableAnimationsOf(context);
    return Dialog(
      backgroundColor: mm.card,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        // Butang kekal di luar bahagian yang boleh ditatal: banyak badge atau
        // tulisan besar tidak boleh menyembunyikan "Tutup".
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: still ? 1 : .6, end: 1),
                      duration: Duration(milliseconds: still ? 0 : 520),
                      curve: Curves.elasticOut,
                      builder: (_, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: one != null
                          ? Center(
                              child:
                                  BadgePicture(one.art, one.level, size: 168))
                          : Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 10,
                              children: [
                                for (final b in fresh)
                                  SizedBox(
                                    width: 92,
                                    child: Column(
                                      children: [
                                        BadgePicture(b.art, b.level, size: 76),
                                        const SizedBox(height: 4),
                                        Text(l.t(b.art.nameKey),
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                                fontSize: 12.5,
                                                height: 1.2,
                                                fontWeight: FontWeight.w700,
                                                color: mm.onCard)),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                          one != null
                              ? l.t('badgeNew')
                              : l
                                  .t('badgeNewMany')
                                  .replaceFirst('{n}', '${fresh.length}'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryRed)),
                    ),
                    if (one != null) ...[
                      const SizedBox(height: 4),
                      Text(l.t(one.art.nameKey),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 24,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              color: mm.onCard)),
                      const SizedBox(height: 4),
                      Text(
                          '${l.t(one.art.levelKey(one.level))} · '
                          '${badgeNumber(context, one.goalOf(one.level))} '
                          '${l.t(one.art.unitKey)}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: mm.onCardMuted)),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (one != null)
              FilledButton.icon(
                key: const Key('badge-new-share'),
                onPressed: () => onShare(one),
                icon: const Icon(Icons.ios_share_outlined, size: 20),
                label: Text(l.t('badgeShare')),
              )
            else
              FilledButton(
                key: const Key('badge-new-all'),
                onPressed: () {
                  final router = GoRouter.of(context);
                  Navigator.pop(context);
                  router.push(RoutePaths.badges);
                },
                child: Text(l.t('badgeSeeAll')),
              ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.t('badgeClose')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hingga tiga badge pilihan pada profil makanan. Tiada apa-apa dipaparkan
/// kepada orang lain jika pemiliknya belum memilih.
class ProfileBadges extends ConsumerWidget {
  const ProfileBadges({super.key, required this.uid, required this.isMe});

  final String uid;
  final bool isMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final shown =
        ref.watch(shownBadgesProvider(uid)).valueOrNull ?? const <ShownBadge>[];
    final mine = isMe && ref.watch(badgeBoardProvider).valueOrNull != null;
    if (shown.isEmpty && !mine) return const SizedBox.shrink();
    final body = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.threadsSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.threadsBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: shown.isEmpty
                ? Text(l.t('badgeChoose'),
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.threadsText))
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final b in shown)
                        Expanded(
                          child: Column(
                            children: [
                              BadgePicture(b.art, b.level, size: 58),
                              const SizedBox(height: 4),
                              Text(l.t(b.art.nameKey),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      height: 1.2,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.threadsText)),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          if (mine)
            Icon(Icons.chevron_right, color: AppColors.threadsMuted, size: 22),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Semantics(
        container: true,
        button: mine,
        label: l.t('badgeChosen'),
        child: mine
            ? InkWell(
                key: const Key('profile-badges'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => context.push(RoutePaths.badges),
                child: body)
            : body,
      ),
    );
  }
}
