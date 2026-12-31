import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/shop_labels.dart';
import '../../core/utils/shop_picture.dart';
import '../../core/widgets/food_badge.dart';
import '../../core/widgets/makan_avatar.dart';
import '../badges/badge_catalog.dart';
import '../social/live_identity.dart';
import '../social/repost.dart';
import 'wall_share.dart';

/// Kad kedai, profil makan atau siaran yang dikongsi. Disentuh, ia membuka
/// yang asal.
class WallCard extends ConsumerWidget {
  const WallCard({super.key, required this.share, this.interactive = true});

  final WallShare share;

  /// false dalam pratonton sebelum dikongsi.
  final bool interactive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    if (share.kind == WallKind.post) {
      return EmbeddedOriginalCard(
          originalPostId: share.id, interactive: interactive);
    }
    final Widget picture;
    final String kind, title, note, open, route;
    if (share.kind == WallKind.place) {
      picture = ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.asset(
          ShopPicture.of(share.headline, share.category).asset,
          width: 72,
          height: 72,
          fit: BoxFit.cover,
          cacheWidth: 216,
          excludeFromSemantics: true,
        ),
      );
      kind = l.t('wallCardShop');
      title = share.headline;
      note = withShopStatus(l, share.id, share.subtitle);
      open = l.t('wallOpenShop');
      route = '/restaurant/${Uri.encodeComponent(share.id)}';
    } else if (share.badge case final badge?) {
      final goal = badgeNumber(
          context, kBadgeGoals[badge.art]![badge.level - 1]);
      picture = ExcludeSemantics(
        child: FoodBadge(
            art: badge.art, tier: badge.art.tierAt(badge.level), size: 72),
      );
      kind = l.t(badge.art.special ? 'badgeSpecialTitle' : 'badgeCard');
      title = l.t(badge.art.nameKey);
      note = badge.art.special
          ? '$goal ${l.t(badge.art.unitKey)}'
          : '${l.t(badgeLevelKey(badge.level))} · '
              '$goal ${l.t(badge.art.unitKey)}';
      open = l.t('badgeTitle');
      route = RoutePaths.badges;
    } else {
      // Nama, gambar dan @nama sentiasa yang terkini.
      final person = resolveAuthorIdentity(ref, l,
          uid: share.id,
          snapshotName: share.headline,
          snapshotUsername: share.subtitle.replaceFirst('@', ''));
      picture = MakanAvatar(
        radius: 32,
        photoUrl: person.photoUrl,
        presetId: person.avatarPreset,
        displayName: person.displayName,
      );
      final handle = person.username ?? '';
      kind = l.t('wallCardProfile');
      title = person.displayName;
      note = handle.isEmpty ? '' : '@$handle';
      open = l.t('wallOpenProfile');
      route = '/u/${Uri.encodeComponent(share.id)}';
    }
    return Semantics(
      button: interactive,
      label: interactive ? open : null,
      child: Material(
        color: AppColors.threadsSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.threadsBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: interactive ? () => context.push(route) : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                picture,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(kind,
                          style: const TextStyle(
                              color: AppColors.primaryRed,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: AppColors.threadsText,
                              fontSize: 15.5,
                              height: 1.2,
                              fontWeight: FontWeight.w800)),
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(note,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: AppColors.threadsMuted,
                                fontSize: 12.5,
                                height: 1.25)),
                      ],
                    ],
                  ),
                ),
                if (interactive)
                  Icon(Icons.chevron_right, color: AppColors.threadsMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
