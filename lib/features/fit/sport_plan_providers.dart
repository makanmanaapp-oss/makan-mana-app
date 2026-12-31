import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../coach/sport_plan.dart';
import 'fit_models.dart';
import 'fit_providers.dart';
import 'workout_engine.dart';

/// Pelan 90 hari yang sudah dimulakan bagi satu sukan; null jika belum.
class SportPlanStore extends FamilyNotifier<SportPlan?, String> {
  @override
  SportPlan? build(String arg) {
    final saved = ref
        .watch(appPrefsProvider)
        .sportPlanFor(ref.watch(currentUidProvider), arg);
    if (saved == null) return null;
    try {
      return SportPlan.fromJson(jsonDecode(saved));
    } on FormatException {
      return null;
    }
  }

  void save(SportPlan plan) {
    state = plan;
    ref.read(appPrefsProvider).setSportPlanFor(
        ref.read(currentUidProvider), arg, jsonEncode(plan.toJson()));
  }
}

final sportPlanStoreProvider =
    NotifierProvider.family<SportPlanStore, SportPlan?, String>(
        SportPlanStore.new);

/// Pelan yang disimpan, selepas pantang dan diet SEKARANG ditapis.
final sportPlanProvider = Provider.family<SportPlan?, String>((ref, sport) {
  final plan = ref.watch(sportPlanStoreProvider(sport));
  return plan == null
      ? null
      : fitSportPlan(plan, ref.watch(fitFoodLimitsProvider));
});

/// Kalori sehari dan hari latihan untuk pelan. Tanpa profil Fit, angka biasa
/// digunakan dan skrin memberitahu pengguna.
typedef SportPlanBasis = ({
  bool known,
  int training,
  int rest,
  Set<int> days,
  int? budget,
});

final sportPlanBasisProvider = Provider<SportPlanBasis>((ref) {
  final p = ref.watch(fitProfileProvider).valueOrNull;
  if (p == null) {
    return (
      known: false,
      training: 2000,
      rest: 1850,
      days: const {1, 3, 5},
      budget: null,
    );
  }
  return (
    known: true,
    training: NutritionTargets.fromProfile(p).calories,
    rest: NutritionTargets.fromProfile(p, trainingDay: false).calories,
    days: trainingWeekdays(p),
    budget: p.budgetMax,
  );
});

/// Pelan baharu bermula hari ini, belum disimpan. Pusingan seterusnya memberi
/// susunan yang lain.
final sportPlanDraftProvider =
    Provider.autoDispose.family<SportPlan, String>((ref, sport) {
  final basis = ref.watch(sportPlanBasisProvider);
  final before = ref.watch(sportPlanStoreProvider(sport));
  return planSport(
    sportId: sport,
    start: ref.watch(fitDayProvider),
    limits: ref.watch(fitFoodLimitsProvider),
    trainingDays: basis.days,
    trainingCalories: basis.training,
    restCalories: basis.rest,
    budgetMax: basis.budget,
    round: before == null ? 0 : before.round + 1,
  );
});
