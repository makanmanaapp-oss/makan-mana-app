import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/providers.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/food_badge.dart';
import 'badge_board.dart';
import 'badge_catalog.dart';
import 'badge_nudges.dart';
import 'badge_widgets.dart';

/// "Badge saya": tiga kategori (Pemula, Pertengahan, Legend), dua belas badge
/// dalam setiap satu, masing-masing dengan KPI.
class BadgeScreen extends ConsumerStatefulWidget {
  const BadgeScreen({super.key});

  @override
  ConsumerState<BadgeScreen> createState() => _BadgeScreenState();
}

class _BadgeScreenState extends ConsumerState<BadgeScreen> {
  /// Kategori yang dibuka; null sehingga pengguna memilih sendiri.
  int? _picked;
  bool _celebrating = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      await ref.read(badgeBoardProvider.future);
      if (mounted) await ref.read(badgeBoardProvider.notifier).opened();
    } catch (_) {
      // Ralat dipaparkan oleh halaman.
    }
  }

  Future<void> _celebrate() async {
    final fresh = ref.read(badgeBoardProvider).valueOrNull?.fresh ?? const [];
    if (!mounted || _celebrating || fresh.isEmpty) return;
    _celebrating = true;
    unawaited(ref.read(badgeBoardProvider.notifier).celebrated());
    await showNewBadges(context, fresh);
    _celebrating = false;
  }

  /// Kategori pertama yang belum penuh.
  static int _working(BadgeBoard board) {
    for (var level = 1; level < kBadgeLevels; level++) {
      if (board.reachedAt(level) < board.regular.length) return level;
    }
    return kBadgeLevels;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final signedIn = ref.watch(currentUidProvider).isNotEmpty;
    final async = ref.watch(badgeBoardProvider);
    final board = async.valueOrNull;
    if (board != null && board.fresh.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate());
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.t('badgeTitle'))),
      body: !signedIn
          ? AppEmptyState(
              face: MoodFace.love,
              title: l.t('badgeSignIn'),
              ctaLabel: l.t('login'),
              onCta: () => context.push(RoutePaths.login))
          : board != null
              ? _board(l, board)
              : async.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : AppErrorState(
                      message: l.t('badgeFailed'),
                      retryLabel: l.t('retryAction'),
                      onRetry: () => ref.invalidate(badgeBoardProvider)),
    );
  }

  Widget _board(AppLocalizations l, BadgeBoard board) {
    final mm = context.mm;
    final level = _picked ?? _working(board);
    final nearest = board.nearest;
    return RefreshIndicator(
      color: AppColors.primaryRed,
      onRefresh: () => ref
          .read(badgeBoardProvider.notifier)
          .recount(BadgeSource.values.toSet()),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 1; i <= kBadgeLevels; i++) ...[
                if (i > 1) const SizedBox(width: 8),
                Expanded(
                  child: _LevelTab(
                    level: i,
                    reached: board.reachedAt(i),
                    total: board.regular.length,
                    selected: i == level,
                    onTap: () => setState(() => _picked = i),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (board.complete)
            Text(l.t('badgeAllDone'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: mm.onCard))
          else if (nearest != null)
            _Nearest(nearest),
          for (final badge in board.special) ...[
            const SizedBox(height: 12),
            _Special(badge),
          ],
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, box) {
            // Tulisan besar atau telefon kecil: dua lajur, supaya nama dan KPI
            // tidak dipotong.
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final columns = box.maxWidth / scale < 300 ? 2 : 3;
            const gap = 8.0;
            final width = ((box.maxWidth - gap * (columns - 1)) / columns)
                .floorToDouble();
            return Wrap(
              spacing: gap,
              runSpacing: 20,
              children: [
                for (final badge in board.regular)
                  SizedBox(width: width, child: _BadgeTile(badge, level)),
              ],
            );
          }),
          const SizedBox(height: 28),
          for (final (icon, key) in const [
            (Icons.lock_outline, 'badgePrivate'),
            (Icons.workspace_premium_outlined, 'badgeForever'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: mm.iconMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(l.t(key),
                        style: TextStyle(
                            fontSize: 13, height: 1.4, color: mm.onCardMuted)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Satu kategori: pingat, nama dan berapa yang sudah dicapai.
class _LevelTab extends StatelessWidget {
  const _LevelTab({
    required this.level,
    required this.reached,
    required this.total,
    required this.selected,
    required this.onTap,
  });

  final int level, reached, total;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), mm = context.mm;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? mm.softFill : mm.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
              color: selected ? AppColors.primaryRed : mm.border,
              width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('badge-level-$level'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
            child: Column(
              children: [
                ExcludeSemantics(
                  child: FoodBadge(
                      art: BadgeArt.kakiMakan,
                      tier: BadgeTier.values[level],
                      size: 52),
                ),
                const SizedBox(height: 6),
                // Satu baris: perkataan Tamil tidak boleh dipecahkan di tengah.
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(l.t(badgeLevelKey(level)),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 13.5,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            color: mm.onCard))),
                const SizedBox(height: 2),
                Text('$reached / $total',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: mm.onCardMuted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Nearest extends StatelessWidget {
  const _Nearest(this.badge);
  final BadgeState badge;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), mm = context.mm;
    final next = badge.level + 1;
    return Semantics(
      button: true,
      child: Material(
        color: mm.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: mm.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('badge-nearest'),
          onTap: () => showBadgeDetail(context, badge.art),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: FoodBadge(
                      art: badge.art, tier: BadgeTier.values[next], size: 64),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.t('badgeNearest'),
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryRed)),
                      const SizedBox(height: 2),
                      Text(
                          '${l.t(badge.art.nameKey)} · '
                          '${l.t(badgeLevelKey(next))}',
                          style: TextStyle(
                              fontSize: 15.5,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                              color: mm.onCard)),
                      const SizedBox(height: 8),
                      BadgeKpi(badge, next, center: false),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Badge khas: di luar tiga kategori, sentiasa nampak.
class _Special extends StatelessWidget {
  const _Special(this.badge);
  final BadgeState badge;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Semantics(
      button: true,
      child: Material(
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF5A33A0), Color(0xFF2F1752)],
            ),
          ),
          child: InkWell(
            key: Key('badge-${badge.art.name}'),
            onTap: () => showBadgeDetail(context, badge.art),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  // Berwarna walaupun belum dicapai: inilah yang dikejar.
                  ExcludeSemantics(
                    child: FoodBadge(
                        art: badge.art, tier: BadgeTier.khas, size: 84),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.t('badgeSpecialTitle'),
                            style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: kSpecialGold)),
                        const SizedBox(height: 2),
                        Text(l.t(badge.art.nameKey),
                            style: const TextStyle(
                                fontSize: 16,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                                color: Colors.white)),
                        const SizedBox(height: 8),
                        if (badge.complete)
                          Row(
                            children: [
                              const Icon(Icons.check_circle,
                                  size: 18, color: kSpecialGold),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                    l.t('badgeDoneOn').replaceFirst('{date}',
                                        badgeDate(context, badge.reached.last)),
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white)),
                              ),
                            ],
                          )
                        else
                          BadgeKpi(badge, 1, center: false, onDark: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile(this.badge, this.level);
  final BadgeState badge;
  final int level;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), mm = context.mm;
    final got = badge.level >= level;
    return Semantics(
      button: true,
      child: InkWell(
        key: Key('badge-${badge.art.name}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => showBadgeDetail(context, badge.art),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            children: [
              BadgePicture(badge.art, got ? level : 0, size: 88),
              const SizedBox(height: 6),
              Text(l.t(badge.art.nameKey),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13.5,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: mm.onCard)),
              const SizedBox(height: 6),
              if (got)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.check_circle,
                        size: 16, color: AppColors.openGreen),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                          '${badgeNumber(context, badge.goalOf(level))} '
                          '${l.t(badge.art.unitKey)}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 12.5,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: mm.onCardMuted)),
                    ),
                  ],
                )
              else
                BadgeKpi(badge, level),
            ],
          ),
        ),
      ),
    );
  }
}
