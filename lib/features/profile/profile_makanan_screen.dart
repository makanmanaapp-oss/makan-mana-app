import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/providers.dart';
import '../../core/providers/makanmana_user_context_provider.dart';
import '../../core/widgets/menu_group.dart';

/// 🍜 Profil Makanan — pusat kawalan selera makan.
/// Membaca terus dari MakanManaUserContext (Prompt 2) dan menghala ke
/// editor yang menyimpan melalui kaedah kemas kini konteks.
class ProfileMakananScreen extends ConsumerStatefulWidget {
  const ProfileMakananScreen({super.key});

  @override
  ConsumerState<ProfileMakananScreen> createState() =>
      _ProfileMakananScreenState();
}

class _ProfileMakananScreenState extends ConsumerState<ProfileMakananScreen> {
  @override
  void initState() {
    super.initState();
    // Pastikan konteks terhidrat (dilangkau jika sudah).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
      if (uid.isNotEmpty) {
        ref.read(makanManaUserContextProvider.notifier).loadForUser(uid);
      }
    });
  }

  String _dietLabel(AppLocalizations l, String diet) => switch (diet) {
        'vegetarian' => l.t('dietVegetarian'),
        'vegan' => l.t('dietVegan'),
        'pescatarian' => l.t('dietPescatarian'),
        _ => l.t('dietNone'),
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = ref.watch(makanManaUserContextProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l.t('profileMakanan'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          // Ringkasan selera (live dari konteks).
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primaryRed, Color(0xFFFF6B45)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.t('pmSummary'),
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _pill(context, _dietLabel(l, c.dietType)),
                    _pill(
                        context,
                        c.halalPreference
                            ? l.t('halalYes')
                            : l.t('halalAny')),
                    _pill(context, 'RM${c.budgetMin}–RM${c.budgetMax}'),
                    _pill(context, '${c.effectiveRadiusKm.round()} km'),
                    _pill(
                        context,
                        l.t('pmSpiceLevel').replaceAll(
                            '{n}', '${c.spicyPreference.clamp(0, 3)}')),
                    if (c.favoriteCuisines.isNotEmpty)
                      _pill(
                          context,
                          l.t('pmCuisineCount').replaceAll(
                              '{n}', '${c.favoriteCuisines.length}')),
                    if (c.allergies.isNotEmpty)
                      _pill(
                          context,
                          l.t('pmAllergyCount')
                              .replaceAll('{n}', '${c.allergies.length}')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          MenuGroup(
            children: [
              MenuRow(
                icon: Icons.psychology_outlined,
                label: l.t('foodMemory'),
                onTap: () => context.push('/food-memory'),
              ),
              MenuRow(
                icon: Icons.restaurant_menu,
                label: l.t('tasteProfile'),
                onTap: () => context.push('/taste'),
              ),
              MenuRow(
                icon: Icons.spa_outlined,
                label: l.t('pmDietAllergy'),
                onTap: () => context.push('/pm/diet-allergy'),
              ),
              MenuRow(
                icon: Icons.tune,
                label: l.t('pmBudgetRadius'),
                onTap: () => context.push('/pm/budget-radius'),
              ),
              MenuRow(
                icon: Icons.ramen_dining_outlined,
                label: l.t('pmFavCuisine'),
                onTap: () => context.push('/pm/cuisine'),
              ),
              MenuRow(
                icon: Icons.local_fire_department_outlined,
                label: l.t('pmSpice'),
                onTap: () => context.push('/pm/spice'),
              ),
              MenuRow(
                icon: Icons.schedule_outlined,
                label: l.t('pmMealTime'),
                onTap: () => context.push('/pm/meal-time'),
              ),
              MenuRow(
                icon: Icons.flag_outlined,
                label: l.t('proGoalTitle'),
                subtitle: switch (c.dietGoal) {
                  'sihat' => l.t('goalSihat'),
                  'jimat' => l.t('goalJimat'),
                  'seimbang' => l.t('goalSeimbang'),
                  final other => other,
                },
                onTap: () => context.push('/pro/diet-goal'),
              ),
              // Jambatan Fit Food (status sahaja — tiada penjana workout).
              MenuRow(
                icon: Icons.fitness_center_outlined,
                label: l.t('pmFitFoodGoal'),
                subtitle: switch (c.fitGoal) {
                  '' || 'none' => l.t('pmNoFitGoal'),
                  'healthyLifestyle' => l.t('fitGoalHealthy'),
                  'fatLoss' => l.t('fitGoalFatLoss'),
                  'leanBody' => l.t('fitGoalLean'),
                  'bodyRecomp' => l.t('fitGoalRecomp'),
                  'muscleGain' => l.t('fitGoalMuscle'),
                  'sportPerformance' => l.t('fitGoalSport'),
                  final other => other,
                },
                onTap: () => context.push('/fit/onboarding'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(BuildContext context, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: context.mm.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.mm.border),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: context.mm.onCard)),
      );
}
