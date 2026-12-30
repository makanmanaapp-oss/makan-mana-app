import 'dart:math' as math;

import '../coach/coach_text.dart';
import 'fit_models.dart';
import 'workout_engine.dart';

enum FitAction { logMeal, logWater, logSteps, workout }

/// Satu perkara paling berguna untuk dibuat sekarang.
class FitNudge {
  const FitNudge(this.text, [this.action]);
  final CoachText text;
  final FitAction? action;
}

/// Pilih SATU nasihat: yang paling tertinggal untuk waktu ini.
FitNudge fitNudge({
  required FitnessProfile profile,
  required NutritionTargets targets,
  required DailyMetrics today,
  required DateTime now,
  required int score,
  DailyPlan? plan,
}) {
  final hour = now.hour;
  final training = plan != null && !plan.isRestDay;
  final pending =
      training && !today.workoutCompleted && !today.workoutSkipped;

  if (!today.hasData && hour < 11) {
    return FitNudge(
        CoachText('fitDoStart', {'n': coachNumber(profile.stepTarget)}),
        FitAction.logMeal);
  }
  if (pending && hour >= 17 && hour < 22) {
    return FitNudge(CoachText('fitDoWorkout', {'n': plan.durationMinutes}),
        FitAction.workout);
  }
  if (today.mealCount == 0 && hour >= 11) {
    return const FitNudge(CoachText('fitDoLogMeal'), FitAction.logMeal);
  }
  if (today.caloriesIn > targets.calories * 1.2) {
    return const FitNudge(CoachText('fitDoOver'));
  }
  // Air dijangka sekata dari 8 pagi hingga 10 malam.
  final daytime = ((hour + now.minute / 60 - 8) / 14).clamp(0.0, 1.0);
  if (daytime > 0.15 && today.waterMl < targets.waterMl * daytime * 0.6) {
    return FitNudge(
        CoachText('fitDoWater', {
          'a': _litres(today.waterMl),
          'b': _litres(targets.waterMl),
        }),
        FitAction.logWater);
  }
  final proteinLeft = targets.proteinG - today.proteinG;
  if (hour >= 12 && proteinLeft > 25) {
    return FitNudge(
        CoachText('fitDoProtein', {'n': proteinLeft}), FitAction.logMeal);
  }
  if (hour >= 15 && today.steps < profile.stepTarget * 0.5) {
    return FitNudge(
        CoachText('fitDoSteps', {
          'n': coachNumber(profile.stepTarget - today.steps),
        }),
        FitAction.logSteps);
  }
  if (score >= 80) return const FitNudge(CoachText('fitDoGreat'));
  if (today.workoutCompleted) {
    return const FitNudge(CoachText('fitDoRecover'));
  }
  if (pending) {
    return FitNudge(CoachText('fitDoWorkout', {'n': plan.durationMinutes}),
        FitAction.workout);
  }
  return const FitNudge(CoachText('fitDoSteady'));
}

String _litres(int ml) => (ml / 1000).toStringAsFixed(1);

/// Ringkasan satu minggu (Isnin-Ahad) daripada hari yang BENAR-BENAR direkod.
class FitWeek {
  const FitWeek({
    required this.elapsed,
    required this.dataDays,
    required this.foodDays,
    required this.stepDays,
    required this.trained,
    required this.planned,
    required this.skipped,
    required this.averageSteps,
    required this.averageCalories,
    required this.proteinHits,
    required this.balancedMeals,
    required this.heavyMeals,
    required this.sugaryDrinks,
    required this.summary,
    required this.tips,
    this.comparison,
  });

  final int elapsed, dataDays, foodDays, stepDays, trained, planned, skipped;
  final int averageSteps, averageCalories, proteinHits;
  final int balancedMeals, heavyMeals, sugaryDrinks;
  final CoachText summary;
  final CoachText? comparison;
  final List<CoachText> tips;

  /// Peratus hari yang ada rekod makanan di mana protein cukup.
  int get proteinHitRate =>
      foodDays == 0 ? 0 : (proteinHits / foodDays * 100).round();

  /// Nilai untuk skrin sedia ada dan untuk cache weekly_reports.
  Map<String, dynamic> toReport() => {
        'trackedDays': elapsed,
        'dataDays': dataDays,
        'foodDays': foodDays,
        'hasActivity': dataDays > 0,
        'stepsTracked': stepDays > 0,
        'caloriesTracked': foodDays > 0,
        'profileValid': true,
        'trainingCompleted': trained,
        'trainingPlanned': planned,
        'trainingSkipped': skipped,
        'averageSteps': averageSteps,
        'averageCalories': averageCalories,
        'proteinHitRate': proteinHitRate,
        'healthyMealCount': balancedMeals,
        'heavyMealCount': heavyMeals,
        'sugaryDrinkCount': sugaryDrinks,
        'coachSummary': summary,
        'comparison': comparison,
        'recommendations': tips,
      };
}

FitWeek buildFitWeek({
  required FitnessProfile profile,
  required NutritionTargets targets,
  required DateTime now,
  required List<(DateTime, DailyMetrics)> thisWeek,
  List<(DateTime, DailyMetrics)> lastWeek = const [],
}) {
  final days = [
    for (final d in thisWeek)
      if (daysBetween(d.$1, now) >= 0) d
  ];
  final all = [for (final d in days) d.$2];
  final withData = all.where((m) => m.hasData).length;
  final food = all.where((m) => m.caloriesIn > 0).toList();
  final walked = all.where((m) => m.steps > 0).toList();
  int sum(Iterable<DailyMetrics> list, int Function(DailyMetrics) f) =>
      list.fold(0, (s, m) => s + f(m));
  int average(List<DailyMetrics> list, int Function(DailyMetrics) f) =>
      list.isEmpty ? 0 : (sum(list, f) / list.length).round();

  final trained = all.where((m) => m.workoutCompleted).length;
  final skipped =
      all.where((m) => m.workoutSkipped && !m.workoutCompleted).length;
  final weekdays = trainingWeekdays(profile);
  final planned = weekdays.length;
  final dueByYesterday = weekdays.where((d) => d < now.weekday).length;
  final steps = average(walked, (m) => m.steps);
  final proteinHits =
      food.where((m) => m.proteinG >= targets.proteinG * 0.9).length;
  final balanced = sum(all, (m) => m.healthyMealCount);
  final meals = sum(all, (m) => m.mealCount);
  final sugary = sum(all, (m) => m.sugaryDrinkCount);
  final left = math.max(0, planned - trained);

  final summary = withData == 0
      ? const CoachText('fitWeekNone')
      : trained >= planned
          ? CoachText('fitWeekStrong', {'a': trained, 'b': planned})
          : trained >= dueByYesterday
              ? CoachText('fitWeekOnTrack', {'a': trained, 'b': planned})
              : CoachText('fitWeekBehind', {'a': trained, 'b': planned});

  final tips = <CoachText>[
    if (withData > 0) ...[
      if (left > 0 && trained < dueByYesterday)
        CoachText('fitWeekTipTraining', {'n': left}),
      if (food.length >= 2 && proteinHits < food.length * 0.6)
        CoachText('fitWeekTipProtein', {'a': proteinHits, 'b': food.length}),
      if (sugary > 3) CoachText('fitWeekTipSugar', {'n': sugary}),
      if (walked.isNotEmpty && steps < profile.stepTarget * 0.7)
        CoachText('fitWeekTipSteps', {'n': coachNumber(steps)}),
      if (days.length >= 3 && food.length < days.length / 2)
        CoachText('fitWeekTipLog', {'a': food.length, 'b': days.length}),
    ],
  ];
  if (tips.isEmpty && withData >= 3) {
    tips.add(const CoachText('fitWeekTipKeep'));
  }

  final before = [for (final d in lastWeek) d.$2];
  final beforeTrained = before.where((m) => m.workoutCompleted).length;
  final beforeWalked = before.where((m) => m.steps > 0).toList();

  return FitWeek(
    elapsed: days.length,
    dataDays: withData,
    foodDays: food.length,
    stepDays: walked.length,
    trained: trained,
    planned: planned,
    skipped: skipped,
    averageSteps: steps,
    averageCalories: average(food, (m) => m.caloriesIn),
    proteinHits: proteinHits,
    balancedMeals: balanced,
    heavyMeals: math.max(0, meals - balanced),
    sugaryDrinks: sugary,
    summary: summary,
    comparison: before.any((m) => m.hasData)
        ? CoachText('fitWeekBefore', {
            'a': beforeTrained,
            'b': beforeWalked.isEmpty
                ? '-'
                : coachNumber(average(beforeWalked, (m) => m.steps)),
          })
        : null,
    tips: tips.take(3).toList(),
  );
}

/// Hidangan nampak seimbang berdasarkan nombor yang diisi; null jika nombor
/// tidak cukup untuk menilai.
bool? looksBalanced({required int calories, int protein = 0, int fat = 0}) {
  if (calories <= 0 || (protein == 0 && fat == 0)) return null;
  return calories <= 750 &&
      protein * 4 >= calories * 0.12 &&
      fat * 9 <= calories * 0.38;
}
