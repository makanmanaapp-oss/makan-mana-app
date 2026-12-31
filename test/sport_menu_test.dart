import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/app/theme.dart';
import 'package:makan_mana/core/entitlement/entitlement.dart';
import 'package:makan_mana/core/entitlement/plan_tier.dart';
import 'package:makan_mana/core/providers.dart';
import 'package:makan_mana/features/coach/coach_providers.dart';
import 'package:makan_mana/features/coach/dish_advisor.dart';
import 'package:makan_mana/features/coach/dish_card.dart';
import 'package:makan_mana/features/coach/dish_week.dart';
import 'package:makan_mana/features/coach/dishes.dart';
import 'package:makan_mana/features/coach/foods.dart';
import 'package:makan_mana/features/coach/sport_fuel.dart';
import 'package:makan_mana/features/fit/fit_models.dart';
import 'package:makan_mana/features/fit/fit_providers.dart';
import 'package:makan_mana/features/fit/fit_service.dart';
import 'package:makan_mana/features/fit/sport_menu_screen.dart';
import 'package:makan_mana/features/fit/sport_moods_data.dart';
import 'package:makan_mana/features/taste/taste_taxonomy.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

FitnessProfile _profile(String? sport) => FitnessProfile(
      heightCm: 170,
      weightKg: 72,
      age: 30,
      gender: 'male',
      fitnessLevel: 'beginner',
      mainGoal: 'stayFit',
      selectedSportMood: sport,
    );

class _FakeFit extends Fake implements FitService {
  final eaten = <String>[];

  @override
  List<Map<String, dynamic>> logDish(DishPick pick, FitnessProfile? profile) {
    eaten.add(pick.dish.id);
    return const [
      {'menuName': 'x'}
    ];
  }
}

Future<_FakeFit> _open(
  WidgetTester tester, {
  String language = 'ms',
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  PlanTier plan = PlanTier.pro,
  String? sport = 'marathonBase',
  FoodLimits limits = const FoodLimits(),
  DailyMetrics today = const DailyMetrics(),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final fit = _FakeFit();
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const SportMenuScreen()),
    GoRoute(
        path: '/pm/diet-allergy',
        builder: (_, __) => const Scaffold(body: Text('halaman diet'))),
    GoRoute(
        path: '/paywall',
        builder: (_, __) => const Scaffold(body: Text('halaman langganan'))),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(_prefs),
      entitlementProvider.overrideWithValue(Entitlement(plan)),
      coachShopsProvider.overrideWith((ref) async => const []),
      fitServiceProvider.overrideWithValue(fit),
      fitFoodLimitsProvider.overrideWithValue(limits),
      fitProfileProvider.overrideWith((ref) => Stream.value(_profile(sport))),
      todayPlanProvider.overrideWithValue(null),
      todayMetricsProvider.overrideWith((ref) => Stream.value(today)),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return fit;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200,
      scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('Diet', () {
    test('setiap pilihan diet mempunyai kesan atau disenaraikan tanpa kesan',
        () {
      for (final o in kDietPatterns) {
        final homes = [
          kDietRules.containsKey(o.id),
          kDietLeans.contains(o.id),
          kDietsWithoutRule.contains(o.id),
        ].where((x) => x);
        expect(homes, hasLength(1), reason: o.id);
      }
      final ids = {for (final o in kDietPatterns) o.id};
      expect(ids.containsAll({...kDietRules.keys, ...kDietLeans}), isTrue);
    });

    test('bebas gluten dan bebas tenusu menapis seperti alahan', () {
      for (final (diet, allergy, thing) in [
        ('gluten_free', 'gluten', 'gluten'),
        ('dairy_free', 'dairy', 'dairy'),
      ]) {
        for (final d in kAllDishes) {
          final ok = FoodLimits(diets: {diet}).allows(d);
          expect(ok, !d.has.contains(thing), reason: '$diet ${d.id}');
          expect(ok, FoodLimits(allergies: {allergy}).allows(d),
              reason: '$allergy ${d.id}');
        }
        expect(FoodLimits(diets: {diet}).strict, isTrue);
      }
      expect(const FoodLimits(diets: {'keto'}).strict, isFalse);
    });

    test('hidangan dengan kicap, mi, roti atau capati dikira ada gluten', () {
      final wheat = RegExp(
          r'\bmi\b|mee|roti|capati|naan|sandwic|spageti|udon|kuetiau|burger|'
          r'kebab|oat|pau|wrap|kicap|sate|popia|sushi|yong tau foo',
          caseSensitive: false);
      for (final d in kAllDishes) {
        final name = d.names.first
            .replaceAll(RegExp(r'tanpa \w+', caseSensitive: false), '');
        if (wheat.hasMatch(name)) {
          expect(d.has, contains('gluten'), reason: d.id);
        }
      }
    });

    test('setiap diet ada sekurang-kurangnya lima pilihan setiap waktu makan',
        () {
      for (final o in kDietPatterns) {
        final limits = FoodLimits(diets: {o.id});
        for (final slot in ['breakfast', 'lunch', 'tea', 'dinner', 'supper']) {
          final n = kDishes
              .where((d) => d.slots.contains(slot) && limits.allows(d))
              .length;
          expect(n, greaterThanOrEqualTo(5), reason: '${o.id} $slot');
        }
      }
    });

    test('gabungan diet yang biasa masih ada pilihan pada setiap jam', () {
      for (final diets in [
        {'gluten_free', 'dairy_free'},
        {'vegetarian', 'high_protein'},
        {'low_sodium', 'diabetic_friendly'},
        {'vegan', 'gluten_free'},
        {'low_carb', 'dairy_free'},
      ]) {
        for (var h = 0; h < 24; h++) {
          final a = adviseDishes(
              now: DateTime(2026, 6, 10, h), limits: FoodLimits(diets: diets));
          expect(a.picks, isNotEmpty, reason: '$diets jam $h');
        }
      }
    });

    test('had nombor dipatuhi', () {
      bool ok(String diet, Dish d) => FoodLimits(diets: {diet}).allows(d);
      for (final d in kAllDishes) {
        if (ok('keto', d)) expect(d.carbs, lessThanOrEqualTo(15));
        if (ok('low_carb', d)) expect(d.carbs, lessThanOrEqualTo(40));
        if (ok('diabetic_friendly', d)) {
          expect(d.carbs, lessThanOrEqualTo(60));
          expect(d.has, isNot(contains('sweet')));
        }
        if (ok('high_protein', d)) {
          expect(d.protein * 4 / d.calories, greaterThanOrEqualTo(0.2));
        }
        if (ok('mediterranean', d)) expect(d.has, isNot(contains('red_meat')));
        if (d.has.contains('red_meat')) expect(d.has, contains('meat'));
      }
    });

    test('diet matlamat mengubah susunan tanpa melarang hidangan', () {
      List<DishPick> top(Set<String> diets) => adviseDishes(
              now: DateTime(2026, 6, 10, 13),
              limits: FoodLimits(diets: diets),
              caloriesTarget: 2200,
              caloriesEaten: 700,
              limit: 10)
          .picks;
      double average(List<DishPick> l, num Function(Dish d) of) =>
          l.fold(0.0, (s, p) => s + of(p.dish)) / l.length;
      final plain = top({});
      expect(average(top({'weight_loss'}), (d) => d.balanced ? 1 : 0),
          greaterThanOrEqualTo(average(plain, (d) => d.balanced ? 1 : 0)));
      expect(average(top({'weight_gain'}), (d) => d.calories),
          greaterThan(average(plain, (d) => d.calories)));
      expect(average(top({'muscle_gain'}), (d) => d.protein),
          greaterThan(average(plain, (d) => d.protein)));
      final meatless = const FoodLimits(diets: {'vegetarian'});
      int count(List<DishPick> l) =>
          l.where((p) => meatless.allows(p.dish)).length;
      expect(count(top({'flexitarian'})), greaterThan(count(plain)));
    });
  });

  group('Hidangan', () {
    test('lebih banyak pilihan, dan ID tidak bertembung dengan makanan lain',
        () {
      expect(kDishes.length, greaterThanOrEqualTo(100));
      expect({for (final d in kDishes) d.id}, hasLength(kDishes.length));
      expect({for (final f in kFoods) f.id}, hasLength(kFoods.length));
    });

    test('tanda seimbang sepadan dengan nombor', () {
      for (final d in kAllDishes.skip(33)) {
        final wholeFood = d.fat <= 1 && d.protein < 5;
        expect(
            d.balanced,
            wholeFood ||
                looksBalanced(
                        calories: d.calories, protein: d.protein, fat: d.fat) ==
                    true,
            reason: d.id);
      }
    });
  });

  group('Sukan', () {
    test('setiap sukan ada jenis tenaga, dan tiada ID yang tidak wujud', () {
      expect(kSportFuel.keys.toSet(), {for (final m in kSportMoods) m.id});
      for (final m in kSportMoods) {
        expect(kSportFuel[m.id] == SportFuel.recovery, m.isRecovery,
            reason: m.id);
      }
    });

    test('setiap sukan dan waktu ada sekurang-kurangnya sepuluh hidangan', () {
      for (final fuel in SportFuel.values) {
        for (final time in fuel.times) {
          final menu = sportMenu((fuel: fuel, time: time), const FoodLimits());
          expect(menu.length, greaterThanOrEqualTo(10),
              reason: '${fuel.name} ${time.name}');
          for (final diet in ['gluten_free', 'dairy_free', 'vegetarian']) {
            expect(
                sportMenu((fuel: fuel, time: time), FoodLimits(diets: {diet})),
                isNotEmpty,
                reason: '${fuel.name} ${time.name} $diet');
          }
        }
      }
    });

    test('hidangan mematuhi peraturan yang ditulis pada skrin', () {
      for (final fuel in SportFuel.values) {
        for (final time in fuel.times) {
          final t = (fuel: fuel, time: time);
          final args = trainingRule(t).args;
          for (final p in sportMenu(t, const FoodLimits())) {
            final d = p.dish;
            expect(d.has, isNot(contains('fried')));
            if (args['p'] case final int least) {
              expect(d.protein, greaterThanOrEqualTo(least), reason: d.id);
            }
            if (args['k'] case final int most) {
              expect(d.calories, lessThanOrEqualTo(most), reason: d.id);
            }
            if (args['c'] case final int carbs) {
              expect(
                  d.carbs,
                  time == FuelTime.after
                      ? greaterThanOrEqualTo(carbs)
                      : lessThanOrEqualTo(carbs),
                  reason: d.id);
            }
            if (time == FuelTime.before) {
              expect(d.fat, lessThanOrEqualTo(10), reason: d.id);
              expect(d.has, isNot(contains('spicy')), reason: d.id);
            }
          }
        }
      }
    });

    test('pantang mengatasi sukan', () {
      const limits = FoodLimits(allergies: {'eggs'}, diets: {'gluten_free'});
      for (final fuel in SportFuel.values) {
        for (final time in fuel.times) {
          for (final p in sportMenu((fuel: fuel, time: time), limits)) {
            expect(p.dish.has.intersection({'egg', 'gluten'}), isEmpty);
          }
        }
      }
    });

    test('waktu ikut pelan hari ini; sesi pemulihan sentiasa hari rehat', () {
      expect(todayFuelTime(resting: false, done: false), FuelTime.before);
      expect(todayFuelTime(resting: false, done: true), FuelTime.after);
      expect(todayFuelTime(resting: true, done: false), FuelTime.rest);
      // Berlatih juga pada hari rehat: badan tetap perlukan makanan selepasnya.
      expect(todayFuelTime(resting: true, done: true), FuelTime.after);
      expect(
          trainingOf('mobilityRecovery', FuelTime.after)!.time, FuelTime.rest);
      expect(trainingOf(null, FuelTime.after), isNull);
      expect(trainingOf('tidak wujud', FuelTime.after), isNull);
    });

    test('nasihat selepas latihan beban mengutamakan hidangan yang sesuai', () {
      const training = (fuel: SportFuel.strength, time: FuelTime.after);
      final a = adviseDishes(
          now: DateTime(2026, 6, 10, 20),
          limits: const FoodLimits(),
          caloriesTarget: 2200,
          caloriesEaten: 1500,
          proteinTarget: 140,
          proteinEaten: 90,
          training: training);
      for (final p in a.picks) {
        expect(suitsTraining(p.dish, training), isTrue, reason: p.dish.id);
        expect(p.reasons.first.key, 'coachWhyAfter');
      }
    });

    test('pelan mingguan membezakan hari latihan dan hari rehat', () {
      final now = DateTime(2026, 6, 8, 7); // Isnin
      const training = {1, 3, 5};
      Training? at(DateTime day, String slot) => trainingOf(
          'muscleGain',
          !training.contains(day.weekday)
              ? FuelTime.rest
              : slot == 'dinner'
                  ? FuelTime.after
                  : FuelTime.before);
      var suited = 0, all = 0, plain = 0;
      for (var seed = 0; seed < 6; seed++) {
        for (final on in [true, false]) {
          final week = planDishWeek(
              now: now,
              limits: const FoodLimits(),
              caloriesTarget: 2200,
              proteinTarget: 140,
              seed: seed,
              trainingAt: on ? at : null);
          for (final (i, day) in week.indexed) {
            final date = DateTime(now.year, now.month, now.day + i);
            final ok = suitsTraining(day['dinner']!, at(date, 'dinner')!);
            if (on) all++;
            if (ok) on ? suited++ : plain++;
          }
        }
      }
      expect(suited, greaterThan(plain));
      expect(suited / all, greaterThan(0.6));
    });
  });

  group('Skrin', () {
    testWidgets('bermula dengan sukan pengguna dan nasihat makannya',
        (tester) async {
      final l = AppLocalizations(const Locale('ms'));
      await _open(tester);
      expect(find.text(l.t(sportMoodById('marathonBase').foodFocusKey)),
          findsOneWidget);
      expect(find.text(l.t('smFullMeal'), skipOffstage: false), findsOneWidget);
      expect(find.text(l.t('dietNoneYet')), findsOneWidget);
      expect(find.text('Pilih diet'), findsOneWidget);
    });

    testWidgets('selepas latihan siap, menu selepas latihan dibuka dahulu',
        (tester) async {
      await _open(tester,
          sport: 'muscleGain',
          today: const DailyMetrics(workoutCompleted: true));
      final chip = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, 'Selepas latihan'));
      expect(chip.selected, isTrue);
      expect(find.textContaining('30 g protein'), findsWidgets);
    });

    testWidgets('sukan lain boleh dilihat dan hari rehat boleh dipilih',
        (tester) async {
      await _open(tester);
      await tester.tap(find.byIcon(Icons.expand_more));
      await tester.pumpAndSettle();
      final l = AppLocalizations(const Locale('ms'));
      final fighter = l.t(sportMoodById('fighterCamp').titleKey);
      // Cari dalam bahasa Inggeris walaupun app dalam bahasa Melayu.
      await tester.enterText(find.byType(TextField), 'fighter');
      await tester.pumpAndSettle();
      await tester.tap(find.text(fighter));
      await tester.pumpAndSettle();
      expect(find.text(fighter), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Hari rehat'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hidangan seimbang:'), findsOneWidget);
    });

    testWidgets('tanpa sukan, pengguna diminta memilih dahulu', (tester) async {
      await _open(tester, sport: null);
      expect(find.text('Pilih sukan'), findsOneWidget);
      expect(find.byType(DishTile), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('diet dinyatakan bersama peringatan, dan boleh ditukar',
        (tester) async {
      await _open(tester,
          limits:
              const FoodLimits(diets: {'gluten_free', 'diabetic_friendly'}));
      expect(find.text('Mengikut diet anda: Bebas gluten, Mesra diabetik'),
          findsOneWidget);
      expect(find.textContaining('kiub pati'), findsOneWidget);
      expect(find.textContaining('nasihat doktor'), findsOneWidget);
      expect(find.text(kAllergyDisclaimer['ms']!), findsOneWidget);
      await _tap(tester, find.text('Tukar diet'));
      expect(find.text('halaman diet'), findsOneWidget);
    });

    testWidgets('tiada yang sesuai: diberitahu dengan jujur', (tester) async {
      await _open(tester, limits: const FoodLimits(diets: {'keto'}));
      expect(find.textContaining('Tiada hidangan dalam senarai kami'),
          findsOneWidget);
      expect(find.byType(DishTile), findsNothing);
    });

    testWidgets('"Saya makan ini" merekod hidangan itu', (tester) async {
      final fit = await _open(tester);
      final first = sportMenu(
              (fuel: SportFuel.endurance, time: FuelTime.before),
              const FoodLimits())
          .firstWhere((p) => p.dish.calories >= kSnackCalories);
      await _tap(tester, find.byTooltip('Saya makan ini').first);
      expect(fit.eaten, [first.dish.id]);
    });

    testWidgets('senarai panjang dibuka 20 hidangan setiap kali',
        (tester) async {
      await _open(tester, sport: 'restDayNutrition');
      int tiles() =>
          find.byType(DishTile, skipOffstage: false).evaluate().length;
      expect(tiles(), lessThanOrEqualTo(4));
      final before = tiles();
      await _tap(tester, find.text('Tunjuk 20 lagi'));
      expect(tiles(), before + 20);
      expect(find.text('Tunjuk 20 lagi', skipOffstage: false), findsOneWidget);
    });

    testWidgets('bukan Pro: satu contoh, kemudian langganan', (tester) async {
      await _open(tester, plan: PlanTier.free, sport: 'muscleGain');
      expect(
          find.byTooltip('Saya makan ini', skipOffstage: false), findsNothing);
      await _tap(tester, find.textContaining('hidangan lagi dengan Pro'));
      expect(find.text('halaman langganan'), findsOneWidget);
    });

    for (final (size, scale) in [
      (const Size(320, 640), 1.0),
      (const Size(360, 720), 1.3),
      (const Size(412, 915), 1.0),
    ]) {
      for (final language in ['ms', 'en', 'zh', 'ta']) {
        for (final dark in [false, true]) {
          final tag = '$language ${size.width.toInt()} @$scale '
              '${dark ? 'gelap' : 'terang'}';
          testWidgets('muat tanpa terkeluar $tag', (tester) async {
            await _open(tester,
                language: language,
                size: size,
                scale: scale,
                dark: dark,
                limits: const FoodLimits(
                    diets: {'dairy_free', 'low_sodium', 'balanced'}));
            final l = AppLocalizations(Locale(language));
            for (final key in ['smBefore', 'smAfter', 'smRest']) {
              await _tap(tester, find.widgetWithText(ChoiceChip, l.t(key)));
              await tester.scrollUntilVisible(find.text(l.t('smEstimate')), 300,
                  scrollable: find.byType(Scrollable).first);
              expect(tester.takeException(), isNull, reason: '$tag $key');
              await tester.drag(
                  find.byType(Scrollable).first, const Offset(0, 6000));
              await tester.pumpAndSettle();
            }
            await tester.tap(find.byIcon(Icons.expand_more));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$tag senarai');
          });
        }
      }
    }
  });
}
