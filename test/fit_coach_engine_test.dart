import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:makan_mana/app/localization/app_localizations.dart';
import 'package:makan_mana/features/coach/coach_text.dart';
import 'package:makan_mana/features/coach/dish_advisor.dart';
import 'package:makan_mana/features/coach/dishes.dart';
import 'package:makan_mana/features/fit/fit_advice.dart';
import 'package:makan_mana/features/fit/fit_models.dart';
import 'package:makan_mana/features/fit/fit_service.dart';
import 'package:makan_mana/features/fit/sport_mood_display.dart';
import 'package:makan_mana/features/fit/sport_moods_data.dart';
import 'package:makan_mana/features/fit/workout_dose.dart';
import 'package:makan_mana/features/fit/workout_engine.dart';
import 'package:makan_mana/features/fit/workout_moves.dart';
import 'package:makan_mana/models/place_summary.dart';

final _today = DateTime(2026, 7, 15); // Rabu

const _base = FitnessProfile(
  heightCm: 170,
  weightKg: 70,
  age: 28,
  gender: 'male',
  mainGoal: 'fatLoss',
  fitnessLevel: 'intermediate',
  preferredTrainingDays: kTrainingDays,
  sessionDurationMinutes: 60,
  selectedSportMood: 'fighterCamp',
);

WorkoutRecord _done(int daysAgo,
        {String feedback = 'done',
        String status = 'completed',
        String intensity = 'medium'}) =>
    WorkoutRecord(
      day: DateTime(_today.year, _today.month, _today.day - daysAgo),
      status: status,
      feedback: feedback,
      intensity: intensity,
    );

DailyPlan _plan(FitnessProfile p,
        {List<WorkoutRecord> history = const [], bool anyway = false}) =>
    buildDailyPlan(p, day: _today, history: history, trainAnyway: anyway);

List<String> _keys(DailyPlan p) => [for (final a in p.adjustments) a.key];

double _minutes(DailyPlan p) =>
    p.main.fold(0.0, (s, b) => s + (b.dose?.minutes ?? 0));

void main() {
  group('Gerakan', () {
    test('setiap blok dalam semua mood ada maklumat beban', () {
      for (final m in kSportMoods) {
        for (final b in m.mainWork) {
          expect(kMoves, contains(b.id), reason: '${m.id}/${b.id}');
        }
      }
      for (final list in kSwapOrder.values) {
        for (final s in list) {
          expect(kSwaps, contains(s));
          expect(kMoves, contains(s));
        }
      }
    });

    test('dos sama dibaca, dan boleh ditulis semula, dalam empat bahasa', () {
      final blocks = [
        for (final m in kSportMoods) ...m.mainWork,
        ...kSwaps.values,
      ];
      var adjustable = 0;
      for (final code in ['ms', 'en', 'zh', 'ta']) {
        final l = AppLocalizations(Locale(code));
        for (final b in blocks) {
          final dose = WorkoutDose.parse(b.detail);
          final text = resolveWorkoutBlockDetail(l, b);
          expect(text, isNot(b.detailKey), reason: '$code ${b.id}');
          // Dos asal tidak mengubah apa-apa.
          expect(dose.apply(text), text, reason: '$code ${b.id}');
          if (!dose.adjustable) continue;
          adjustable++;
          expect(dose.minutes, inInclusiveRange(1, 120),
              reason: '${b.id} ${b.detail}');
          final more = dose.sets > 0
              ? dose.copyWith(sets: 7)
              : dose.copyWith(amount: 77);
          final out = more.apply(text);
          expect(out, contains(dose.sets > 0 ? '7' : '77'),
              reason: '$code ${b.id}: $text -> $out');
        }
      }
      expect(adjustable, greaterThan(300));
    });
  });

  group('Pelan harian', () {
    test('ikut hari yang dipilih, dan "berlatih juga" membukanya', () {
      final p = _base.copyWith(preferredTrainingDays: ['mon', 'fri']);
      expect(_plan(p).isRestDay, isTrue);
      final anyway = _plan(p, anyway: true);
      expect(anyway.isRestDay, isFalse);
      expect(anyway.moodId, 'fighterCamp');
      // Tanpa pilihan: disebar ikut bilangan hari seminggu.
      expect(trainingWeekdays(_base.copyWith(
              preferredTrainingDays: [], trainingDaysPerWeek: 2)),
          {2, 5});
    });

    test('kecederaan lutut: tiada gerakan yang menekan lutut', () {
      for (final mood in kSportMoods) {
        if (mood.id == 'restDayNutrition') continue;
        final plan = _plan(_base.copyWith(
            injuries: ['knee'], selectedSportMood: mood.id));
        expect(plan.main, isNotEmpty, reason: mood.id);
        for (final b in plan.main) {
          expect(kMoves[b.id]!.strains, isNot(contains('knee')),
              reason: '${mood.id}/${b.id}');
        }
        expect(plan.intensity, isNot('high'), reason: mood.id);
      }
    });

    test('setiap gabungan dua kecederaan masih memberi sesi yang selamat', () {
      for (final a in kInjuryAreas) {
        for (final b in kInjuryAreas) {
          for (final mood in kSportMoods) {
            final plan = _plan(
                _base.copyWith(
                    injuries: [a, b],
                    medicalConditions: ['heart'],
                    trainingAccess: ['home'],
                    selectedSportMood: mood.id),
                anyway: true);
            for (final block in plan.main) {
              final strains = kMoves[block.id]!.strains;
              expect(strains.intersection({a, b, 'impact', 'hard', 'heavy'}),
                  isEmpty,
                  reason: '${mood.id}/${block.id} dengan $a + $b');
            }
            expect(plan.main, isNotEmpty, reason: '${mood.id} $a+$b');
          }
        }
      }
    });

    test('di rumah tanpa alat: gerakan gim ditukar dan diterangkan', () {
      final gym = _plan(_base.copyWith(
          selectedSportMood: 'strengthDay', trainingAccess: ['gym']));
      final home = _plan(_base.copyWith(
          selectedSportMood: 'strengthDay', trainingAccess: ['home']));
      expect(gym.main.any((b) => kMoves[b.id]!.needs == 'gym'), isTrue);
      expect(home.main.any((b) => kMoves[b.id]!.needs != null), isFalse);
      expect(_keys(home), contains('coachPlanTools'));
      // Belum dijawab: jangan andaikan tiada alat.
      final unknown = _plan(_base.copyWith(
          selectedSportMood: 'strengthDay', trainingAccess: []));
      expect(_keys(unknown), isNot(contains('coachPlanTools')));
    });

    test('pemula dan bawah 16 tahun tidak diberi angkatan berat', () {
      for (final p in [
        _base.copyWith(fitnessLevel: 'beginner'),
        _base.copyWith(age: 15),
      ]) {
        for (final mood in kSportMoods) {
          final plan = _plan(p.copyWith(selectedSportMood: mood.id));
          expect(plan.main.any((b) => kMoves[b.id]!.strains.contains('heavy')),
              isFalse,
              reason: mood.id);
        }
      }
    });

    test('maklum balas mengubah sesi seterusnya', () {
      final normal = _plan(_base, history: [_done(2)]);
      final easy = _plan(_base, history: [
        _done(2, feedback: 'tooEasy'),
        _done(4, feedback: 'tooEasy'),
      ]);
      final hard = _plan(_base, history: [
        _done(2, feedback: 'tooHard'),
        _done(4, feedback: 'tooHard'),
      ]);
      expect(_minutes(easy), greaterThan(_minutes(normal)));
      expect(_minutes(hard), lessThan(_minutes(normal)));
      expect(_keys(easy), contains('coachPlanHarder'));
      expect(_keys(hard), contains('coachPlanEasier'));
      expect(hard.intensity, isNot('high'));
    });

    test('rasa sakit: pemulihan tiga hari, kemudian tanpa hentakan', () {
      final soon = _plan(_base,
          history: [_done(1, feedback: 'pain', status: 'skipped')]);
      expect(soon.moodId, 'mobilityRecovery');
      expect(_keys(soon), contains('coachPlanPain'));
      final later = _plan(_base,
          history: [_done(6, feedback: 'pain', status: 'skipped')]);
      expect(later.moodId, 'fighterCamp');
      for (final b in later.main) {
        expect(kMoves[b.id]!.strains, isNot(contains('impact')));
      }
      expect(
          loadStep([_done(20, feedback: 'pain', status: 'skipped')], _today),
          lessThan(0));
    });

    test('tiada masa kali lepas: sesi 20 minit', () {
      final plan = _plan(_base,
          history: [_done(1, feedback: 'noTime', status: 'skipped')]);
      expect(plan.durationMinutes, lessThanOrEqualTo(25));
      expect(_keys(plan), contains('coachPlanShort'));
    });

    test('lama tidak berlatih: mula semula dengan ringan', () {
      final plan = _plan(_base, history: [_done(20)]);
      expect(plan.adjustments, contains(const CoachText('coachPlanReturn', {'n': 20})));
      expect(_minutes(plan), lessThan(_minutes(_plan(_base, history: [_done(2)]))));
    });

    test('minit yang ditunjuk sama dengan isi sesi dan muat masa pengguna', () {
      for (final limit in [20, 30, 45, 60, 90]) {
        for (final level in ['beginner', 'intermediate', 'athlete']) {
          for (final mood in kSportMoods) {
            final plan = _plan(_base.copyWith(
                sessionDurationMinutes: limit,
                fitnessLevel: level,
                selectedSportMood: mood.id));
            if (plan.isRestDay) continue;
            final name = '$limit/$level/${mood.id}';
            final fixed = [...plan.warmup, ...plan.cooldown].length;
            expect(plan.durationMinutes, lessThanOrEqualTo(limit + 5),
                reason: name);
            // Pemanasan dan penyejukan paling banyak 14 minit.
            expect((plan.durationMinutes - _minutes(plan)).abs(),
                lessThanOrEqualTo(fixed == 0 ? 3 : 17),
                reason: name);
            expect(plan.main, isNotEmpty, reason: name);
          }
        }
      }
    });
  });

  group('Sasaran makanan', () {
    test('bawah 18, mengandung, kurus atau sudah capai: tiada defisit', () {
      final adult = NutritionTargets.fromProfile(_base);
      final kept = NutritionTargets.fromProfile(
          _base.copyWith(mainGoal: 'healthyLifestyle'));
      expect(adult.calories, kept.calories - 400);
      expect(adult.cautions, isEmpty);

      for (final (p, key) in [
        (_base.copyWith(age: 15), 'fitSafeYoung'),
        (
          _base.copyWith(gender: 'female', medicalConditions: ['pregnancy']),
          'fitSafePregnant'
        ),
        (_base.copyWith(weightKg: 50), 'fitSafeUnderweight'),
        (_base.copyWith(targetWeightKg: () => 72), 'fitSafeReached'),
      ]) {
        final t = NutritionTargets.fromProfile(p);
        final same = NutritionTargets.fromProfile(
            p.copyWith(mainGoal: 'healthyLifestyle'));
        expect(t.calories, same.calories, reason: key);
        expect(t.cautions.map((c) => c.key), contains(key));
      }
    });

    test('kalori tidak pernah di bawah keperluan asas badan', () {
      for (final h in [120.0, 150.0, 170.0, 200.0]) {
        for (final w in [30.0, 45.0, 70.0, 120.0, 250.0]) {
          for (final age in [12, 17, 18, 40, 80]) {
            for (final gender in ['male', 'female']) {
              final p = FitnessProfile(
                heightCm: h,
                weightKg: w,
                age: age,
                gender: gender,
                mainGoal: 'fatLoss',
                fitnessLevel: 'beginner',
                trainingDaysPerWeek: 1,
              );
              final t = NutritionTargets.fromProfile(p, trainingDay: false);
              final bmr = age < 18
                  ? (gender == 'female'
                      ? 13.384 * w + 692.6
                      : 17.686 * w + 658.2)
                  : 10 * w + 6.25 * h - 5 * age + (gender == 'female' ? -161 : 5);
              expect(t.calories, greaterThanOrEqualTo(bmr.floor()));
              expect(t.proteinG, lessThanOrEqualTo(320));
              expect(t.waterMl, inInclusiveRange(1500, 4000));
            }
          }
        }
      }
    });

    test('buah pinggang: protein dihadkan dan pengguna diberitahu', () {
      final t = NutritionTargets.fromProfile(_base.copyWith(
          mainGoal: 'muscleGain', medicalConditions: ['kidney']));
      expect(t.proteinG, 56);
      expect(t.cautions, contains(const CoachText('fitSafeCondition')));
    });
  });

  group('Skor', () {
    final t = NutritionTargets.fromProfile(_base);

    test('sasaran langkah 0 tidak merosakkan skrin', () {
      expect(const DailyMetrics().fitScore(t, 0), 20);
    });

    test('hari rehat yang sempurna boleh mencapai 100', () {
      final m = DailyMetrics(
        caloriesIn: t.calories,
        proteinG: t.proteinG,
        waterMl: t.waterMl,
        steps: 8000,
        mealCount: 3,
        healthyMealCount: 3,
      );
      expect(m.fitScore(t, 8000), 80);
      expect(m.fitScore(t, 8000, restDay: true), 100);
    });

    test('minuman tidak dikira sebagai hidangan; batal menolak yang sama', () {
      expect(
          FitService.mealTotals({
            'caloriesEstimate': 180,
            'proteinEstimate': 4,
            'carbsEstimate': 32,
            'fatEstimate': 4,
            'isDrink': true,
            'isHealthy': false,
            'sugaryDrink': true,
          }),
          {
            'caloriesIn': 180,
            'protein': 4,
            'carbs': 32,
            'fat': 4,
            'sugaryDrinkCount': 1,
          });
      // Rekod imbasan foto dengan makro yang tidak diketahui (null).
      expect(
          FitService.mealTotals({
            'caloriesEstimate': 500,
            'proteinEstimate': null,
            'isHealthy': true,
          }),
          {'caloriesIn': 500, 'mealCount': 1, 'healthyMealCount': 1});
    });
  });

  group('Nasihat', () {
    final t = NutritionTargets.fromProfile(_base);
    final plan = _plan(_base);
    FitNudge at(int hour, DailyMetrics m, {DailyPlan? p}) => fitNudge(
          profile: _base,
          targets: t,
          today: m,
          now: DateTime(2026, 7, 15, hour),
          score: m.fitScore(t, _base.stepTarget),
          plan: p ?? plan,
        );

    test('satu perkara paling tertinggal, ikut waktu', () {
      expect(at(8, const DailyMetrics()).text.key, 'fitDoStart');
      expect(at(13, const DailyMetrics(waterMl: 900)).action, FitAction.logMeal);
      expect(at(18, const DailyMetrics(mealCount: 2)).action, FitAction.workout);
      expect(
          at(14, const DailyMetrics(mealCount: 1, caloriesIn: 600, waterMl: 100))
              .action,
          FitAction.logWater);
      expect(
          at(20, DailyMetrics(mealCount: 4, caloriesIn: t.calories * 2, workoutCompleted: true))
              .text
              .key,
          'fitDoOver');
      // Sudah berlatih: jangan suruh berlatih lagi.
      expect(
          at(18, const DailyMetrics(mealCount: 1, workoutCompleted: true)).action,
          isNot(FitAction.workout));
    });
  });

  group('Minggu', () {
    final t = NutritionTargets.fromProfile(_base);
    // Rabu: Isnin dan Selasa sudah lalu.
    FitWeek week(List<DailyMetrics> days, {List<DailyMetrics>? last}) =>
        buildFitWeek(
          profile: _base.copyWith(preferredTrainingDays: ['mon', 'tue', 'fri']),
          targets: t,
          now: DateTime(2026, 7, 15, 20),
          thisWeek: [
            for (final (i, m) in days.indexed) (DateTime(2026, 7, 13 + i), m)
          ],
          lastWeek: [
            for (final (i, m) in (last ?? const <DailyMetrics>[]).indexed)
              (DateTime(2026, 7, 6 + i), m)
          ],
        );

    test('purata hanya daripada hari yang direkod', () {
      final w = week(const [
        DailyMetrics(caloriesIn: 2000, steps: 9000, mealCount: 3),
        DailyMetrics(),
        DailyMetrics(caloriesIn: 1000, mealCount: 1),
      ]);
      expect(w.averageCalories, 1500);
      expect(w.averageSteps, 9000);
      expect((w.dataDays, w.foodDays, w.stepDays), (2, 2, 1));
      expect(w.comparison, isNull);
      expect(w.toReport()['stepsTracked'], isTrue);
    });

    test('kosong: tiada nombor rekaan dan tiada nasihat rekaan', () {
      final w = week(const [DailyMetrics(), DailyMetrics(), DailyMetrics()]);
      expect(w.summary, const CoachText('fitWeekNone'));
      expect(w.tips, isEmpty);
      expect(w.toReport()['hasActivity'], isFalse);
    });

    test('ketinggalan dibanding jadual sendiri, dan dengan minggu lepas', () {
      final behind = week(const [
        DailyMetrics(steps: 5000),
        DailyMetrics(steps: 5000),
        DailyMetrics(steps: 5000),
      ], last: const [
        DailyMetrics(workoutCompleted: true, steps: 8000),
        DailyMetrics(workoutCompleted: true, steps: 6000),
      ]);
      expect(behind.summary, const CoachText('fitWeekBehind', {'a': 0, 'b': 3}));
      expect(behind.comparison,
          const CoachText('fitWeekBefore', {'a': 2, 'b': '7,000'}));
      expect(behind.tips.first,
          const CoachText('fitWeekTipTraining', {'n': 3}));
      final ok = week(const [
        DailyMetrics(workoutCompleted: true),
        DailyMetrics(workoutCompleted: true),
        DailyMetrics(),
      ]);
      expect(ok.summary.key, 'fitWeekOnTrack');
    });
  });

  group('Cadangan makanan', () {
    PlaceSummary shop(String id, {bool open = true}) => PlaceSummary(
          placeId: id,
          name: 'Kedai $id',
          cuisine: 'Thai',
          priceLevel: 1,
          distanceKm: 0.8,
          rating: 0,
          isOpen: open,
          address: '',
          emoji: '',
          matchReasonKeys: const [],
          matchScore: 0,
          userRatingCount: 0,
        );

    test('alahan dan diet ditapis pada setiap waktu makan', () {
      for (var hour = 0; hour < 24; hour++) {
        for (final (limits, banned) in [
          (const FoodLimits(allergies: {'shrimp'}), {'shellfish'}),
          (const FoodLimits(allergies: {'eggs', 'peanuts'}), {'egg', 'nuts'}),
          (const FoodLimits(diets: {'vegan'}), {'meat', 'fish', 'egg', 'dairy'}),
          (const FoodLimits(dislikes: {'fish'}), {'fish'}),
        ]) {
          final a = adviseDishes(
              now: DateTime(2026, 7, 15, hour), limits: limits, limit: kAllDishes.length);
          expect(a.picks, isNotEmpty, reason: 'jam $hour $banned');
          for (final p in a.picks) {
            expect(p.dish.has.intersection(banned), isEmpty,
                reason: '${p.dish.id} pada jam $hour');
          }
        }
      }
    });

    test('alahan yang tidak boleh disemak dilaporkan', () {
      final a = adviseDishes(
        now: _today,
        limits: const FoodLimits(allergies: {'sesame', 'eggs'}),
      );
      expect(a.unchecked, {'sesame'});
    });

    test('kedai hanya dipadankan jika buka dan masakannya sama', () {
      final now = DateTime(2026, 7, 15, 12);
      // Satu kedai disebut sekali sahaja, pada hidangan Thai yang teratas.
      List<DishPick> matched(List<CoachShop> shops) => [
            for (final p in adviseDishes(
              now: now,
              limits: const FoodLimits(),
              nearby: shops,
              limit: kAllDishes.length,
            ).picks)
              if (p.shop != null) p
          ];
      final thai = matched([(place: shop('a'), tags: {'thai'})]);
      expect(thai.single.shop!.placeId, 'a');
      expect(thai.single.dish.cuisines, contains('thai'));
      expect(matched([(place: shop('a', open: false), tags: {'thai'})]), isEmpty);
      final western = matched([(place: shop('a'), tags: {'western'})]);
      expect(western.single.dish.cuisines, contains('western'));
    });

    test('kurang protein: hidangan berprotein di atas; jimat: lebih murah', () {
      final now = DateTime(2026, 7, 15, 12);
      final protein = adviseDishes(
        now: now,
        limits: const FoodLimits(),
        caloriesTarget: 2200,
        caloriesEaten: 500,
        proteinTarget: 130,
        proteinEaten: 10,
      );
      expect(protein.picks.first.dish.protein, greaterThanOrEqualTo(30));
      final cheap =
          adviseDishes(now: now, limits: const FoodLimits(), cheaper: true);
      final normal = adviseDishes(now: now, limits: const FoodLimits());
      int cost(DishAdvice a) => a.picks.fold(0, (s, p) => s + p.dish.price);
      expect(cost(cheap), lessThan(cost(normal)));
    });

    test('nama hidangan unik dan lengkap dalam empat bahasa', () {
      final all = [...kAllDishes, for (final d in kDrinks) d.drink];
      expect({for (final d in all) d.id}, hasLength(all.length));
      expect({for (final d in all) d.canonicalName}, hasLength(all.length));
      for (final d in all) {
        expect(d.names, hasLength(4));
        expect(dishByName(d.canonicalName), same(d));
      }
    });
  });

  test('menyimpan borang mengekalkan medan yang tidak ditanya', () {
    const old = FitnessProfile(
      heightCm: 170,
      weightKg: 70,
      age: 28,
      gender: 'male',
      mainGoal: 'fatLoss',
      fitnessLevel: 'beginner',
      waistCm: 82,
      allergies: ['udang'],
      foodDislikes: ['peria'],
      injuries: ['knee'],
      targetWeightKg: 65,
    );
    final saved = old.copyWith(weightKg: 69).toMap();
    expect(saved['weightKg'], 69);
    expect(saved['waistCm'], 82);
    expect(saved['allergies'], ['udang']);
    expect(saved['foodDislikes'], ['peria']);
    expect(saved['injuries'], ['knee']);
    expect(saved['targetWeightKg'], 65);
    expect(old.copyWith(targetWeightKg: () => null).toMap()['targetWeightKg'],
        isNull);
  });

  test('hidangan seimbang hanya dinilai jika nombornya cukup', () {
    expect(looksBalanced(calories: 0), isNull);
    expect(looksBalanced(calories: 600), isNull);
    expect(looksBalanced(calories: 600, protein: 35, fat: 18), isTrue);
    expect(looksBalanced(calories: 900, protein: 20, fat: 50), isFalse);
  });
}
