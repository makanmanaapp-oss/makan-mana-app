import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/providers.dart';
import '../../models/place_summary.dart';
import '../taste/taste_compat.dart';
import '../taste/taste_taxonomy.dart';
import 'coach_text.dart';
import 'dish_advisor.dart';

/// Senarai hidangan yang dicadangkan, bersama peringatan alahan yang jujur.
class DishAdviceList extends StatelessWidget {
  const DishAdviceList({
    super.key,
    required this.advice,
    required this.limits,
    this.onAte,
  });

  final DishAdvice advice;
  final FoodLimits limits;
  final void Function(DishPick pick)? onAte;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final code = l.locale.languageCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (advice.picks.isEmpty)
          Text(
            l.t('coachNoDish'),
            style: TextStyle(
                fontSize: 13, height: 1.4, color: mm.onCardMuted),
          ),
        for (final (i, p) in advice.picks.indexed) ...[
          if (i > 0) Divider(height: 25, color: mm.border),
          _DishRow(pick: p, onAte: onAte == null ? null : () => onAte!(p)),
        ],
        if (limits.allergies.isNotEmpty) ...[
          const SizedBox(height: 14),
          CoachNote(
            icon: Icons.health_and_safety_outlined,
            text: [
              if (advice.unchecked.isNotEmpty)
                CoachText('coachAllergyUnchecked', {
                  'names': [
                    for (final a in advice.unchecked) allergyName(a, code)
                  ].join(', '),
                }).of(l),
              kAllergyDisclaimer[code] ?? kAllergyDisclaimer['ms']!,
            ].join(' '),
          ),
        ],
      ],
    );
  }
}

/// Nama alahan dalam bahasa pengguna; teks sendiri dikekalkan.
String allergyName(String id, String languageCode) {
  final canonical = canonicalAllergyIdFromLegacy(id);
  for (final list in [kAllergensCommon, kAllergensLocal, kAllergensOther]) {
    for (final o in list) {
      if (o.id == canonical) return o.label(languageCode);
    }
  }
  return id;
}

class _DishRow extends ConsumerWidget {
  const _DishRow({required this.pick, this.onAte});

  final DishPick pick;
  final VoidCallback? onAte;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final d = pick.dish;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          d.nameFor(l.locale.languageCode),
          style: TextStyle(
              fontSize: 15, fontWeight: FontWeight.w800, color: mm.onCard),
        ),
        const SizedBox(height: 4),
        Text(
          CoachText('coachDishNumbers', {
            'cal': d.calories,
            'p': d.protein,
            'rm': d.price,
          }).of(l),
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: mm.onCardMuted),
        ),
        if (pick.reasons.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            [for (final r in pick.reasons) r.of(l)].join(' · '),
            style: TextStyle(fontSize: 12.5, height: 1.4, color: mm.onCard),
          ),
        ],
        if (pick.shop != null)
          ShopLine(shop: pick.shop!, onTap: () => openShop(context, pick.shop!)),
        if (onAte != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: onAte,
              style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
              icon: const Icon(Icons.check, size: 18),
              label: Text(l.t('coachAteThis')),
            ),
          ),
      ],
    );
  }
}

/// Buka profil kedai.
void openShop(BuildContext context, PlaceSummary shop) {
  ProviderScope.containerOf(context, listen: false)
      .read(currentSuggestionProvider.notifier)
      .state = shop;
  context.push('/restaurant/${shop.placeId}');
}

/// Kedai yang jenisnya sepadan; ketik untuk membuka profilnya.
class ShopLine extends StatelessWidget {
  const ShopLine({
    super.key,
    required this.shop,
    required this.onTap,
    this.textKey = 'coachShopNear',
  });

  final String textKey;

  final PlaceSummary shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              const Icon(Icons.storefront_outlined,
                  size: 18, color: AppColors.primaryRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  CoachText(textKey, {
                    'name': shop.name,
                    'km': shop.distanceKm.toStringAsFixed(1),
                  }).of(l),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: mm.onCard),
                ),
              ),
              Icon(Icons.chevron_right, size: 20, color: mm.iconMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nota kecil dengan ikon di dalam kad.
class CoachNote extends StatelessWidget {
  const CoachNote({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: mm.iconMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style:
                TextStyle(fontSize: 12.5, height: 1.4, color: mm.onCardMuted),
          ),
        ),
      ],
    );
  }
}
