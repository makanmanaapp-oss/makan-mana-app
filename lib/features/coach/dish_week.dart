import 'dart:math';

import '../fit/fit_service.dart';
import 'dish_advisor.dart';
import 'dishes.dart';
import 'sport_fuel.dart';

/// Waktu makan yang dirancang dan jam ia tamat; selaras dengan TimeSlotUtils.
/// Minum petang hanya diisi apabila tiga hidangan utama belum mencukupi.
const kPlanSlots = {'breakfast': 11, 'lunch': 15, 'tea': 18, 'dinner': 22};

/// Hidangan yang sudah dipilih: tarikh (yyyyMMdd) -> waktu makan -> ID.
typedef PlanPins = Map<String, Map<String, String>>;

/// Hidangan seminggu bermula hari ini, satu peta waktu makan bagi setiap hari.
///
/// Pilihan lama ([pinned]) dikekalkan supaya pelan esok tidak berubah setiap
/// kali skrin dibuka, kecuali hidangan itu ditolak ([rejected]) atau tidak lagi
/// dibenarkan oleh pantang pengguna. Selebihnya dipilih ikut baki kalori hari
/// itu, dan hidangan dua hari sebelumnya dielakkan.
List<Map<String, Dish>> planDishWeek({
  required DateTime now,
  required FoodLimits limits,
  int days = 7,
  int seed = 0,
  PlanPins pinned = const {},
  Map<String, Set<String>> rejected = const {},
  Set<String> doneToday = const {},
  int eatenToday = 0,
  int proteinToday = 0,
  int? caloriesTarget,
  int? proteinTarget,
  int? budgetMax,
  bool lighter = false,
  List<CoachShop> nearby = const [],
  Training? Function(DateTime day, String slot)? trainingAt,
}) {
  final out = <Map<String, Dish>>[];
  for (var i = 0; i < days; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    final key = FitService.dateKey(day);
    final random = Random(seed + int.parse(key));
    final chosen = <String, Dish>{};
    var calories = i == 0 ? eatenToday : 0;
    var protein = i == 0 ? proteinToday : 0;
    bool open(String slot) =>
        i > 0 || (now.hour < kPlanSlots[slot]! && !doneToday.contains(slot));
    Set<String> recent() => {
          for (final d in out.skip(max(0, i - 2))) ...d.values.map((x) => x.id),
          ...chosen.values.map((x) => x.id),
        };
    for (final slot in const ['breakfast', 'lunch', 'dinner']) {
      if (!open(slot)) continue;
      final end = kPlanSlots[slot]!;
      final no = rejected['$key|$slot'] ?? const {};
      var dish = dishById(pinned[key]?[slot]);
      if (dish == null || no.contains(dish.id) || !limits.allows(dish)) {
        final used = recent();
        final ranked = adviseDishes(
          now: DateTime(day.year, day.month, day.day, end - 3),
          limits: limits,
          caloriesTarget: caloriesTarget,
          caloriesEaten: calories,
          proteinTarget: proteinTarget,
          proteinEaten: protein,
          budgetMax: budgetMax,
          lighter: lighter,
          avoidRecent: true,
          recentDishIds: used,
          nearby: nearby,
          training: trainingAt?.call(day, slot),
          limit: kDishes.length,
        ).picks;
        // Pelan sehari mesti cukup, jadi hidangan yang terlalu kecil turut
        // ditolak ke bawah; nasihat "sekarang" lebih longgar tentang itu.
        final ideal = idealMealCalories(slot,
            target: caloriesTarget ?? 2000, eaten: calories);
        double worth(DishPick p) =>
            p.score - 100 * max(0, (ideal - p.dish.calories) / ideal);
        final fresh = [
          for (final p in ranked)
            if (!no.contains(p.dish.id) && !used.contains(p.dish.id))
              (worth(p), p.dish)
        ]..sort((a, b) => b.$1.compareTo(a.$1));
        if (fresh.isNotEmpty) {
          // Antara yang hampir sama baik sahaja, supaya minggu tidak seragam.
          final good =
              fresh.where((p) => p.$1 >= fresh.first.$1 - 10).take(3).toList();
          dish = good[random.nextInt(good.length)].$2;
        } else {
          // Pantang yang ketat: ulang hidangan lebih baik daripada kosong.
          dish = ranked.firstOrNull?.dish;
        }
      }
      if (dish == null) continue;
      chosen[slot] = dish;
      calories += dish.calories;
      protein += dish.protein;
    }
    final rest = (caloriesTarget ?? 2000) - calories;
    if (open('tea') && rest >= 150) {
      final no = rejected['$key|tea'] ?? const {};
      final saved = dishById(pinned[key]?['tea']);
      bool fits(Dish d) =>
          !no.contains(d.id) && limits.allows(d) && d.calories <= rest + 60;
      if (saved != null && fits(saved)) {
        chosen['tea'] = saved;
      } else {
        final used = recent();
        final snacks = [
          for (final d in kDishes)
            if (d.slots.contains('tea') && fits(d) && !used.contains(d.id)) d
        ]..sort((a, b) => b.calories != a.calories
            ? b.calories - a.calories
            : a.id.compareTo(b.id));
        if (snacks.isNotEmpty) {
          chosen['tea'] = snacks[random.nextInt(min(3, snacks.length))];
        }
      }
    }
    out.add({
      for (final slot in kPlanSlots.keys)
        if (chosen[slot] case final d?) slot: d
    });
  }
  return out;
}

/// Pilihan untuk disimpan, tanpa hari yang sudah lepas.
PlanPins pinsOf(List<Map<String, Dish>> week, DateTime now) => {
      for (final (i, d) in week.indexed)
        FitService.dateKey(DateTime(now.year, now.month, now.day + i)): {
          for (final e in d.entries) e.key: e.value.id
        }
    };
