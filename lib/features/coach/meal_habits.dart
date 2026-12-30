import 'dart:math';

import 'dish_advisor.dart';
import 'foods.dart';

/// Waktu makan ikut turutan hari.
const kMealSlots = ['breakfast', 'lunch', 'tea', 'dinner', 'supper'];

/// Waktu makan satu rekod. Rekod imbasan menyimpan "snack" untuk petang.
String mealSlotOf(Map<String, dynamic> log) {
  final s = log['mealTime'];
  return s == 'snack'
      ? 'tea'
      : kMealSlots.contains(s)
          ? s as String
          : 'lunch';
}

int _n(Object? v) => (v as num?)?.round() ?? 0;

/// Makanan dalam satu rekod, bersama bahagiannya. Makanan yang diisi sendiri
/// atau diimbas menjadi [Food] sementara supaya boleh direkod semula.
List<Portion> portionsOf(Map<String, dynamic> log) {
  final items = log['items'];
  if (items is List && items.isNotEmpty) {
    return [
      for (final i in items)
        if (i is Map)
          if (_portion(i) case final p?) p
    ];
  }
  final name = (log['menuName'] as String? ?? '').trim();
  if (name.isEmpty) return const [];
  final known = foodByName(name);
  return [
    Portion(known ??
        ownFood(
          name,
          calories: _n(log['caloriesEstimate']),
          protein: _n(log['proteinEstimate']),
          carbs: _n(log['carbsEstimate']),
          fat: _n(log['fatEstimate']),
          drink: log['isDrink'] == true,
        ))
  ];
}

Portion? _portion(Map<dynamic, dynamic> i) {
  final amount = (i['n'] as num?)?.toDouble() ?? 1;
  if (amount <= 0) return null;
  final known = foodById(i['id'] as String?);
  if (known != null) return Portion(known, amount);
  final name = '${i['name'] ?? ''}'.trim();
  if (name.isEmpty) return null;
  int one(String k) => (_n(i[k]) / amount).round();
  return Portion(
      ownFood(name,
          calories: one('kcal'),
          protein: one('p'),
          carbs: one('c'),
          fat: one('f'),
          drink: i['drink'] == true),
      amount);
}

/// Makanan pengguna sendiri, bukan daripada senarai kami.
Food ownFood(String name,
        {required int calories,
        int protein = 0,
        int carbs = 0,
        int fat = 0,
        bool drink = false}) =>
    Food(
        'own:$name',
        drink ? FoodGroup.drink : FoodGroup.meal,
        [name, name, name, name],
        1,
        FoodUnit.serving,
        0,
        calories,
        protein,
        carbs,
        fat);

/// Makanan yang selalu dimakan, dengan bahagian yang biasa diambil.
class FoodHabit {
  const FoodHabit(this.food, this.times, this.amount);

  final Food food;
  final int times;
  final double amount;
}

/// Kiraan daripada rekod dua minggu terakhir, paling kerap dahulu.
List<FoodHabit> foodHabits(List<Map<String, dynamic>> logs) {
  final seen = <String, (Food, List<double>)>{};
  for (final log in logs) {
    for (final p in portionsOf(log)) {
      if (p.food.calories <= 0 && !p.food.isDrink) continue;
      (seen[p.food.id] ??= (p.food, [])).$2.add(p.amount);
    }
  }
  final out = [
    for (final (food, amounts) in seen.values)
      FoodHabit(food, amounts.length, _usual(amounts))
  ];
  out.sort((a, b) => b.times != a.times
      ? b.times - a.times
      : a.food.canonicalName.compareTo(b.food.canonicalName));
  return out;
}

double _usual(List<double> values) {
  final n = <double, int>{};
  for (final v in values) {
    n[v] = (n[v] ?? 0) + 1;
  }
  return (n.entries.toList()..sort((a, b) => b.value - a.value)).first.key;
}

/// Pertukaran kecil daripada tabiat sebenar, bukan nasihat umum.
class SwapIdea {
  const SwapIdea(this.from, this.to, this.times, this.saves);

  final Food from, to;

  /// Berapa kali dalam 14 hari.
  final int times;

  /// kcal setiap kali.
  final int saves;

  int get perWeek => (saves * times / 2).round();
}

List<SwapIdea> swapIdeas(List<FoodHabit> habits, FoodLimits limits,
    {int limit = 2}) {
  final out = [
    for (final h in habits)
      if (h.times >= 3)
        if (swapFor(h.food, limits) case final to?)
          SwapIdea(h.food, to, h.times,
              ((h.food.calories - to.calories) * h.amount).round())
  ]..sort((a, b) => b.perWeek - a.perWeek);
  return out.where((s) => s.perWeek >= 100).take(limit).toList();
}

/// Minuman ringan tanpa bahan alahan biasa.
const _plainDrinks = {'kopi_kosong', 'air_kelapa', 'bergas_tanpa_gula'};

/// Pilihan yang lebih ringan, atau null jika tiada atau jika kami tidak pasti
/// ia sesuai dengan pantang pengguna.
Food? swapFor(Food food, FoodLimits limits) {
  final to = foodById(food.swap);
  if (to == null) return null;
  final free = limits.allergies.isEmpty &&
      limits.diets.isEmpty &&
      limits.dislikes.isEmpty &&
      limits.avoidedCuisines.isEmpty;
  if (free || _plainDrinks.contains(to.id)) return to;
  final dish = to.dish;
  return dish != null && limits.allows(dish) ? to : null;
}

/// Kalori setiap waktu makan hari ini.
Map<String, int> caloriesBySlot(List<Map<String, dynamic>> logs) {
  final out = <String, int>{};
  for (final log in logs) {
    final s = mealSlotOf(log);
    out[s] = (out[s] ?? 0) + _n(log['caloriesEstimate']);
  }
  return out;
}

/// Berapa patut dimakan pada waktu makan utama seterusnya; null jika hari ini
/// sudah selesai atau sasaran sudah cukup.
({String slot, int calories, int protein})? nextMeal({
  required DateTime now,
  required List<Map<String, dynamic>> logs,
  required int caloriesTarget,
  required int caloriesEaten,
  required int proteinTarget,
  required int proteinEaten,
}) {
  final eaten = {
    for (final log in logs)
      if (log['isDrink'] != true) mealSlotOf(log)
  };
  final from = switch (now.hour) {
    < 5 || >= 22 => 3,
    < 11 => 0,
    < 15 => 1,
    _ => 2,
  };
  const main = ['breakfast', 'lunch', 'dinner'];
  for (var i = from; i < main.length; i++) {
    final slot = main[i];
    if (eaten.contains(slot)) continue;
    final left = caloriesTarget - caloriesEaten;
    if (left < caloriesTarget * 0.08) return null;
    final protein = proteinTarget - proteinEaten;
    // Satu hidangan tidak menampung sehari suntuk: selebihnya untuk snek.
    return (
      slot: slot,
      calories: (idealMealCalories(slot,
                      target: caloriesTarget, eaten: caloriesEaten) /
                  10)
              .round() *
          10,
      protein: protein <= 0
          ? 0
          : (min(slotShareOfLeft(slot) * protein, proteinTarget * 0.45) / 5)
                  .round() *
              5,
    );
  }
  return null;
}
