import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/core/models/makanmana_user_context.dart';
import 'package:makan_mana/features/coach/dish_advisor.dart';
import 'package:makan_mana/features/coach/dish_week.dart';
import 'package:makan_mana/features/coach/dishes.dart';
import 'package:makan_mana/features/coach/foods.dart';
import 'package:makan_mana/features/coach/meal_habits.dart';
import 'package:makan_mana/features/fit/energy_trend.dart';
import 'package:makan_mana/features/fit/fit_models.dart';
import 'package:makan_mana/features/fit/fit_service.dart';
import 'package:makan_mana/features/pro/calorie_scan_result.dart';
import 'package:makan_mana/features/pro/food_coach.dart';
import 'package:makan_mana/features/pro/meal_plan_service.dart';
import 'package:makan_mana/models/place_summary.dart';

final today = DateTime(2026, 6, 10);
DateTime ago(int d) => DateTime(2026, 6, 10 - d);
Food food(String id) => foodById(id)!;

const profile = FitnessProfile(
  heightCm: 170,
  weightKg: 70,
  age: 28,
  gender: 'male',
  mainGoal: 'fatLoss',
  fitnessLevel: 'beginner',
  preferredTrainingDays: ['mon', 'wed', 'fri'],
);

/// Rekod sebulan bagi orang yang makan [kcal] dan beratnya berubah [perWeek].
EnergyTrend trend(int kcal, double perWeek,
        {int foodDays = 28, int weighEvery = 3, FitnessProfile p = profile}) =>
    readEnergyTrend(
      profile: p,
      today: today,
      days: [
        for (var d = 1; d <= foodDays; d++)
          (ago(d), DailyMetrics(caloriesIn: kcal, mealCount: 3))
      ],
      weights: [
        for (var d = 27; d >= 0; d -= weighEvery) (ago(d), 70 - perWeek * d / 7)
      ],
    );

Map<String, dynamic> logged(int day, String slot, List<Portion> items) => {
      'date': FitService.dateKey(ago(day)),
      'id': '$day$slot${items.length}',
      ...FitService.plateLogs(items, mealTime: slot, source: 'quick_log').first,
    };

PlaceSummary shop(String id, String cuisine, {int score = 80}) => PlaceSummary(
      placeId: id,
      name: id,
      cuisine: cuisine,
      emoji: '',
      priceLevel: 1,
      priceEstimate: '',
      rating: 0,
      userRatingCount: 0,
      distanceKm: 1,
      isOpen: true,
      address: '',
      matchScore: score,
      matchReasonKeys: const [],
    );

void main() {
  group('Rekod satu pinggan', () {
    test('makanan digabung, setiap minuman berasingan', () {
      final drink = kFoods.firstWhere((f) => f.sugary);
      final logs = FitService.plateLogs(
        [
          Portion(food('nasi_lemak'), 1.5),
          Portion(food('telur_roti')),
          Portion(drink, 2),
        ],
        mealTime: 'breakfast',
        source: 'quick_log',
      );
      expect(logs, hasLength(2));
      final plate = logs.first;
      expect(
          plate['caloriesEstimate'],
          (food('nasi_lemak').calories * 1.5).round() +
              food('telur_roti').calories);
      expect(plate['items'], hasLength(2));
      expect(plate['isDrink'], isFalse);
      expect(logs.last['sugaryDrink'], isTrue);
      expect(logs.last['caloriesEstimate'], drink.calories * 2);
      expect(logs.every((x) => x['mealTime'] == 'breakfast'), isTrue);
    });

    test('dibaca semula dengan bahagian yang sama', () {
      final back = portionsOf(logged(0, 'lunch', [
        Portion(food('nasi_lemak'), 0.5),
      ]));
      expect(back.single.food.id, 'nasi_lemak');
      expect(back.single.amount, 0.5);
    });

    test('nama yang ditaip sendiri dikekalkan bersama kalorinya', () {
      final p = portionsOf({
        'menuName': 'Bekal mak',
        'caloriesEstimate': 432,
        'proteinEstimate': 20,
      }).single;
      expect(p.food.nameFor('en'), 'Bekal mak');
      expect(p.calories, 432);
      // Direkod semula daripada "Kerap dimakan": nilai yang sama.
      final again = portionsOf(logged(0, 'lunch', [Portion(p.food, 2)])).single;
      expect(again.calories, 864);
      expect(again.food.id, p.food.id);
    });

    test('imbasan "snack" ialah minum petang', () {
      expect(mealSlotOf({'mealTime': 'snack'}), 'tea');
      expect(mealSlotOf({'mealTime': 'entah'}), 'lunch');
    });
  });

  group('Sasaran belajar daripada badan', () {
    final formula = trend(2000, 0).formula;

    test('rekod yang kurang tidak mengubah apa-apa', () {
      expect(trend(2000, 0, foodDays: 9).enough, isFalse);
      expect(trend(2000, 0, foodDays: 9).estimate, isNull);
      final few = trend(2000, 0, weighEvery: 14);
      expect(few.enough, isFalse);
      expect(few.worthChanging(1), isFalse);
    });

    test('berat kekal: badan guna sebanyak yang dimakan', () {
      final t = trend(formula - 300, 0);
      expect(t.kgPerWeek.abs(), lessThan(0.01));
      expect(t.estimate, lessThan(formula));
      expect(t.estimate, greaterThanOrEqualTo(formula - 300));
      expect(t.worthChanging(1), isTrue);
    });

    test('turun lebih laju daripada jangkaan: sasaran naik', () {
      final t = trend(formula - 300, -0.7);
      expect(t.estimate, greaterThan(formula));
      expect(t.factor, greaterThan(1));
    });

    test('formula yang sudah betul tidak ditawarkan semula', () {
      expect(trend(formula, 0).worthChanging(1), isFalse);
      final t = trend(formula - 300, 0);
      expect(t.worthChanging(t.factor!), isFalse);
    });

    test('rekod mustahil tidak dipercayai', () {
      // Makan sedikit tetapi naik laju = banyak yang tidak direkod.
      final t = trend(1200, 1.2);
      expect(t.enough, isTrue);
      expect(t.estimate, isNull);
      expect(t.worthChanging(1), isFalse);
    });

    test('hari separuh rekod tidak dikira', () {
      final t = readEnergyTrend(
        profile: profile,
        today: today,
        days: [
          for (var d = 1; d <= 28; d++)
            (ago(d), const DailyMetrics(caloriesIn: 500, mealCount: 1))
        ],
        weights: const [],
      );
      expect(t.foodDays, 0);
    });

    test('faktor mengubah sasaran, tetapi tidak melepasi had selamat', () {
      final base = NutritionTargets.fromProfile(profile);
      final up = NutritionTargets.fromProfile(profile.withEnergyFactor(1.1));
      expect(up.calories, greaterThan(base.calories));
      // Nilai rosak dalam pangkalan data dikurung semasa dibaca.
      final low = NutritionTargets.fromProfile(
          FitnessProfile.fromMap({...profile.toMap(), 'energyFactor': 0.01})!);
      expect(low.maintenance / base.maintenance, closeTo(kFactorMin, 0.01));
      expect(low.calories, greaterThanOrEqualTo(1500));
    });

    test('tidak ditawarkan kepada yang tidak sesuai', () {
      expect(canLearnTarget(profile), isTrue);
      expect(canLearnTarget(profile.copyWith(age: 16)), isFalse);
      expect(canLearnTarget(profile.copyWith(weightKg: 48)), isFalse);
    });

    test('langkah kiraan berjumlah kepada sasaran', () {
      for (final goal in ['fatLoss', 'muscleGain', 'healthyLifestyle']) {
        final t =
            NutritionTargets.fromProfile(profile.copyWith(mainGoal: goal));
        expect(t.maintenance, closeTo(t.basal * t.activity, 12), reason: goal);
        expect(t.calories,
            closeTo(t.maintenance + t.goalChange + t.restChange, 12),
            reason: goal);
      }
    });
  });

  group('Tabiat dan pertukaran', () {
    final logs = [
      for (var d = 0; d < 5; d++)
        logged(d, 'lunch', [Portion(food('nasi_kandar'))]),
      logged(1, 'breakfast', [Portion(food('idli'))]),
    ];

    test('paling kerap dahulu, bersama bahagian biasa', () {
      final h = foodHabits([
        ...logs,
        for (var d = 0; d < 3; d++)
          logged(d, 'dinner', [Portion(food('nasi_kandar'), 1.5)]),
      ]);
      expect(h.first.food.id, 'nasi_kandar');
      expect(h.first.times, 8);
      expect(h.first.amount, 1);
    });

    test('hanya makanan yang kerap diberi cadangan', () {
      final s = swapIdeas(foodHabits(logs), const FoodLimits());
      expect(s.single.from.id, 'nasi_kandar');
      expect(s.single.saves, greaterThan(0));
      expect(s.single.to.calories, lessThan(s.single.from.calories));
    });

    test('cadangan tidak melanggar alahan', () {
      for (final f in kFoods.where((f) => f.swap != null)) {
        final to = swapFor(f, const FoodLimits(allergies: {'egg', 'fish'}));
        if (to?.dish case final d?) {
          expect(d.has, isNot(contains('egg')), reason: f.id);
          expect(d.has, isNot(contains('fish')), reason: f.id);
        } else {
          expect(to == null || to.isDrink, isTrue, reason: f.id);
        }
      }
    });
  });

  test('waktu makan seterusnya ikut baki hari ini', () {
    final n = nextMeal(
      now: DateTime(2026, 6, 10, 12),
      logs: [
        logged(0, 'breakfast', [Portion(food('nasi_lemak'))])
      ],
      caloriesTarget: 2000,
      caloriesEaten: 500,
      proteinTarget: 120,
      proteinEaten: 20,
    )!;
    expect(n.slot, 'lunch');
    expect(n.calories, inInclusiveRange(600, 720));
    // Makan tengah hari sudah direkod: terus ke malam.
    final d = nextMeal(
      now: DateTime(2026, 6, 10, 12),
      logs: [
        logged(0, 'lunch', [Portion(food('nasi_lemak'))])
      ],
      caloriesTarget: 2000,
      caloriesEaten: 1000,
      proteinTarget: 120,
      proteinEaten: 60,
    )!;
    expect(d.slot, 'dinner');
    expect(
        nextMeal(
          now: DateTime(2026, 6, 10, 19),
          logs: const [],
          caloriesTarget: 2000,
          caloriesEaten: 1950,
          proteinTarget: 120,
          proteinEaten: 100,
        ),
        isNull);
  });

  group('Pelan hidangan seminggu', () {
    final morning = DateTime(2026, 6, 10, 7);
    List<Map<String, Dish>> plan({
      DateTime? now,
      FoodLimits limits = const FoodLimits(),
      PlanPins pinned = const {},
      Map<String, Set<String>> rejected = const {},
      Set<String> done = const {},
      int? target = 1900,
      int eaten = 0,
      int seed = 0,
    }) =>
        planDishWeek(
          now: now ?? morning,
          limits: limits,
          pinned: pinned,
          rejected: rejected,
          doneToday: done,
          caloriesTarget: target,
          eatenToday: eaten,
          seed: seed,
        );
    int kcal(Map<String, Dish> d) => d.values.fold(0, (s, x) => s + x.calories);

    test('tujuh hari, tiga waktu, dekat dengan sasaran', () {
      for (final (target, least) in [(1500, 0.85), (1900, 0.85), (2400, 0.8)]) {
        final w = plan(target: target);
        expect(w, hasLength(7));
        for (final d in w) {
          expect(d.keys.where((k) => k != 'tea'),
              ['breakfast', 'lunch', 'dinner']);
          expect(kcal(d), inInclusiveRange(target * least, target * 1.06),
              reason: '$target ${d.values.map((x) => x.id)}');
        }
      }
    });

    test('hidangan tidak berulang dalam hari sama atau hari berikutnya', () {
      for (var seed = 0; seed < 10; seed++) {
        final w = plan(seed: seed);
        for (var i = 0; i < 7; i++) {
          final ids = [
            for (final d in w.sublist(i == 0 ? 0 : i - 1, i + 1))
              ...d.values.map((x) => x.id)
          ];
          expect(ids.toSet(), hasLength(ids.length), reason: 'seed $seed');
        }
      }
    });

    test('pilihan yang disimpan kekal, juga pada hari berikutnya', () {
      final first = plan();
      final pins = pinsOf(first, morning);
      expect([for (final d in plan(pinned: pins, seed: 9)) d.toString()],
          [for (final d in first) d.toString()]);
      final next = plan(now: DateTime(2026, 6, 11, 7), pinned: pins);
      expect(next.first, first[1]);
      expect(next[5], first[6]);
    });

    test('tukar mengubah satu hidangan sahaja', () {
      final first = plan();
      final pins = pinsOf(first, morning);
      final old = first[2]['lunch']!;
      final w = plan(pinned: pins, rejected: {
        '20260612|lunch': {old.id}
      });
      expect(w[2]['lunch']!.id, isNot(old.id));
      expect(w[2]['dinner'], first[2]['dinner']);
      expect(w[3], first[3]);
    });

    test('pantang baharu membatalkan pilihan lama', () {
      final pins = {
        '20260611': {'lunch': 'nasi_lemak'}
      };
      expect(plan(pinned: pins)[1]['lunch']!.id, 'nasi_lemak');
      const limits = FoodLimits(allergies: {'peanuts'});
      final w = plan(pinned: pins, limits: limits);
      for (final d in w) {
        expect(d.values.every(limits.allows), isTrue);
      }
    });

    test('vegan masih mendapat pelan yang dibenarkan', () {
      const limits = FoodLimits(diets: {'vegan'});
      final w = plan(limits: limits);
      expect(w.every((d) => d.values.every(limits.allows)), isTrue);
      expect(w.where((d) => d.isNotEmpty), hasLength(7));
    });

    test('waktu yang lepas atau sudah direkod dilangkau', () {
      final at4 = DateTime(2026, 6, 10, 16);
      expect(plan(now: at4, eaten: 1000).first.keys, containsAll(['dinner']));
      expect(plan(now: at4).first.keys, isNot(contains('lunch')));
      expect(plan(done: {'breakfast'}, eaten: 480).first.keys,
          isNot(contains('breakfast')));
      expect(plan(now: DateTime(2026, 6, 10, 23)).first, isEmpty);
    });

    test('kedai mesti sejenis dengan hidangan', () {
      final w = plan();
      const ctx = MakanManaUserContext(uid: 'u');
      final r = buildMealPlan(
        ctx,
        [shop('Melayu', 'x', score: 60), shop('Jepun', 'japanese', score: 99)],
        now: morning,
        dishes: w,
        tags: {
          'Melayu': {'malay', 'mamak', 'warung'}
        },
      );
      expect(r.slotsCount, w.fold(0, (n, d) => n + d.length));
      var paired = 0;
      for (final (i, d) in r.days.indexed) {
        for (final item in d) {
          expect(item.dish, w[i][item.slot]);
          if (item.place?.placeId == 'Melayu') {
            paired++;
            expect(
                item.dish!.cuisines.intersection({'malay', 'mamak', 'warung'}),
                isNotEmpty);
          } else if (item.place != null) {
            expect(item.dish!.cuisines, contains('japanese'));
          }
        }
      }
      expect(paired, greaterThan(0));
    });
  });

  group('Kalori dalam nasihat mingguan', () {
    FoodWeek week(int perMeal, {int days = 6}) => splitFoodWeeks(
          mergeFoodMoments(meals: const [], expenses: const [], logs: [
            for (var d = 0; d < days; d++)
              for (final slot in ['breakfast', 'lunch', 'dinner'])
                {
                  'id': '$d$slot',
                  'date': FitService.dateKey(ago(d)),
                  'mealTime': slot,
                  'menuName': 'Nasi Lemak',
                  'caloriesEstimate': perMeal,
                }
          ]),
          today,
        ).now;
    List<String> keys(FoodWeek w, int? target) => [
          for (final i in foodInsights(
              now: w, before: FoodWeek(const []), caloriesTarget: target))
            i.text.key
        ];

    test('purata hanya daripada hari yang cukup direkod', () {
      final w = week(600);
      expect(w.averageCalories, 1800);
      expect(w.caloriesOn(ago(0)), 1800);
      expect(w.caloriesOn(ago(6)), 0);
      expect(w.topCalories.single.key, 'Nasi Lemak');
      expect(w.topCalories.single.value, 6 * 1800);
    });

    test('dibandingkan dengan sasaran sendiri sahaja', () {
      expect(keys(week(900), 1900), contains('cfKcalOver'));
      expect(keys(week(400), 1900), contains('cfKcalLow'));
      expect(keys(week(620), 1900), contains('cfKcalGood'));
      expect(
          keys(week(900), null).where((k) => k.startsWith('cfKcal')), isEmpty);
      expect(
          keys(week(900, days: 3), 1900).where((k) => k.startsWith('cfKcal')),
          isEmpty);
    });
  });

  group('Imbasan boleh dibetulkan', () {
    final scan = CalorieScanResult.fromApi({
      'scanId': 's1',
      'totalCalories': 900,
      'foods': [
        {'name': 'Nasi', 'calories': 300},
        {'name': 'Ayam', 'calories': 400},
        {'name': 'Kari', 'calories': 200},
      ],
      'proteinG': 45,
    }, scanId: 's1');

    test('separuh bahagian', () {
      expect(scan.items, hasLength(3));
      final half = scan.adjusted(portion: 0.5);
      expect(half.calories, 450);
      expect(half.mealName, scan.mealName);
    });

    test('makanan yang salah dibuang', () {
      final r = scan.adjusted(removed: {1});
      expect(r.calories, 500);
      expect(r.mealName, 'Nasi + Kari');
      expect(r.calorieSource, EstimateSource.user);
      expect(scan.adjusted(removed: {0, 1, 2}).hasFood, isFalse);
      expect(identical(scan.adjusted(), scan), isTrue);
    });

    test('waktu makan ikut pilihan, bukan sentiasa tengah hari', () {
      final d = ScanEditDraft.fromResult(scan);
      expect(d.toSavePayload(mealTime: 'dinner')['mealTime'], 'dinner');
      expect(d.toSavePayload(mealTime: 'tea')['mealTime'], 'snack');
    });
  });
}
