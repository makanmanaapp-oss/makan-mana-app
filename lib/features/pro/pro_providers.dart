import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/meal.dart';
import '../fit/fit_models.dart';
import '../fit/fit_providers.dart';
import '../fit/fit_service.dart';
import '../wallet/wallet_models.dart';
import '../wallet/wallet_providers.dart';
import '../wallet/wallet_service.dart';
import 'food_coach.dart';

/// Dua minggu rekod makan. [partial]: sebahagian sumber gagal dibaca.
class FoodHistory {
  const FoodHistory({
    required this.now,
    required this.before,
    this.partial = false,
  });

  final FoodWeek now, before;
  final bool partial;
}

/// Rekod makan pengguna daripada data mereka sendiri: cadangan yang diterima,
/// log makanan dan Meal Wallet. Tiada panggilan pelayan.
final foodHistoryProvider =
    FutureProvider.autoDispose<FoodHistory>((ref) async {
  final uid = ref.watch(currentUidProvider);
  final today = ref.watch(fitDayProvider);
  FoodHistory build(List<FoodMoment> moments, {bool partial = false}) {
    final (:now, :before) = splitFoodWeeks(moments, today);
    return FoodHistory(now: now, before: before, partial: partial);
  }

  if (!ref.watch(firebaseReadyProvider) || uid.isEmpty) {
    final meals = await ref.watch(mealRepositoryProvider).watchMeals('').first;
    return build(mergeFoodMoments(meals: meals));
  }
  final db = FirebaseFirestore.instance;
  final days = [
    for (var i = 0; i < 14; i++)
      DateTime(today.year, today.month, today.day - i)
  ];
  var failed = 0;
  Future<T> read<T>(T empty, Future<T> Function() load) async {
    try {
      return await load();
    } catch (e) {
      debugPrint('MakanMana Coach: satu sumber gagal: $e');
      failed++;
      return empty;
    }
  }

  // Setiap sumber berdiri sendiri: satu yang gagal tidak menutup yang lain.
  final (meals, logs, expenses, removed) = await (
    read(
        const <Meal>[],
        () async => [
              for (final d in (await db
                      .collection('users')
                      .doc(uid)
                      .collection('meals')
                      .orderBy('mealTime', descending: true)
                      .limit(80)
                      .get())
                  .docs)
                Meal.fromMap(d.data(), id: d.id)
            ]),
    read(
        const <Map<String, dynamic>>[],
        () async => [
              for (final d in (await db
                      .collection('meal_logs')
                      .where('userId', isEqualTo: uid)
                      .where('date',
                          whereIn: [for (final d in days) FitService.dateKey(d)])
                      .get())
                  .docs)
                {...d.data(), 'id': d.id}
            ]),
    read(
        const <MealExpense>[],
        () async => [
              for (final d in (await db
                      .collection('meal_expenses')
                      .where('userId', isEqualTo: uid)
                      .where('monthKey', whereIn: {
                        WalletService.monthKey(days.first),
                        WalletService.monthKey(days.last),
                      }.toList())
                      .get())
                  .docs)
                MealExpense.fromDoc(d.id, d.data())
            ]),
    read(
        const <String>{},
        () async => {
              for (final (_, m)
                  in await ref.read(fitServiceProvider).readDays(days))
                ...m.removedLogs
            }),
  ).wait;
  if (failed == 4) throw StateError('rekod makan tidak dapat dibaca');
  return build(
    mergeFoodMoments(
        meals: meals, logs: logs, expenses: expenses, removedLogs: removed),
    partial: failed > 0,
  );
});

/// Bajet mingguan yang pengguna TETAPKAN; null jika masih nilai lalai.
final ownWeeklyBudgetProvider = Provider.autoDispose<double?>((ref) {
  final b = ref.watch(budgetProfileProvider).valueOrNull;
  return b != null && b.isSet ? b.weeklyBudget : null;
});

/// Sasaran kalori untuk menilai seminggu makan. Tiada untuk orang yang tidak
/// patut dinilai begitu (bawah 18, mengandung, kurus, penyakit tertentu).
final weekCaloriesTargetProvider = Provider.autoDispose<int?>((ref) {
  final p = ref.watch(fitProfileProvider).valueOrNull;
  return p == null || !canLearnTarget(p)
      ? null
      : NutritionTargets.fromProfile(p).calories;
});
