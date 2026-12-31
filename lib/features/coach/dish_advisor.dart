import '../../core/utils/time_slot_utils.dart';
import '../../models/place_summary.dart';
import 'coach_text.dart';
import 'dishes.dart';
import 'sport_fuel.dart';

/// Alahan dalam profil -> bahan hidangan yang mesti dielakkan. ID lama juga
/// diterima. Alahan yang tiada di sini TIDAK boleh disemak daripada senarai
/// hidangan, dan pengguna mesti diberitahu begitu.
const Map<String, Set<String>> kAllergyIngredients = {
  'peanuts': {'nuts'},
  'peanut': {'nuts'},
  'nuts': {'nuts'},
  'kacang': {'nuts'},
  'tree_nuts': {'nuts'},
  'dairy': {'dairy'},
  'lactose': {'dairy'},
  'milk': {'dairy'},
  'susu': {'dairy'},
  'eggs': {'egg'},
  'egg': {'egg'},
  'telur': {'egg'},
  'fish': {'fish'},
  'ikan': {'fish'},
  'fish_sauce': {'fish'},
  'seafood': {'fish', 'shellfish'},
  'shrimp': {'shellfish'},
  'udang': {'shellfish'},
  'crab': {'shellfish'},
  'squid': {'shellfish'},
  'shellfish': {'shellfish'},
  'belacan': {'shellfish'},
  'wheat': {'gluten'},
  'gluten': {'gluten'},
  'soy': {'soy'},
  'soya': {'soy'},
  'coconut_milk': {'coconut'},
  'chilli': {'spicy'},
  'spicy_food': {'spicy'},
  'oily_food': {'fried'},
};

const _notVegetarian = {'meat', 'seafood', 'fish', 'shellfish'};
const _notVegan = {..._notVegetarian, 'egg', 'dairy'};

bool _without(Dish d, Set<String> things) => !d.has.any(things.contains);

/// Corak diet yang MENAPIS hidangan. Semua ID daripada kDietPatterns ada di
/// sini, dalam [kDietLeans], atau dalam [kDietsWithoutRule]; ujian menjaganya.
///
/// "Tinggi protein" mengikut takrif label makanan: sekurang-kurangnya 20%
/// tenaga daripada protein. Had karbohidrat ialah untuk satu hidangan.
final Map<String, bool Function(Dish d)> kDietRules = {
  'vegan': (d) => _without(d, _notVegan),
  'plant_based': (d) => _without(d, _notVegan),
  'vegetarian': (d) => _without(d, _notVegetarian),
  'pescatarian': (d) => _without(d, const {'meat'}),
  'gluten_free': (d) => _without(d, const {'gluten'}),
  'dairy_free': (d) => _without(d, const {'dairy'}),
  'keto': (d) => d.carbs <= 15 && _without(d, const {'sweet'}),
  'low_carb': (d) => d.carbs <= 40 && _without(d, const {'sweet'}),
  'high_protein': (d) => d.protein * 4 >= d.calories * 0.2,
  'low_sodium': (d) => _without(d, const {'salty'}),
  'low_sugar': (d) => _without(d, const {'sweet'}),
  'diabetic_friendly': (d) => d.carbs <= 60 && _without(d, const {'sweet'}),
  'mediterranean': (d) =>
      _without(d, const {'red_meat', 'fried', 'sweet', 'coconut'}),
  'balanced': (d) => d.balanced,
};

/// Diet yang mengubah SUSUNAN sahaja; tiada hidangan yang dilarang.
const kDietLeans = {'flexitarian', 'weight_loss', 'weight_gain', 'muscle_gain'};
const kDietsWithoutRule = {'omnivore', 'custom'};

/// Kedai berdekatan dengan jenis makanannya (ID masakan).
typedef CoachShop = ({PlaceSummary place, Set<String> tags});

/// Pantang seseorang, dikumpul daripada Profil Makanan dan profil Fit.
class FoodLimits {
  const FoodLimits({
    this.allergies = const {},
    this.diets = const {},
    this.dislikes = const {},
    this.avoidedCuisines = const {},
  });

  final Set<String> allergies, diets, dislikes, avoidedCuisines;

  static Set<String> clean(Iterable<String> values) => {
        for (final v in values) v.trim().toLowerCase(),
      }..removeAll(const {'', 'no_known_allergy', 'none', 'tiada'});

  /// Alahan yang senarai hidangan tidak boleh semak.
  Set<String> get unchecked =>
      allergies.where((a) => !kAllergyIngredients.containsKey(a)).toSet();

  /// Diet yang mengubah hidangan yang dicadangkan, untuk diberitahu.
  Set<String> get activeDiets => {
        for (final x in diets)
          if (kDietRules.containsKey(x) || kDietLeans.contains(x)) x
      };

  /// Pantang yang boleh memudaratkan jika tersilap: beri peringatan.
  bool get strict =>
      allergies.isNotEmpty ||
      diets.contains('gluten_free') ||
      diets.contains('dairy_free');

  bool allows(Dish d) {
    final blocked = {for (final a in allergies) ...?kAllergyIngredients[a]};
    if (d.has.any(blocked.contains)) return false;
    if (diets.any((x) => kDietRules[x]?.call(d) == false)) return false;
    if (d.cuisines.isNotEmpty && d.cuisines.every(avoidedCuisines.contains)) {
      return false;
    }
    for (final x in dislikes) {
      if ((kAllergyIngredients[x] ?? {x}).any(d.has.contains)) return false;
      if (x.length >= 3 && d.names.any((n) => n.toLowerCase().contains(x))) {
        return false;
      }
    }
    return true;
  }
}

class DishPick {
  const DishPick({
    required this.dish,
    required this.score,
    required this.reasons,
    this.shop,
  });

  final Dish dish;
  final int score;
  final List<CoachText> reasons;

  /// Kedai berdekatan yang masakannya sepadan. Menu kedai itu TIDAK diketahui.
  final PlaceSummary? shop;
}

class DishAdvice {
  const DishAdvice({
    required this.slot,
    required this.picks,
    required this.unchecked,
  });

  final String slot;
  final List<DishPick> picks;

  /// Alahan yang tidak dapat disemak oleh senarai hidangan.
  final Set<String> unchecked;
}

/// Bahagian kalori sehari yang wajar untuk satu waktu makan.
const _slotShare = {
  'breakfast': 0.25,
  'lunch': 0.33,
  'tea': 0.10,
  'dinner': 0.30,
  'supper': 0.10,
};

/// Bahagian hari yang tinggal bermula daripada waktu makan ini.
const _shareLeft = {
  'breakfast': 1.0,
  'lunch': 0.75,
  'tea': 0.42,
  'dinner': 0.32,
  'supper': 0.10,
};

/// Bahagian daripada BAKI hari ini yang patut dimakan pada waktu makan ini.
double slotShareOfLeft(String slot) => _slotShare[slot]! / _shareLeft[slot]!;

/// Kalori yang sesuai untuk satu waktu makan. Baki hari dibahagi ikut waktu
/// makan yang belum lalu.
double idealMealCalories(String slot, {required int target, int eaten = 0}) =>
    ((target - eaten) * slotShareOfLeft(slot))
        .clamp(target * 0.08, target * 0.45)
        .toDouble();

/// Susun hidangan untuk waktu makan sekarang. Pantang ditapis dahulu; selebihnya
/// disusun ikut baki kalori, protein, bajet dan kedai yang ada berdekatan.
DishAdvice adviseDishes({
  required DateTime now,
  required FoodLimits limits,
  int? caloriesTarget,
  int caloriesEaten = 0,
  int? proteinTarget,
  int proteinEaten = 0,
  int? budgetMax,
  bool lighter = false,
  bool moreProtein = false,
  bool cheaper = false,
  bool avoidRecent = false,
  Set<String> recentDishIds = const {},
  List<CoachShop> nearby = const [],
  Training? training,
  int limit = 3,
}) {
  final slot = TimeSlotUtils.forHour(now.hour);
  final day = caloriesTarget ?? 2000;
  final diets = limits.diets;
  final ideal = idealMealCalories(slot, target: day, eaten: caloriesEaten) *
      (diets.contains('weight_gain') ? 1.15 : 1);
  lighter = lighter || diets.contains('weight_loss');
  moreProtein = moreProtein || diets.contains('muscle_gain');
  final proteinGap =
      proteinTarget == null ? 0 : (proteinTarget - proteinEaten).clamp(0, 400);

  final ranked = <(double, DishPick)>[];
  for (final d in kAllDishes) {
    if (!d.slots.contains(slot) || !limits.allows(d)) continue;
    var score = 60.0;
    final reasons = <CoachText>[];

    final off = (d.calories - ideal) / ideal;
    score += off > 0 ? -40 * off : 14 * off;
    if (off <= 0.12 && caloriesTarget != null) {
      reasons.add(CoachText('coachWhyCalories', {'n': d.calories}));
    }
    if (proteinGap > 20 || moreProtein) {
      score += d.protein * 0.45;
      if (d.protein >= 22) {
        reasons.insert(0, CoachText('coachWhyProtein', {'n': d.protein}));
      }
    }
    if (d.balanced) {
      score += 8;
    } else if (lighter) {
      score -= 18;
    }
    if (lighter && d.fat <= 12) reasons.add(const CoachText('coachWhyLight'));
    if (budgetMax != null && budgetMax > 0) {
      if (d.price <= budgetMax) {
        reasons.add(CoachText('coachWhyBudget', {'n': budgetMax}));
      } else {
        score -= 4.0 * (d.price - budgetMax);
      }
    }
    if (cheaper) score -= d.price * 1.6;
    if (diets.contains('flexitarian') && _without(d, _notVegetarian)) {
      score += 8;
    }
    if (training != null && suitsTraining(d, training)) {
      // Belum tentu bila latihan bermula, jadi "sebelum" hanya sedikit membantu.
      score += training.time == FuelTime.before ? 5 : 12;
      reasons.insert(0, CoachText(training.time.reasonKey));
    }
    if (recentDishIds.contains(d.id)) score -= avoidRecent ? 80 : 14;

    if (_shopFor(d, nearby) != null) score += 6;
    if (reasons.isEmpty && d.balanced) {
      reasons.add(const CoachText('coachWhyBalanced'));
    }
    ranked.add((
      score,
      DishPick(
        dish: d,
        score: score.clamp(20, 98).round(),
        reasons: reasons.take(3).toList(),
      ),
    ));
  }
  ranked.sort((a, b) {
    final byScore = b.$1.compareTo(a.$1);
    return byScore != 0 ? byScore : a.$2.dish.id.compareTo(b.$2.dish.id);
  });
  // Satu kedai untuk satu hidangan, supaya senarai memberi pilihan sebenar.
  final used = <String>{};
  return DishAdvice(
    slot: slot,
    picks: [
      for (final p in _varied([for (final (_, p) in ranked) p], limit))
        DishPick(
          dish: p.dish,
          score: p.score,
          reasons: p.reasons,
          shop: _shopFor(p.dish, nearby, used),
        )
    ],
    unchecked: limits.unchecked,
  );
}

/// [limit] yang teratas, dengan lauk berlainan didahulukan: tiga hidangan ayam
/// kukus yang berbeza sayurnya bukan tiga pilihan.
List<DishPick> _varied(List<DishPick> ranked, int limit) {
  if (ranked.length <= limit) return ranked;
  final mains = <String>{};
  final first = [
    for (final p in ranked)
      if (mains.length < limit && mains.add(p.dish.main)) p
  ];
  if (first.length >= limit) return first;
  final chosen = {...first};
  return [...first, ...ranked.where((p) => !chosen.contains(p))]
      .take(limit)
      .toList();
}

/// Setiap hidangan yang sesuai dengan sukan dan waktunya, yang paling sesuai
/// dahulu, selepas pantang ditapis.
List<DishPick> sportMenu(Training training, FoodLimits limits,
    {List<CoachShop> nearby = const []}) {
  final list = [
    for (final d in kAllDishes)
      if (limits.allows(d) && suitsTraining(d, training)) d
  ]..sort((a, b) {
      final by =
          trainingWorth(b, training).compareTo(trainingWorth(a, training));
      return by != 0 ? by : a.id.compareTo(b.id);
    });
  // Pusingan pertama satu hidangan bagi setiap lauk, kemudian pusingan kedua,
  // supaya senarai panjang tidak bermula dengan lauk yang sama.
  final seen = <String, int>{};
  final round = {
    for (final d in list)
      d: seen.update(d.main, (n) => n + 1, ifAbsent: () => 0)
  };
  final place = {for (final (i, d) in list.indexed) d: i};
  list.sort((a, b) =>
      round[a] != round[b] ? round[a]! - round[b]! : place[a]! - place[b]!);
  final used = <String>{};
  return [
    for (final d in list)
      DishPick(
          dish: d, score: 0, reasons: const [], shop: _shopFor(d, nearby, used))
  ];
}

/// Kedai buka terdekat yang masakannya sepadan dan belum disebut.
PlaceSummary? _shopFor(Dish d, List<CoachShop> nearby, [Set<String>? used]) {
  for (final s in nearby) {
    final p = s.place;
    if (p.isSample || !p.isOpen || !d.cuisines.any(s.tags.contains)) continue;
    if (used == null || used.add(p.placeId)) return p;
  }
  return null;
}
