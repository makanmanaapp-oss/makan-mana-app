import '../../models/meal.dart';
import '../coach/coach_text.dart';
import '../coach/dishes.dart';
import '../coach/meal_habits.dart';
import '../fit/workout_engine.dart' show dayFromKey, daysBetween;
import '../wallet/wallet_models.dart';

/// Satu waktu makan, digabung daripada semua sumber. Nasi yang dipilih dari
/// cadangan, dilog dalam Fit dan dibayar dalam Wallet ialah SATU hidangan.
class FoodMoment {
  FoodMoment(this.day, this.slot);

  final DateTime day;
  final String slot;
  String placeId = '', placeName = '', cuisine = '';
  final foods = <String>{};

  /// Kalori setiap makanan dan minuman dalam waktu makan ini.
  final kcalOf = <String, int>{};
  int calories = 0;
  double spend = 0;
  int sweetDrinks = 0;

  /// null = tiada maklumat untuk menilai.
  bool? balanced;
  int? rating;

  /// Minuman atau belanja minuman sahaja bukan hidangan.
  bool isMeal = false;
}

const _slots = {'breakfast', 'lunch', 'tea', 'dinner', 'supper'};
String _slot(String? s) =>
    s == 'snack' ? 'tea' : (_slots.contains(s) ? s! : 'lunch');

/// Gabung cadangan yang diterima, log makanan dan belanja mengikut hari dan
/// waktu makan. [removedLogs]: log yang telah dibatalkan pengguna.
List<FoodMoment> mergeFoodMoments({
  List<Meal> meals = const [],
  List<Map<String, dynamic>> logs = const [],
  List<MealExpense> expenses = const [],
  Set<String> removedLogs = const {},
}) {
  final all = <String, FoodMoment>{};
  FoodMoment at(DateTime d, String? slot) {
    final day = DateTime(d.year, d.month, d.day);
    final s = _slot(slot);
    return all.putIfAbsent('$day $s', () => FoodMoment(day, s));
  }

  void place(FoodMoment m, String? id, String? name) {
    if (m.placeName.isEmpty && (name ?? '').isNotEmpty) {
      m.placeName = name!;
      m.placeId = id ?? '';
    }
  }

  for (final x in meals) {
    final m = at(x.mealTime, x.timeSlot)..isMeal = true;
    place(m, x.placeId, x.placeNameSnapshot);
    if (m.cuisine.isEmpty) m.cuisine = x.cuisine;
    m.rating ??= x.satisfactionRating;
  }
  for (final x in logs) {
    final day = dayFromKey(x['date'] as String?);
    if (day == null || removedLogs.contains(x['id'])) continue;
    final m = at(day, x['mealTime'] as String?);
    m.calories += (x['caloriesEstimate'] as num?)?.round() ?? 0;
    final parts = portionsOf(x);
    for (final p in parts) {
      final name = p.food.canonicalName;
      // Rekod tanpa pecahan (imbasan, isi sendiri) ada kalorinya sendiri.
      final kcal = x['items'] is List
          ? p.calories
          : (x['caloriesEstimate'] as num?)?.round() ?? 0;
      m.kcalOf[name] = (m.kcalOf[name] ?? 0) + kcal;
    }
    if (x['sugaryDrink'] == true) m.sweetDrinks++;
    if (x['isDrink'] == true) continue;
    m.isMeal = true;
    m.foods.addAll([for (final p in parts) p.food.canonicalName]);
    place(m, x['placeId'] as String?, x['placeNameSnapshot'] as String?);
    if (x['isHealthy'] is bool) {
      m.balanced = (m.balanced ?? true) && x['isHealthy'] == true;
    }
  }
  for (final x in expenses) {
    final day = dayFromKey(x.dateKey);
    if (day == null) continue;
    final m = at(day, x.mealType);
    m.spend += x.totalSpend;
    m.rating ??= x.satisfactionRating;
    place(m, x.placeId, x.placeNameSnapshot);
    final types = {for (final i in x.items) i.itemType};
    if (!types.contains('drink') ||
        types.any(const {'food', 'dessert', 'add_on'}.contains)) {
      m.isMeal = true;
    }
  }
  return all.values.toList()..sort((a, b) => b.day.compareTo(a.day));
}

/// Nombor tujuh hari. Semua dikira daripada rekod; tiada anggaran.
class FoodWeek {
  FoodWeek(Iterable<FoodMoment> moments) : moments = moments.toList();

  final List<FoodMoment> moments;

  late final meals = [for (final m in moments) if (m.isMeal) m];
  int get mealCount => meals.length;
  late final int days = {for (final m in meals) m.day}.length;

  late final double spend = moments.fold(0.0, (s, m) => s + m.spend);
  late final int paid = moments.where((m) => m.spend > 0).length;
  double get spendEach => paid == 0 ? 0 : spend / paid;

  late final int judged = meals.where((m) => m.balanced != null).length;
  late final int balanced = meals.where((m) => m.balanced == true).length;
  late final int sweetDrinks = moments.fold(0, (s, m) => s + m.sweetDrinks);
  late final int late_ = meals.where((m) => m.slot == 'supper').length;

  /// Jumlah kalori hari itu; 0 = tiada kalori direkod.
  int caloriesOn(DateTime day) => moments
      .where((m) => daysBetween(m.day, day) == 0)
      .fold(0, (s, m) => s + m.calories);

  /// Hari yang sekurang-kurangnya dua hidangannya ada kalori. Hari yang
  /// separuh direkod akan menjadikan purata terlalu rendah.
  late final List<DateTime> fullDays = [
    for (final day in {for (final m in meals) m.day})
      if (meals.where((m) => m.day == day && m.calories > 0).length >= 2) day
  ];
  int get averageCalories => fullDays.isEmpty
      ? 0
      : (fullDays.fold(0, (s, d) => s + caloriesOn(d)) / fullDays.length)
          .round();

  /// Makanan yang menyumbang kalori paling banyak.
  late final List<MapEntry<String, int>> topCalories = () {
    final sum = <String, int>{};
    for (final m in moments) {
      m.kcalOf.forEach((k, v) => sum[k] = (sum[k] ?? 0) + v);
    }
    return sum.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
  }();

  /// Berapa jenis makanan atau tempat yang berlainan.
  late final int variety = {
    for (final m in meals)
      if (m.foods.isNotEmpty) ...m.foods else if (m.placeName.isNotEmpty) m.placeName
  }.length;

  double? get rating {
    final r = [for (final m in meals) if (m.rating != null) m.rating!];
    return r.isEmpty ? null : r.fold(0, (a, b) => a + b) / r.length;
  }

  static List<MapEntry<String, int>> _top(Iterable<String> values) {
    final n = <String, int>{};
    for (final v in values) {
      if (v.trim().isNotEmpty) n[v] = (n[v] ?? 0) + 1;
    }
    return n.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  late final cuisines = _top(meals.map((m) => m.cuisine));
  late final places = _top(meals.map((m) => m.placeName));

  String placeIdOf(String name) => meals
      .firstWhere((m) => m.placeName == name && m.placeId.isNotEmpty,
          orElse: () => FoodMoment(DateTime(0), 'lunch'))
      .placeId;

  /// Hidangan dalam senarai kami yang sudah dimakan.
  late final Set<String> dishIds = {
    for (final m in meals)
      for (final f in m.foods)
        if (dishByName(f) case final d?) d.id
  };
}

/// Tujuh hari terakhir (termasuk hari ini) dan tujuh hari sebelumnya.
({FoodWeek now, FoodWeek before}) splitFoodWeeks(
    List<FoodMoment> moments, DateTime today) {
  final now = <FoodMoment>[], before = <FoodMoment>[];
  for (final m in moments) {
    final ago = daysBetween(m.day, today);
    if (ago >= 0 && ago < 7) now.add(m);
    if (ago >= 7 && ago < 14) before.add(m);
  }
  return (now: FoodWeek(now), before: FoodWeek(before));
}

enum CoachAction { logMeal, addSpend, cheaper, lighter, variety }

class FoodInsight {
  const FoodInsight(this.text, {this.action, this.good = false});
  final CoachText text;
  final CoachAction? action;
  final bool good;
}

String money(double v) =>
    v == v.roundToDouble() ? coachNumber(v) : v.toStringAsFixed(2);

/// Pemerhatian yang disusun ikut kepentingan, paling banyak empat.
List<FoodInsight> foodInsights({
  required FoodWeek now,
  required FoodWeek before,
  double? weeklyBudget,
  int? caloriesTarget,
}) {
  if (now.mealCount < 3) {
    return [
      FoodInsight(CoachText('cfNeedData', {'n': now.mealCount}),
          action: CoachAction.logMeal),
    ];
  }
  final out = <FoodInsight>[];

  if (now.paid > 0) {
    if (weeklyBudget != null && weeklyBudget > 0 && now.spend > weeklyBudget) {
      out.add(FoodInsight(
          CoachText('cfSpendOver',
              {'a': money(now.spend), 'b': money(weeklyBudget)}),
          action: CoachAction.cheaper));
    } else if (before.paid >= 3 &&
        now.paid >= 3 &&
        now.spend > before.spend * 1.25 &&
        now.spend - before.spend >= 15) {
      out.add(FoodInsight(
          CoachText('cfSpendUp',
              {'a': money(now.spend), 'b': money(before.spend)}),
          action: CoachAction.cheaper));
    } else if (weeklyBudget != null && weeklyBudget > 0) {
      out.add(FoodInsight(
          CoachText('cfSpendOk',
              {'a': money(now.spend), 'b': money(weeklyBudget)}),
          good: true));
    }
  }
  if (caloriesTarget != null && now.fullDays.length >= 4) {
    final ratio = now.averageCalories / caloriesTarget;
    final args = {
      'a': coachNumber(now.averageCalories),
      if (ratio > 1.1) 'd': now.fullDays.length,
      'b': coachNumber(caloriesTarget),
    };
    if (ratio > 1.1) {
      out.add(FoodInsight(CoachText('cfKcalOver', args),
          action: CoachAction.lighter));
    } else if (ratio < 0.7) {
      out.add(FoodInsight(CoachText('cfKcalLow', args),
          action: CoachAction.logMeal));
    } else if (ratio >= 0.9) {
      out.add(FoodInsight(CoachText('cfKcalGood', args), good: true));
    }
  }
  if (now.sweetDrinks >= 4) {
    out.add(FoodInsight(CoachText('cfSweet', {'n': now.sweetDrinks})));
  }
  if (now.judged >= 3) {
    final args = {'a': now.balanced, 'b': now.judged};
    if (now.balanced < now.judged * 0.4) {
      out.add(FoodInsight(CoachText('cfHeavy', args),
          action: CoachAction.lighter));
    } else if (now.balanced >= now.judged * 0.7) {
      out.add(FoodInsight(CoachText('cfBalanced', args), good: true));
    }
  }
  if (now.late_ >= 3) {
    out.add(FoodInsight(CoachText('cfLate', {'n': now.late_})));
  }
  if (now.places.isNotEmpty && now.places.first.value >= 3) {
    final p = now.places.first;
    out.add(FoodInsight(CoachText('cfRepeat', {'name': p.key, 'n': p.value}),
        action: CoachAction.variety));
  }
  if (now.paid == 0) {
    out.add(const FoodInsight(CoachText('cfNoSpend'),
        action: CoachAction.addSpend));
  }
  // Perkara yang perlu dibuat dahulu, pujian kemudian.
  final ordered = [
    ...out.where((i) => !i.good),
    ...out.where((i) => i.good),
  ];
  if (ordered.isEmpty) {
    ordered.add(FoodInsight(
        CoachText('cfSteady', {'a': now.mealCount, 'b': now.days}),
        good: true));
  }
  return ordered.take(4).toList();
}

/// Soalan yang boleh ditanya kepada jurulatih.
enum CoachAsk { now, cheaper, lighter, protein, variety }

/// Jawapan daripada nombor pengguna sendiri; null jika nombornya tiada.
CoachText? answerAsk(CoachAsk ask, FoodWeek week, {int? proteinLeft}) =>
    switch (ask) {
      CoachAsk.now => null,
      CoachAsk.cheaper => week.paid == 0
          ? null
          : CoachText('cfAnsCheap', {'n': money(week.spendEach)}),
      CoachAsk.lighter => week.judged == 0
          ? null
          : CoachText('cfAnsLight', {'a': week.balanced, 'b': week.judged}),
      CoachAsk.protein => proteinLeft == null
          ? null
          : proteinLeft <= 0
              ? const CoachText('cfAnsProteinDone')
              : CoachText('cfAnsProtein', {'n': proteinLeft}),
      CoachAsk.variety => week.mealCount == 0
          ? null
          : CoachText('cfAnsVariety', {'a': week.variety, 'b': week.mealCount}),
    };
