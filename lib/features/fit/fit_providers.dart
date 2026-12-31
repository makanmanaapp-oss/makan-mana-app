import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/entitlement/entitlement.dart';
import '../../core/entitlement/plan_tier.dart';
import '../../core/providers.dart';
import '../coach/coach_providers.dart';
import '../coach/dish_advisor.dart';
import '../coach/meal_habits.dart';
import '../coach/sport_fuel.dart';
import 'energy_trend.dart';
import 'fit_models.dart';
import 'fit_profile_validation.dart';
import 'fit_service.dart';
import 'workout_engine.dart';

/// Tahap akses Fit Coach ikut pelan (paparan sahaja; kunci sebenar server).
enum FitAccess { locked, preview, full }

/// Prompt 12: guna Entitlement berpusat (Prompt 10) — Pro=penuh,
/// Plus=preview, Free=locked. Pelan hilang/tak sah -> locked (free).
final fitAccessProvider = Provider<FitAccess>((ref) {
  final ent = ref.watch(entitlementProvider);
  if (ent.isPro) return FitAccess.full;
  if (ent.isPlusOrAbove) return FitAccess.preview;
  return FitAccess.locked;
});

/// Args paywall untuk ciri Fit (requiredPlan: Pro).
PaywallArgs fitPaywallArgs(String featureId, String sourceScreen) => PaywallArgs(
      featureId: featureId,
      requiredPlan: PlanTier.pro,
      sourceScreen: sourceScreen,
    );

final fitServiceProvider = Provider<FitService>((ref) {
  return FitService(
    firebaseReady: ref.watch(firebaseReadyProvider),
    uid: ref.watch(authRepositoryProvider).currentUser?.uid ?? '',
    plan: ref.watch(userPlanProvider).valueOrNull ?? 'free',
    languageCode: ref.watch(languageProvider).languageCode,
    events: ref.watch(eventRepositoryProvider),
  );
});

/// Profil kecergasan: fitness_profiles/{uid}. null = belum onboarding.
final fitProfileProvider = StreamProvider<FitnessProfile?>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(null);
  }
  return FirebaseFirestore.instance
      .collection('fitness_profiles')
      .doc(uid)
      .snapshots()
      .map((snap) => FitnessProfile.fromMap(snap.data()));
});

/// Tarikh hari ini. Bertukar sendiri pada tengah malam, supaya app yang
/// dibiarkan terbuka tidak terus menulis dan membaca hari semalam.
final fitDayProvider = Provider<DateTime>((ref) {
  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day);
  final timer = Timer(
      DateTime(day.year, day.month, day.day + 1)
              .difference(now) +
          const Duration(seconds: 1),
      ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return day;
});

/// Pemasa telefon berhenti semasa app tidur: semak semula apabila dibuka.
void refreshFitDay(WidgetRef ref) {
  final now = DateTime.now();
  if (ref.read(fitDayProvider) != DateTime(now.year, now.month, now.day)) {
    ref.invalidate(fitDayProvider);
  }
}

/// Metrik hari ini (live).
final todayMetricsProvider = StreamProvider<DailyMetrics>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(const DailyMetrics());
  }
  final key = FitService.dateKey(ref.watch(fitDayProvider));
  return FirebaseFirestore.instance
      .collection('fitness_metrics')
      .doc('${uid}_$key')
      .snapshots()
      .map((snap) => DailyMetrics.fromMap(snap.data()));
});

/// Latihan hari ini untuk disesuaikan dengan makanan.
final todayTrainingProvider = Provider<Training?>((ref) {
  final plan = ref.watch(todayPlanProvider);
  if (plan == null) return null;
  return trainingOf(
    ref.watch(fitProfileProvider).valueOrNull?.selectedSportMood ?? plan.moodId,
    todayFuelTime(
      resting: plan.isRestDay,
      done:
          ref.watch(todayMetricsProvider).valueOrNull?.workoutCompleted ?? false,
    ),
  );
});

/// Latihan bagi setiap waktu makan dalam pelan mingguan: tengah hari sebelum
/// latihan petang, makan malam selepasnya, dan hari lain hari rehat.
final trainingAtProvider =
    Provider<Training? Function(DateTime day, String slot)?>((ref) {
  final profile = ref.watch(fitProfileProvider).valueOrNull;
  if (profile == null) return null;
  final days = trainingWeekdays(profile);
  return (day, slot) => trainingOf(
        profile.selectedSportMood,
        !days.contains(day.weekday)
            ? FuelTime.rest
            : slot == 'dinner'
                ? FuelTime.after
                : FuelTime.before,
      );
});

/// Sasaran nutrisi dikira dari profil.
final nutritionTargetsProvider = Provider<NutritionTargets?>((ref) {
  // BUGFIX Sport Mode auto-exit: .value melempar semula AsyncError strim
  // profil semasa build (ranap pratonton Monitor/Today -> kelihatan seperti
  // skrin keluar sendiri). Ralat strim dilayan sebagai "belum ada profil".
  final profile = ref.watch(fitProfileProvider).valueOrNull;
  if (profile == null) return null;
  return NutritionTargets.fromProfile(profile,
      trainingDay: ref.watch(todayPlanProvider)?.isRestDay != true);
});

/// Hari di mana pengguna memilih untuk berlatih walaupun hari rehat.
final trainAnywayProvider = StateProvider<DateTime?>((ref) => null);

/// Pelan latihan hari ini: mood, badan, alat, masa dan sesi lepas.
final todayPlanProvider = Provider<DailyPlan?>((ref) {
  // valueOrNull: kelas pepijat sama seperti nutritionTargetsProvider.
  final profile = ref.watch(fitProfileProvider).valueOrNull;
  if (profile == null) return null;
  final day = ref.watch(fitDayProvider);
  return ref.watch(fitServiceProvider).generateDailyPlan(
        profile,
        day: day,
        trainAnyway: ref.watch(trainAnywayProvider) == day,
        history: [
          for (final w
              in ref.watch(recentWorkoutsProvider).valueOrNull ?? const [])
            if (WorkoutRecord.fromMap(w) case final record?) record
        ],
      );
});

/// Skor Fit hari ini.
final dailyFitScoreProvider = Provider<int?>((ref) {
  // valueOrNull: kelas pepijat sama seperti nutritionTargetsProvider.
  final profile = ref.watch(fitProfileProvider).valueOrNull;
  final targets = ref.watch(nutritionTargetsProvider);
  if (profile == null || targets == null) return null;
  final metrics = ref.watch(todayMetricsProvider).valueOrNull ?? const DailyMetrics();
  return metrics.fitScore(targets, profile.stepTarget,
      restDay: ref.watch(todayPlanProvider)?.isRestDay == true);
});

/// Pantang makanan pengguna: Profil Makanan bersama profil Fit.
final fitFoodLimitsProvider = Provider<FoodLimits>((ref) {
  final fit = ref.watch(fitProfileProvider).valueOrNull;
  final base = ref.watch(foodLimitsProvider);
  if (fit == null) return base;
  return FoodLimits(
    allergies: {...base.allergies, ...FoodLimits.clean(fit.allergies)},
    dislikes: {...base.dislikes, ...FoodLimits.clean(fit.foodDislikes)},
    diets: base.diets,
    avoidedCuisines: base.avoidedCuisines,
  );
});

/// Metrik minggu semasa, Isnin hingga hari ini.
final weeklyMetricsProvider =
    FutureProvider.autoDispose<List<(DateTime, DailyMetrics)>>((ref) async {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  final day = ref.watch(fitDayProvider);
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) return const [];
  return ref.watch(fitServiceProvider).readDays([
    for (var i = 1; i <= day.weekday; i++)
      DateTime(day.year, day.month, day.day - day.weekday + i)
  ]);
});

/// Log makanan hari ini (live), tanpa yang dibatalkan. Equality sahaja,
/// tiada indeks komposit.
final todayMealLogsProvider =
    StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(const []);
  }
  final removed = ref.watch(todayMetricsProvider
      .select((m) => (m.valueOrNull?.removedLogs ?? const {}).join(',')));
  final gone = removed.split(',').toSet();
  return FirebaseFirestore.instance
      .collection('meal_logs')
      .where('userId', isEqualTo: uid)
      .where('date', isEqualTo: FitService.dateKey(ref.watch(fitDayProvider)))
      .snapshots()
      .map((snap) => [
            for (final d in snap.docs)
              if (!gone.contains(d.id)) {...d.data(), 'id': d.id}
          ]);
});

/// Metrik 28 hari SEBELUM hari ini. Dibaca sekali sehari; dibaca semula
/// apabila rekod semalam berubah.
final recentMetricsProvider =
    FutureProvider<List<(DateTime, DailyMetrics)>>((ref) async {
  final uid = ref.watch(currentUidProvider);
  final day = ref.watch(fitDayProvider);
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) return const [];
  return ref.watch(fitServiceProvider).readDays([
    for (var i = kTrendDays; i >= 1; i--)
      DateTime(day.year, day.month, day.day - i)
  ]);
});

/// Log makanan 14 hari terakhir termasuk hari ini (live), tanpa yang
/// dibatalkan. Sumber untuk "Kerap dimakan" dan cadangan tukar.
final recentMealLogsProvider =
    StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(const []);
  }
  final day = ref.watch(fitDayProvider);
  final today = ref.watch(todayMetricsProvider
      .select((m) => (m.valueOrNull?.removedLogs ?? const {}).join(',')));
  final gone = {
    ...today.split(','),
    for (final (_, m)
        in ref.watch(recentMetricsProvider).valueOrNull ??
            const <(DateTime, DailyMetrics)>[])
      ...m.removedLogs,
  };
  return FirebaseFirestore.instance
      .collection('meal_logs')
      .where('userId', isEqualTo: uid)
      .where('date', whereIn: [
        for (var i = 0; i < 14; i++)
          FitService.dateKey(DateTime(day.year, day.month, day.day - i))
      ])
      .snapshots()
      .map((snap) => [
            for (final d in snap.docs)
              if (!gone.contains(d.id)) {...d.data(), 'id': d.id}
          ]);
});

final foodHabitsProvider = Provider.autoDispose<List<FoodHabit>>((ref) =>
    foodHabits(ref.watch(recentMealLogsProvider).valueOrNull ?? const []));

/// Pertukaran yang lebih ringan. Kosong jika pengguna tidak patut mengurangkan
/// kalori: bawah 18, mengandung, kurus, sakit tertentu, atau menambah otot.
final swapIdeasProvider = Provider.autoDispose<List<SwapIdea>>((ref) =>
    ref.watch(wantsLighterProvider)
        ? swapIdeas(
            ref.watch(foodHabitsProvider), ref.watch(fitFoodLimitsProvider))
        : const []);

final wantsLighterProvider = Provider<bool>((ref) {
  final p = ref.watch(fitProfileProvider).valueOrNull;
  return p != null && canLearnTarget(p) && p.mainGoal != 'muscleGain';
});

/// Sasaran yang belajar daripada rekod; null jika tidak sesuai ditawarkan.
final energyTrendProvider = Provider.autoDispose<EnergyTrend?>((ref) {
  final p = ref.watch(fitProfileProvider).valueOrNull;
  final days = ref.watch(recentMetricsProvider).valueOrNull;
  final body = ref.watch(bodyEntriesProvider).valueOrNull;
  if (p == null || days == null || body == null || !canLearnTarget(p)) {
    return null;
  }
  return readEnergyTrend(
    profile: p,
    today: ref.watch(fitDayProvider),
    days: days,
    weights: [
      for (final e in body)
        if (dayFromKey(e['date'] as String?) case final d?)
          (d, (e['weightKg'] as num?)?.toDouble() ?? 0)
    ],
  );
});

/// Sesi workout terkini (perlukan indeks userId + createdAt DESC).
final recentWorkoutsProvider =
    StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(const []);
  }
  return FirebaseFirestore.instance
      .collection('workout_sessions')
      .where('userId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(30)
      .snapshots()
      .map((snap) => snap.docs.map((d) => d.data()).toList());
});

/// Sejarah ukuran badan untuk carta progres.
final bodyEntriesProvider =
    StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    return Stream.value(const []);
  }
  return FirebaseFirestore.instance
      .collection('body_measurements')
      .doc(uid)
      .collection('entries')
      .orderBy('date', descending: false)
      // limitToLast: 60 ukuran TERKINI. limit(60) berhenti pada 60 yang
      // pertama, jadi carta tidak lagi bergerak selepas itu.
      .limitToLast(60)
      .snapshots()
      .map((snap) => snap.docs.map((d) => d.data()).toList());
});

/// Streak latihan: hari berturut-turut dengan workout siap.
/// Hari ini belum siap tidak mematikan streak (kira dari semalam).
final trainingStreakProvider = Provider<int>((ref) {
  final workouts = ref.watch(recentWorkoutsProvider).valueOrNull ?? const [];
  final done = workouts
      .where((w) => w['status'] == 'completed')
      .map((w) => w['date'] as String? ?? '')
      .toSet();
  var day = ref.watch(fitDayProvider);
  DateTime before(DateTime d) => DateTime(d.year, d.month, d.day - 1);
  if (!done.contains(FitService.dateKey(day))) day = before(day);
  var streak = 0;
  while (done.contains(FitService.dateKey(day))) {
    streak++;
    day = before(day);
  }
  return streak;
});

/// Laporan mingguan Fit (jana + cache).
final fitWeeklyReportProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final profile = ref.watch(fitProfileProvider).valueOrNull;
  final targets = ref.watch(nutritionTargetsProvider);
  // Phase 2.16A: incomplete OR invalid stored profile -> honest state, never
  // sample values. Invalid legacy profiles (e.g. height=0) require correction
  // before dependent targets/report are generated (no silent rewrite).
  if (profile == null || targets == null || !isStoredProfileValid(profile)) {
    return {
      'state': 'profileIncomplete',
      'profileValid': false,
      'recommendations': const <String>[],
    };
  }
  return ref.watch(fitServiceProvider).buildWeeklyReport(profile, targets);
});
