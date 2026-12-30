import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/core/models/makanmana_user_context.dart';
import 'package:makan_mana/features/coach/coach_text.dart';
import 'package:makan_mana/features/coach/dish_advisor.dart';
import 'package:makan_mana/features/pro/food_coach.dart';
import 'package:makan_mana/features/pro/meal_plan_service.dart';
import 'package:makan_mana/features/wallet/wallet_models.dart';
import 'package:makan_mana/features/wallet/wallet_service.dart';
import 'package:makan_mana/models/meal.dart';
import 'package:makan_mana/models/place_summary.dart';

final today = DateTime(2026, 6, 10);
String key(int ago) =>
    WalletService.dateKey(DateTime(2026, 6, 10 - ago));

Meal meal(int ago, String slot, {String name = 'Kedai A', int? rating}) => Meal(
      placeId: 'id-$name',
      placeNameSnapshot: name,
      cuisine: 'Melayu',
      emoji: '',
      timeSlot: slot,
      mealTime: DateTime(2026, 6, 10 - ago, 13, 20),
      satisfactionRating: rating,
    );

Map<String, dynamic> log(int ago, String slot, String food,
        {String id = '', bool healthy = true, bool drink = false}) =>
    {
      'id': id.isEmpty ? '$ago$slot$food' : id,
      'date': key(ago),
      'mealTime': slot,
      'menuName': food,
      'caloriesEstimate': 500,
      'isHealthy': healthy,
      'isDrink': drink,
      'sugaryDrink': drink,
    };

MealExpense paid(int ago, String slot, double rm,
        {String place = '', bool drinkOnly = false}) =>
    MealExpense(
      id: '$ago$slot$rm',
      totalSpend: rm,
      dateKey: key(ago),
      mealType: slot,
      placeNameSnapshot: place,
      items: [
        if (drinkOnly)
          MealItem.fromMap(const {'itemType': 'drink', 'itemName': 'Teh'})
      ],
    );

FoodWeek week(List<FoodMoment> m) => splitFoodWeeks(m, today).now;
List<String> keys(List<FoodInsight> i) => [for (final x in i) x.text.key];

PlaceSummary place(String id, {bool open = true}) => PlaceSummary(
      placeId: id,
      name: id,
      cuisine: 'malay',
      emoji: '',
      priceLevel: 1,
      priceEstimate: '',
      rating: 0,
      userRatingCount: 0,
      distanceKm: 1.2,
      isOpen: open,
      address: '',
      matchScore: 80,
      matchReasonKeys: const [],
    );

void main() {
  group('Gabungan rekod', () {
    test('satu makan tengah hari dari tiga sumber dikira sekali', () {
      final m = mergeFoodMoments(
        meals: [meal(0, 'lunch', rating: 4)],
        logs: [log(0, 'lunch', 'Nasi Ayam')],
        expenses: [paid(0, 'lunch', 12.5, place: 'Kedai Lain')],
      );
      expect(m, hasLength(1));
      final w = week(m);
      expect(w.mealCount, 1);
      expect(w.spend, 12.5);
      expect(w.rating, 4);
      expect(w.places.single.key, 'Kedai A');
      expect(w.placeIdOf('Kedai A'), 'id-Kedai A');
    });

    test('minuman tidak dikira sebagai hidangan', () {
      final w = week(mergeFoodMoments(
        logs: [log(0, 'tea', 'Teh Tarik', drink: true)],
        expenses: [paid(1, 'tea', 2, drinkOnly: true)],
      ));
      expect(w.mealCount, 0);
      expect(w.sweetDrinks, 1);
      expect(w.spend, 2);
      expect(w.judged, 0);
    });

    test('rekod yang dibatalkan dan tarikh rosak tidak dikira', () {
      final w = week(mergeFoodMoments(logs: [
        log(0, 'lunch', 'Nasi Ayam', id: 'x'),
        log(0, 'dinner', 'Sup', id: 'y'),
        {'id': 'z', 'date': 'rosak', 'menuName': 'Apa'},
        {'id': 'w'},
      ], removedLogs: {
        'x'
      }));
      expect(w.mealCount, 1);
    });

    test('hari ke-7 masuk minggu lepas; masa depan tidak dikira', () {
      final r = splitFoodWeeks(
          mergeFoodMoments(meals: [
            for (final d in [-1, 0, 6, 7, 13, 14]) meal(d, 'lunch')
          ]),
          today);
      expect(r.now.mealCount, 2);
      expect(r.before.mealCount, 2);
    });

    test('snack Fit dan waktu tidak dikenali diterima', () {
      final m = mergeFoodMoments(
          logs: [log(0, 'snack', 'Pisang'), log(0, 'apa', 'Roti')]);
      expect({for (final x in m) x.slot}, {'tea', 'lunch'});
    });
  });

  group('Pemerhatian', () {
    FoodWeek of({
      List<Meal> meals = const [],
      List<Map<String, dynamic>> logs = const [],
      List<MealExpense> expenses = const [],
    }) =>
        week(mergeFoodMoments(meals: meals, logs: logs, expenses: expenses));
    final empty = FoodWeek(const []);

    test('kurang tiga hidangan: minta rekod, tiada kesimpulan', () {
      final i = foodInsights(
          now: of(meals: [meal(0, 'lunch')]), before: empty, weeklyBudget: 10);
      expect(keys(i), ['cfNeedData']);
      expect(i.single.action, CoachAction.logMeal);
    });

    test('tiada belanja direkod: tidak meneka daripada harga kedai', () {
      final i = foodInsights(
          now: of(meals: [for (var d = 0; d < 4; d++) meal(d, 'lunch', name: 'K$d')]),
          before: empty,
          weeklyBudget: 50);
      expect(keys(i), ['cfNoSpend']);
    });

    test('melebihi bajet datang dahulu dan boleh ditekan', () {
      final i = foodInsights(
        now: of(
          meals: [for (var d = 0; d < 3; d++) meal(d, 'lunch')],
          expenses: [for (var d = 0; d < 3; d++) paid(d, 'lunch', 40)],
        ),
        before: empty,
        weeklyBudget: 100,
      );
      expect(i.first.text, const CoachText('cfSpendOver', {'a': '120', 'b': '100'}));
      expect(i.first.action, CoachAction.cheaper);
      expect(keys(i), contains('cfRepeat'));
    });

    test('tanpa bajet yang ditetapkan, tiada ayat bajet', () {
      final i = foodInsights(
        now: of(expenses: [
          for (var d = 0; d < 3; d++) paid(d, 'lunch', 300, place: 'K$d')
        ]),
        before: empty,
      );
      expect(keys(i), ['cfSteady']);
      expect(BudgetProfile.fromMap(null).isSet, isFalse);
      expect(BudgetProfile.fromMap(const {'weeklyBudget': 90}).isSet, isTrue);
    });

    test('kenaikan belanja memerlukan dua minggu yang cukup rekod', () {
      final now = of(expenses: [
        for (var d = 0; d < 3; d++) paid(d, 'lunch', 30, place: 'K$d')
      ]);
      final few = FoodWeek(mergeFoodMoments(expenses: [paid(8, 'lunch', 5)]));
      final enough = FoodWeek(mergeFoodMoments(
          expenses: [for (var d = 7; d < 10; d++) paid(d, 'lunch', 10)]));
      expect(keys(foodInsights(now: now, before: few)), ['cfSteady']);
      expect(keys(foodInsights(now: now, before: enough)), ['cfSpendUp']);
    });

    test('paling banyak empat, pujian di belakang', () {
      final i = foodInsights(
        now: of(
          meals: [for (var d = 0; d < 6; d++) meal(d, 'supper')],
          logs: [
            for (var d = 0; d < 6; d++) ...[
              log(d, 'supper', 'Nasi Lemak', healthy: false),
              log(d, 'tea', 'Teh', drink: true),
            ]
          ],
          expenses: [for (var d = 0; d < 6; d++) paid(d, 'supper', 5)],
        ),
        before: empty,
        weeklyBudget: 200,
      );
      expect(keys(i), ['cfSweet', 'cfHeavy', 'cfLate', 'cfRepeat']);
    });
  });

  test('jawapan soalan hanya daripada nombor yang wujud', () {
    final none = FoodWeek(const []);
    for (final a in CoachAsk.values) {
      expect(answerAsk(a, none), isNull);
    }
    expect(answerAsk(CoachAsk.protein, none, proteinLeft: 0)!.key,
        'cfAnsProteinDone');
    expect(answerAsk(CoachAsk.protein, none, proteinLeft: 32),
        const CoachText('cfAnsProtein', {'n': 32}));
  });

  test('"lain daripada biasa" tidak mengulang hidangan minggu ini', () {
    final noon = DateTime(2026, 6, 10, 13);
    final usual =
        adviseDishes(now: noon, limits: const FoodLimits()).picks.first.dish;
    final other = adviseDishes(
      now: noon,
      limits: const FoodLimits(),
      avoidRecent: true,
      recentDishIds: {usual.id},
    );
    expect([for (final p in other.picks) p.dish.id], isNot(contains(usual.id)));
  });

  test('semua ayat wujud dan diisi dalam empat bahasa', () {
    final texts = [
      const CoachText('cfNeedData', {'n': 1}),
      for (final k in ['cfSpendOver', 'cfSpendUp', 'cfSpendOk', 'cfHeavy',
        'cfBalanced', 'cfSteady', 'cfAnsLight', 'cfAnsVariety'])
        CoachText(k, const {'a': 1, 'b': 2}),
      for (final k in ['cfSweet', 'cfLate', 'cfAnsCheap', 'cfAnsProtein',
        'wcOk', 'wcSupper', 'wcAverage'])
        CoachText(k, const {'n': 3}),
      const CoachText('cfRepeat', {'name': 'Kedai', 'n': 3}),
      const CoachText('wcTopPlace', {'name': 'Kedai', 'n': 3}),
      const CoachText('wcOver', {'a': 1, 'b': 2}),
      const CoachText('wcDrinks', {'a': 1, 'b': 2}),
      const CoachText('wcNear', {'a': 1, 'b': 2, 'c': 3}),
      const CoachText('wcEmpty'),
      const CoachText('cfNoSpend'),
    ];
    for (final code in ['ms', 'en', 'zh', 'ta']) {
      final l = AppLocalizations(Locale(code));
      for (final t in texts) {
        expect(AppLocalizations.hasKey(t.key), isTrue, reason: t.key);
        expect(t.of(l), isNot(contains('{')), reason: '$code ${t.key}');
      }
    }
  });

  group('Pelan makan', () {
    const ctx = MakanManaUserContext(uid: 'u');
    List<List<String>> slots(int hour) => [
          for (final d in buildMealPlan(ctx, [place('A')],
                  now: DateTime(2026, 6, 10, hour))
              .days)
            [for (final i in d) i.slotKey]
        ];

    test('waktu makan yang sudah lepas hari ini tidak dirancang', () {
      expect(slots(8).first, hasLength(3));
      expect(slots(12).first, ['slotLunch', 'slotDinner']);
      expect(slots(16).first, ['slotDinner']);
      expect(slots(23).first, isEmpty);
      expect(slots(23)[1], hasLength(3));
    });

    test('kedai tutup sekarang dipilih untuk nanti sahaja, dengan amaran', () {
      final plan = buildMealPlan(ctx, [place('A', open: false)],
          now: DateTime(2026, 6, 10, 13));
      expect(plan.days.first.first.isIdea, isTrue);
      final dinner = plan.days.first.last;
      expect(dinner.place?.placeId, 'A');
      expect(dinner.cautionKeys, contains('mpCheckHours'));
    });
  });
}
