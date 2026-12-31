import 'dart:math';

import 'dish_advisor.dart';
import 'dishes.dart';
import 'sport_fuel.dart';

const kSportPlanDays = 90;

/// Waktu makan ikut turutan hari. Minum petang dan lewat malam hanya diisi
/// apabila tiga hidangan utama belum mencukupi.
const kSportPlanSlots = ['breakfast', 'lunch', 'tea', 'dinner', 'supper'];

/// Menu 90 hari bagi satu sukan. Setiap hari berlainan.
class SportPlan {
  const SportPlan({
    required this.sportId,
    required this.start,
    required this.trainingDays,
    required this.days,
    this.round = 0,
  });

  final String sportId;

  /// Hari pertama, tanpa jam.
  final DateTime start;

  /// Hari latihan dalam seminggu (1 = Isnin).
  final Set<int> trainingDays;
  final List<Map<String, Dish>> days;

  /// Pusingan ke berapa: pusingan baharu memberi susunan baharu.
  final int round;

  DateTime dateOf(int i) => DateTime(start.year, start.month, start.day + i);

  bool trains(int i) =>
      kSportFuel[sportId] != SportFuel.recovery &&
      trainingDays.contains(dateOf(i).weekday);

  /// Kedudukan sesuatu tarikh; boleh negatif atau melebihi 90 hari.
  int indexOf(DateTime day) => DateTime.utc(day.year, day.month, day.day)
      .difference(DateTime.utc(start.year, start.month, start.day))
      .inDays;

  Set<String> get dishIds => {
        for (final d in days) ...d.values.map((x) => x.id),
      };

  /// Jarak terdekat (hari) antara dua hidangan yang sama; null jika tiada
  /// hidangan yang berulang.
  int? get repeatGap {
    final last = <String, int>{};
    int? gap;
    for (final (i, day) in days.indexed) {
      for (final d in day.values) {
        final before = last[d.id];
        if (before != null) gap = min(gap ?? kSportPlanDays, i - before);
        last[d.id] = i;
      }
    }
    return gap;
  }

  SportPlan replace(int day, String slot, Dish dish) => SportPlan(
        sportId: sportId,
        start: start,
        trainingDays: trainingDays,
        round: round,
        days: [
          for (final (i, d) in days.indexed) i == day ? {...d, slot: dish} : d
        ],
      );

  Map<String, dynamic> toJson() => {
        'sport': sportId,
        'start': [start.year, start.month, start.day],
        'train': trainingDays.toList(),
        'round': round,
        'days': [
          for (final d in days)
            [for (final s in kSportPlanSlots) d[s]?.id ?? ''].join(' ')
        ],
      };

  /// null jika rekod rosak atau sukan itu tidak lagi wujud.
  static SportPlan? fromJson(Object? json) {
    try {
      final m = json as Map;
      final [int y, int mo, int d] = (m['start'] as List).cast<int>();
      final days = [
        for (final line in (m['days'] as List).cast<String>())
          {
            for (final (i, id) in line.split(' ').indexed)
              if (dishById(id) case final dish?) kSportPlanSlots[i]: dish
          }
      ];
      if (!kSportFuel.containsKey(m['sport']) ||
          days.length != kSportPlanDays) {
        return null;
      }
      return SportPlan(
        sportId: m['sport'] as String,
        start: DateTime(y, mo, d),
        trainingDays: (m['train'] as List).cast<int>().toSet(),
        round: m['round'] as int? ?? 0,
        days: days,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Nombor tetap daripada teks; `String.hashCode` boleh berubah antara versi.
int _hash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0x7fffffff;
  }
  return h;
}

/// Sesuai atau tidak hidangan itu pada waktunya, 0 hingga 1.
///
/// Hari latihan: sarapan dan tengah hari mengisi tenaga, minum petang ialah
/// snek sebelum latihan, dan makan malam memulihkan otot. Hari lain seimbang.
double _suits(Dish d, SportFuel fuel, String slot, bool trains) {
  if (d.has.contains('fried')) return 0;
  if (!trains) {
    if (slot == 'tea' || slot == 'supper') return d.balanced ? 1 : 0.4;
    return suitsTraining(d, (fuel: fuel, time: FuelTime.rest))
        ? 1
        : d.balanced
            ? 0.4
            : 0;
  }
  switch (slot) {
    case 'tea':
      return suitsTraining(d, (fuel: fuel, time: FuelTime.before)) ? 1 : 0;
    case 'dinner':
      return suitsTraining(d, (fuel: fuel, time: FuelTime.after)) ? 1 : 0;
    case 'supper':
      return d.balanced ? 1 : 0.4;
    default:
      return min(1, d.carbs * 4 / d.calories / 0.5) - (d.fat > 16 ? 0.4 : 0);
  }
}

/// Susun menu 90 hari. Susunan tetap bagi masukan yang sama.
///
/// Hidangan yang sudah digunakan tidak dipilih lagi selagi masih ada yang
/// lain; jika pantang mengecilkan pilihan, yang paling lama tidak dimakan
/// didahulukan.
SportPlan planSport({
  required String sportId,
  required DateTime start,
  required FoodLimits limits,
  Set<int> trainingDays = const {1, 3, 5},
  int trainingCalories = 2000,
  int? restCalories,
  int? budgetMax,
  int round = 0,
}) {
  final fuel = kSportFuel[sportId]!;
  final plan = SportPlan(
    sportId: sportId,
    start: DateTime(start.year, start.month, start.day),
    trainingDays: trainingDays,
    round: round,
    days: const [],
  );
  // Nilai yang sama sepanjang 90 hari dikira sekali sahaja.
  final all = [
    for (final d in kAllDishes)
      if (limits.allows(d))
        _Option(
          d,
          _hash('$sportId/$round/${d.id}') % 1000 / 1000 * 24 -
              (budgetMax == null || budgetMax <= 0
                  ? 0
                  : 3.0 * max(0, d.price - budgetMax)),
        )
  ];
  final pools = {
    for (final trains in const [true, false])
      for (final slot in kSportPlanSlots)
        (slot, trains): [
          for (final o in all)
            if (o.dish.slots.contains(slot))
              (o: o, fit: o.taste + 40 * _suits(o.dish, fuel, slot, trains))
        ]
  };

  final days = <Map<String, _Option>>[];
  for (var i = 0; i < kSportPlanDays; i++) {
    final trains = plan.trains(i);
    final target =
        trains ? trainingCalories : (restCalories ?? trainingCalories);
    final today = <String, _Option>{};
    var eaten = 0;
    final mains = {
      for (final d in days.skip(max(0, i - 2)))
        for (final o in d.values) o.dish.main,
    };
    final yesterday = {
      if (days.isNotEmpty)
        for (final o in days.last.values) o.base,
    };
    final mainsToday = <String>{}, basesToday = <String>{};

    void add(String slot, double ideal, {double most = double.infinity}) {
      _Option? pick;
      var top = double.negativeInfinity;
      for (final (:o, :fit) in pools[(slot, trains)]!) {
        final kcal = o.dish.calories;
        if (kcal > most || o.last == i) continue;
        var score = fit - 100 * (kcal - ideal).abs() / ideal;
        if (o.last >= 0) score -= 200 + 3000 / (i - o.last);
        if (score <= top) continue;
        if (mainsToday.contains(o.dish.main)) score -= 60;
        if (mains.contains(o.dish.main)) score -= 35;
        if (yesterday.contains(o.base)) score -= 12;
        if (basesToday.contains(o.base)) score -= 12;
        if (score > top) {
          top = score;
          pick = o;
        }
      }
      if (pick == null) return;
      today[slot] = pick;
      eaten += pick.dish.calories;
      pick.last = i;
      mainsToday.add(pick.dish.main);
      basesToday.add(pick.base);
    }

    for (final slot in const ['breakfast', 'lunch', 'dinner']) {
      add(slot, idealMealCalories(slot, target: target, eaten: eaten));
    }
    for (final slot in const ['tea', 'supper']) {
      final rest = target - eaten;
      if (rest < 130) break;
      add(slot, min(rest, max(350, target * 0.17)).toDouble(), most: rest + 60);
    }
    days.add(today);
  }
  return SportPlan(
    sportId: sportId,
    start: plan.start,
    trainingDays: trainingDays,
    round: round,
    days: [
      for (final day in days)
        {
          for (final slot in kSportPlanSlots)
            if (day[slot] case final o?) slot: o.dish
        }
    ],
  );
}

/// Satu hidangan semasa pelan disusun.
class _Option {
  _Option(this.dish, this.taste) : base = dish.id.split('-').first;

  final Dish dish;
  final double taste;

  /// Bahagian pertama pinggan (nasi, bihun, oat dan sebagainya).
  final String base;

  /// Hari terakhir ia dipilih.
  int last = -1;
}

/// Bahagian setiap hidangan supaya jumlah hari itu mencapai [target].
///
/// Satu bahagian biasa tidak cukup bagi orang yang membakar banyak tenaga:
/// hidangan utama dibesarkan separuh demi separuh, paling banyak dua kali.
Map<String, double> sportPlanPortions(Map<String, Dish> day, int target) {
  final n = {for (final slot in day.keys) slot: 1.0};
  var rest = target - day.values.fold(0, (sum, d) => sum + d.calories);
  for (final slot in const [
    'lunch',
    'dinner',
    'breakfast',
    'lunch',
    'dinner'
  ]) {
    final half = (day[slot]?.calories ?? 0) / 2;
    if (half == 0 || rest < half * 0.7) continue;
    n[slot] = n[slot]! + 0.5;
    rest -= half.round();
  }
  return n;
}

/// Pengganti untuk satu hidangan: saiz dan tujuan yang sama, dan belum ada
/// dalam pelan jika boleh. null jika pantang tidak meninggalkan pilihan lain.
Dish? sportPlanSwap(SportPlan plan, int day, String slot, FoodLimits limits,
    {Set<String> rejected = const {}, Iterable<Dish>? among}) {
  final old = plan.days[day][slot];
  if (old == null) return null;
  final fuel = kSportFuel[plan.sportId]!;
  final used = plan.dishIds;
  final near = {
    for (var i = max(0, day - 2); i <= min(plan.days.length - 1, day + 2); i++)
      ...plan.days[i].values.map((d) => d.main)
  };
  Dish? pick;
  var top = double.negativeInfinity;
  for (final d in among ?? kAllDishes) {
    if (d.id == old.id ||
        rejected.contains(d.id) ||
        !d.slots.contains(slot) ||
        !limits.allows(d) ||
        plan.days[day].containsValue(d)) {
      continue;
    }
    final score = 40 * _suits(d, fuel, slot, plan.trains(day)) +
        _hash('${plan.sportId}/$day/${d.id}') % 1000 / 1000 * 24 -
        80 * (d.calories - old.calories).abs() / old.calories -
        (used.contains(d.id) ? 200 : 0) -
        (near.contains(d.main) ? 35 : 0);
    if (score > top) {
      top = score;
      pick = d;
    }
  }
  return pick;
}

/// Pelan yang disimpan mungkin dibuat sebelum diet atau alahan berubah:
/// gantikan setiap hidangan yang tidak lagi dibenarkan.
SportPlan fitSportPlan(SportPlan plan, FoodLimits limits) {
  var out = plan;
  late final allowed = kAllDishes.where(limits.allows).toList();
  for (final (i, day) in plan.days.indexed) {
    for (final MapEntry(key: slot, value: dish) in day.entries) {
      if (limits.allows(dish)) continue;
      final other = sportPlanSwap(out, i, slot, limits, among: allowed);
      out = other != null
          ? out.replace(i, slot, other)
          : SportPlan(
              sportId: out.sportId,
              start: out.start,
              trainingDays: out.trainingDays,
              round: out.round,
              days: [
                for (final (j, d) in out.days.indexed)
                  j == i ? ({...d}..remove(slot)) : d
              ],
            );
    }
  }
  return out;
}
