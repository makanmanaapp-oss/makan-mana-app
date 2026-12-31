import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../coach/coach_text.dart';
import '../coach/dish_card.dart';
import '../coach/meal_habits.dart';
import 'energy_trend.dart';
import 'fit_charts.dart';
import 'fit_log_sheets.dart';
import 'fit_models.dart';
import 'fit_profile_validation.dart';
import 'fit_providers.dart';
import 'fit_sheet_parts.dart';
import 'fit_widgets.dart';

/// Baki kalori hari ini, makro dan berapa patut dimakan seterusnya.
class EnergyCard extends StatelessWidget {
  const EnergyCard({
    super.key,
    required this.targets,
    required this.today,
    this.next,
    this.onHow,
  });

  final NutritionTargets targets;
  final DailyMetrics today;
  final ({String slot, int calories, int protein})? next;
  final VoidCallback? onHow;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final left = targets.calories - today.caloriesIn;
    final over = left < 0;
    return FitSectionCard(
      title: l.t('enTitle'),
      trailing: onHow == null
          ? null
          : TextButton(
              onPressed: onHow,
              style: TextButton.styleFrom(
                  minimumSize: const Size(48, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 6)),
              child: Text(l.t('enHow'), textAlign: TextAlign.end),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: coachNumber(left.abs()),
              style: TextStyle(
                  fontSize: 34,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: mm.onCard),
              children: [
                TextSpan(
                  text: ' ${l.t(over ? 'enOver' : 'enLeft')}',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: mm.onCard),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (today.caloriesIn / targets.calories).clamp(0, 1),
                minHeight: 12,
                backgroundColor: mm.border.withValues(alpha: 0.6),
                valueColor: AlwaysStoppedAnimation(
                    over ? AppColors.warningOrange : AppColors.primaryRed),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            CoachText('enEaten', {
              'a': coachNumber(today.caloriesIn),
              'b': coachNumber(targets.calories),
            }).of(l),
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: mm.onCardMuted),
          ),
          const SizedBox(height: 8),
          TargetBar(
            label: l.t('fitProtein'),
            value: today.proteinG,
            target: targets.proteinG,
            unit: 'g',
            color: AppColors.healthyGreen,
          ),
          TargetBar(
            label: l.t('fitCarbs'),
            value: today.carbsG,
            target: targets.carbsG,
            unit: 'g',
            color: const Color(0xFF3B82F6),
          ),
          TargetBar(
            label: l.t('fitFat'),
            value: today.fatG,
            target: targets.fatG,
            unit: 'g',
            color: AppColors.warningOrange,
          ),
          if (next case final n?) ...[
            const SizedBox(height: 10),
            CoachNote(
              icon: Icons.restaurant_outlined,
              text: CoachText(n.protein > 0 ? 'enNext' : 'enNextNoProtein', {
                'slot': mealSlotLabel(l, n.slot),
                'n': coachNumber(n.calories),
                if (n.protein > 0) 'p': n.protein,
              }).of(l),
            ),
          ],
          for (final c in targets.cautions) ...[
            const SizedBox(height: 10),
            CoachNote(icon: Icons.health_and_safety_outlined, text: c.of(l)),
          ],
        ],
      ),
    );
  }
}

const _goalKeys = {
  'healthyLifestyle': 'fitGoalHealthy',
  'fatLoss': 'fitGoalFatLoss',
  'leanBody': 'fitGoalLean',
  'bodyRecomp': 'fitGoalRecomp',
  'muscleGain': 'fitGoalMuscle',
  'sportPerformance': 'fitGoalSport',
};

/// Terangkan sasaran satu demi satu, dengan nombor pengguna sendiri.
Future<void> showEnergyMath(
    BuildContext context, FitnessProfile profile, NutritionTargets t) {
  final l = AppLocalizations.of(context);
  final mm = context.mm;
  String signed(int n) => n > 0 ? '+${coachNumber(n)}' : '−${coachNumber(-n)}';
  String times(double n) => '× ${n.toStringAsFixed(2)}';
  final learned =
      canLearnTarget(profile) && (profile.energyFactor - 1).abs() >= 0.005;
  final sum = t.maintenance + t.goalChange + t.restChange;
  final week = t.kgPerWeek;

  Widget row(String label, String value, {String? note, bool strong = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          fontWeight:
                              strong ? FontWeight.w800 : FontWeight.w600,
                          color: mm.onCard)),
                  if (note != null)
                    Text(note,
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: mm.onCardMuted)),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Text(value,
                style: TextStyle(
                    fontSize: strong ? 16 : 14,
                    fontWeight: FontWeight.w800,
                    color: mm.onCard)),
          ],
        ),
      );
  Widget line() => Divider(height: 1, color: mm.border);

  return showFitSheet<void>(
    context,
    SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SheetTitle(l.t('enHow')),
          const SizedBox(height: 8),
          row(l.t('enBasal'), '${coachNumber(t.basal)} kcal',
              note: l.t('enBasalNote')),
          row(CoachText('enActivity', {'n': profile.trainingDaysPerWeek}).of(l),
              times(t.activity)),
          if (learned) row(l.t('enLearned'), times(profile.energyFactor)),
          line(),
          row(l.t('enMaintain'), '${coachNumber(t.maintenance)} kcal',
              strong: true),
          if (t.goalChange != 0)
            row(
                CoachText('enGoal', {
                  'name': l.t(_goalKeys[profile.mainGoal] ?? 'fitGoalHealthy'),
                }).of(l),
                signed(t.goalChange)),
          if (t.restChange != 0) row(l.t('enRest'), signed(t.restChange)),
          if (t.calories > sum + 5)
            row(l.t('enFloor'), signed(t.calories - sum)),
          line(),
          row(l.t('enTarget'), '${coachNumber(t.calories)} kcal', strong: true),
          const SizedBox(height: 8),
          CoachNote(
            icon: week < -0.05
                ? Icons.trending_down
                : week > 0.05
                    ? Icons.trending_up
                    : Icons.trending_flat,
            text: week.abs() <= 0.05
                ? l.t('enWeekKeep')
                : CoachText(week < 0 ? 'enWeekLose' : 'enWeekGain',
                    {'n': week.abs().toStringAsFixed(1)}).of(l),
          ),
          const SizedBox(height: 10),
          CoachNote(
              icon: Icons.fitness_center_outlined, text: l.t('enTrainingIn')),
          const SizedBox(height: 10),
          CoachNote(icon: Icons.info_outline, text: l.t('enNotMedical')),
          const SizedBox(height: 14),
          Text(l.t('enSources'),
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w800, color: mm.onCard)),
          for (final (key, url) in const [
            ('enSrcAdult', 'https://pubmed.ncbi.nlm.nih.gov/2305711/'),
            ('enSrcYoung', 'https://www.fao.org/4/y5686e/y5686e00.htm'),
            ('enSrcProtein', 'https://doi.org/10.1186/s12970-017-0177-8'),
          ])
            TextButton(
              onPressed: () => launchUrl(Uri.parse(url),
                  mode: LaunchMode.externalApplication),
              style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  padding: EdgeInsets.zero,
                  alignment: AlignmentDirectional.centerStart),
              child: Text(l.t(key), textAlign: TextAlign.start),
            ),
          Text(l.t('enSrcFood'),
              style: TextStyle(
                  fontSize: 12.5, height: 1.4, color: mm.onCardMuted)),
        ],
      ),
    ),
  );
}

/// Timbang berat: dari kad log dan dari kad sasaran.
Future<void> askWeight(BuildContext context, WidgetRef ref) {
  final l = AppLocalizations.of(context);
  final service = ref.read(fitServiceProvider);
  return showNumberSheet(
    context,
    title: l.t('fitLogWeight'),
    unit: 'kg',
    min: FitProfileBounds.weightMinKg,
    max: FitProfileBounds.weightMaxKg,
    errorText: l.t('fitInvalidWeight'),
    onSave: (v) => service.addBodyMeasurement(weightKg: v),
  );
}

/// Sasaran yang belajar daripada rekod. [onlyOffer]: papar hanya apabila ada
/// sasaran baharu untuk ditawarkan (Fit Hari Ini); jika tidak, tunjuk juga
/// apa yang masih kurang (Monitor).
class EnergyTrendCard extends ConsumerWidget {
  const EnergyTrendCard({super.key, this.onlyOffer = false});

  final bool onlyOffer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trend = ref.watch(energyTrendProvider);
    final profile = ref.watch(fitProfileProvider).valueOrNull;
    if (trend == null || profile == null) return const SizedBox.shrink();
    final offer = trend.worthChanging(profile.energyFactor);
    if (onlyOffer && !offer) return const SizedBox.shrink();

    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final service = ref.read(fitServiceProvider);
    final text = TextStyle(fontSize: 13.5, height: 1.45, color: mm.onCard);
    final learned = (profile.energyFactor - 1).abs() >= 0.005;

    int target(double factor) =>
        NutritionTargets.fromProfile(profile.withEnergyFactor(factor)).calories;
    void use(double factor) {
      service.useEnergyFactor(factor);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              CoachText('trUsed', {'n': coachNumber(target(factor))}).of(l))));
    }

    return FitSectionCard(
      title: l.t('trTitle'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!trend.enough) ...[
            Text(l.t('trNeed'), style: text),
            const SizedBox(height: 10),
            for (final (key, have, need) in [
              ('trFoodDays', trend.foodDays, kTrendFoodDays),
              ('trWeighIns', trend.weighIns, kTrendWeighIns),
              ('trSpan', trend.spanDays, kTrendSpan),
            ])
              _Need(label: l.t(key), have: have, need: need),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => askWeight(context, ref),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 46)),
              icon: const Icon(Icons.monitor_weight_outlined, size: 18),
              label: Text(l.t('fitLogWeight')),
            ),
          ] else ...[
            Text(
              CoachText(
                  trend.kgPerWeek <= -0.05
                      ? 'trLose'
                      : trend.kgPerWeek >= 0.05
                          ? 'trGain'
                          : 'trKeep',
                  {
                    'd': trend.foodDays,
                    'a': coachNumber(trend.averageIntake),
                    if (trend.kgPerWeek.abs() >= 0.05)
                      'w': trend.kgPerWeek.abs().toStringAsFixed(1),
                  }).of(l),
              style: text,
            ),
            const SizedBox(height: 8),
            Text(
              trend.estimate == null
                  ? l.t('trOdd')
                  : CoachText('trMeans', {
                      'e': coachNumber(trend.estimate!),
                      'f': coachNumber(trend.formula),
                    }).of(l),
              style: text,
            ),
            if (offer) ...[
              const SizedBox(height: 12),
              SheetSaveButton(
                label: CoachText('trUse', {
                  'n': coachNumber(target(trend.factor!)),
                }).of(l),
                onPressed: () => use(trend.factor!),
              ),
            ] else if (trend.estimate != null) ...[
              const SizedBox(height: 8),
              CoachNote(icon: Icons.check_circle_outline, text: l.t('trSame')),
            ],
          ],
          if (learned && !onlyOffer) ...[
            const SizedBox(height: 10),
            CoachNote(icon: Icons.person_outline, text: l.t('trActive')),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => use(1),
                style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
                child: Text(l.t('trReset')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Need extends StatelessWidget {
  const _Need({required this.label, required this.have, required this.need});

  final String label;
  final int have, need;

  @override
  Widget build(BuildContext context) {
    final mm = context.mm;
    final done = have >= need;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(done ? Icons.check_circle : Icons.circle_outlined,
              size: 19, color: done ? AppColors.healthyGreen : mm.iconMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label,
                style: TextStyle(fontSize: 13, height: 1.35, color: mm.onCard)),
          ),
          const SizedBox(width: 10),
          Text('${have > need ? need : have}/$need',
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: mm.onCard)),
        ],
      ),
    );
  }
}

/// Rekod hari ini mengikut waktu makan, setiap satu boleh dibatalkan.
class TodayMealsCard extends ConsumerWidget {
  const TodayMealsCard({super.key, required this.logs});

  final List<Map<String, dynamic>> logs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final total = caloriesBySlot(logs);
    return FitSectionCard(
      title: l.t('fitTodayLogs'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final slot in kMealSlots.where(total.containsKey)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(mealSlotLabel(l, slot),
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: mm.onCardMuted)),
                  ),
                  const SizedBox(width: 8),
                  Text('${coachNumber(total[slot]!)} kcal',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: mm.onCard)),
                ],
              ),
            ),
            for (final log in logs.where((x) => mealSlotOf(x) == slot))
              Row(
                children: [
                  Expanded(
                    child: Text(
                      loggedFoodName(l, log),
                      style: TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: mm.onCard),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${log['caloriesEstimate'] ?? 0} kcal',
                    style: TextStyle(fontSize: 12.5, color: mm.onCardMuted),
                  ),
                  IconButton(
                    tooltip: l.t('fitRemoveLog'),
                    onPressed: () {
                      ref.read(fitServiceProvider).removeMeal(log);
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l.t('fitLogRemoved'))));
                    },
                    icon: Icon(Icons.delete_outline,
                        size: 20, color: mm.iconMuted),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
