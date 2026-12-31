import 'dart:math';

import 'coach_text.dart';
import 'dishes.dart';

/// Bila hidangan itu dimakan berbanding latihan.
enum FuelTime {
  before('coachWhyBefore'),
  after('coachWhyAfter'),
  rest('coachWhyRest');

  const FuelTime(this.reasonKey);

  final String reasonKey;
}

/// Keperluan makan sesuatu jenis latihan.
enum SportFuel {
  /// Sesi panjang: karbohidrat paling penting.
  endurance,

  /// Pecut, tempur dan permainan: karbohidrat bersama protein.
  mixed,

  /// Beban: protein paling penting.
  strength,

  /// Turun lemak dan sesi pendek: protein tanpa kalori berlebihan.
  light,

  /// Regangan dan hari rehat.
  recovery;

  /// Sesi pemulihan tidak perlukan makanan sebelum atau selepas yang khas.
  List<FuelTime> get times =>
      this == recovery ? const [FuelTime.rest] : FuelTime.values;
}

/// Jenis latihan bagi setiap Sport Mood (ID stabil dalam sport_moods_data).
const Map<String, SportFuel> kSportFuel = {
  'fighterCamp': SportFuel.mixed,
  'boxingConditioning': SportFuel.mixed,
  'muayThai': SportFuel.mixed,
  'mmaHybrid': SportFuel.mixed,
  'selfDefence': SportFuel.light,
  'easyRun': SportFuel.light,
  'speedRun': SportFuel.mixed,
  'prep5km': SportFuel.mixed,
  'prep10km': SportFuel.endurance,
  'trailRun': SportFuel.endurance,
  'marathonBase': SportFuel.endurance,
  'muscleGain': SportFuel.strength,
  'fatLoss': SportFuel.light,
  'bodyRecomp': SportFuel.strength,
  'strengthDay': SportFuel.strength,
  'upperBody': SportFuel.strength,
  'lowerBody': SportFuel.strength,
  'coreAbs': SportFuel.light,
  'homeWorkout': SportFuel.light,
  'busy20min': SportFuel.light,
  'footballMatchday': SportFuel.endurance,
  'badmintonAgility': SportFuel.mixed,
  'basketballEnergy': SportFuel.mixed,
  'tennisMode': SportFuel.mixed,
  'cyclistEndurance': SportFuel.endurance,
  'swimmerMode': SportFuel.mixed,
  'hikingMode': SportFuel.endurance,
  'courtGame': SportFuel.mixed,
  'mobilityRecovery': SportFuel.recovery,
  'restDayNutrition': SportFuel.recovery,
  'silat': SportFuel.mixed,
  'taekwondo': SportFuel.mixed,
  'karate': SportFuel.mixed,
  'judoGrappling': SportFuel.mixed,
  'briskWalk': SportFuel.light,
  'triathlon': SportFuel.endurance,
  'crossTraining': SportFuel.mixed,
  'hiitCircuit': SportFuel.light,
  'calisthenics': SportFuel.strength,
  'futsal': SportFuel.mixed,
  'sepakTakraw': SportFuel.mixed,
  'netball': SportFuel.mixed,
  'volleyball': SportFuel.mixed,
  'fieldHockey': SportFuel.endurance,
  'rugby': SportFuel.mixed,
  'cricket': SportFuel.mixed,
  'golf': SportFuel.light,
  'bowling': SportFuel.light,
  'archery': SportFuel.light,
  'squash': SportFuel.mixed,
  'tableTennis': SportFuel.light,
  'pickleball': SportFuel.light,
  'padel': SportFuel.mixed,
  'yogaFlow': SportFuel.light,
  'pilates': SportFuel.light,
  'danceFitness': SportFuel.light,
  'taiChi': SportFuel.light,
  'rockClimbing': SportFuel.strength,
  'kayaking': SportFuel.endurance,
  'mountainBiking': SportFuel.endurance,
};

typedef Training = ({SportFuel fuel, FuelTime time});

/// Waktu makan yang sesuai sekarang, ikut pelan latihan hari ini.
FuelTime todayFuelTime({required bool resting, required bool done}) => done
    ? FuelTime.after
    : resting
        ? FuelTime.rest
        : FuelTime.before;

/// Latihan untuk disesuaikan dengan makanan; null jika sukan belum dipilih.
/// Sesi pemulihan sentiasa makan seperti hari rehat.
Training? trainingOf(String? sportId, FuelTime time) {
  final fuel = kSportFuel[sportId];
  if (fuel == null) return null;
  return (fuel: fuel, time: fuel.times.contains(time) ? time : FuelTime.rest);
}

/// Sekurang-kurangnya sebanyak ini selepas latihan (g). Latihan ringan dan
/// pemulihan tidak perlukan karbohidrat tambahan.
const _after = {
  SportFuel.endurance: (protein: 20, carbs: 50),
  SportFuel.mixed: (protein: 20, carbs: 35),
  SportFuel.strength: (protein: 30, carbs: 20),
};
const _afterLight = (protein: 20, calories: 500);

({int protein, int carbs}) _rest(SportFuel fuel) => (
      protein: fuel == SportFuel.strength ? 25 : 18,
      carbs: fuel == SportFuel.endurance ? 70 : 60,
    );

/// Sebelum latihan: di bawah ini ialah snek, selebihnya hidangan penuh.
const kSnackCalories = 250;

/// Sesuai untuk dimakan pada waktu itu, daripada nombor hidangan sendiri.
///
/// Sebelum: kebanyakannya karbohidrat, rendah lemak, tidak pedas atau
/// bergoreng, dan tidak terlalu besar, supaya perut selesa semasa bergerak.
/// Selepas: 20 hingga 40 g protein ialah dos biasa dalam panduan pemakanan
/// sukan; 20 g dijadikan paling kurang, dan 30 g untuk latihan beban.
/// Hari rehat: seimbang, protein kekal, karbohidrat sederhana.
bool suitsTraining(Dish d, Training t) {
  if (d.has.contains('fried')) return false;
  switch (t.time) {
    case FuelTime.before:
      return !d.has.contains('spicy') &&
          d.carbs * 4 >= d.calories * 0.5 &&
          d.fat <= 10 &&
          d.calories <=
              switch (t.fuel) {
                SportFuel.endurance => 500,
                SportFuel.light || SportFuel.recovery => 350,
                _ => 450,
              };
    case FuelTime.after:
      if (t.fuel == SportFuel.recovery) return false;
      final need = _after[t.fuel];
      return need == null
          ? d.protein >= _afterLight.protein &&
              d.calories <= _afterLight.calories
          : d.protein >= need.protein && d.carbs >= need.carbs;
    case FuelTime.rest:
      final (:protein, :carbs) = _rest(t.fuel);
      return d.balanced && d.protein >= protein && d.carbs <= carbs;
  }
}

/// Peraturan di atas dalam ayat, dengan nombor yang sama.
CoachText trainingRule(Training t) {
  switch (t.time) {
    case FuelTime.before:
      return const CoachText('smRuleBefore');
    case FuelTime.after:
      final need = _after[t.fuel];
      return need == null
          ? CoachText('smRuleAfterLight', {
              'p': _afterLight.protein,
              'k': _afterLight.calories,
            })
          : CoachText('smRuleAfter', {'p': need.protein, 'c': need.carbs});
    case FuelTime.rest:
      final (:protein, :carbs) = _rest(t.fuel);
      return CoachText('smRuleRest', {'p': protein, 'c': carbs});
  }
}

/// Untuk menyusun hidangan yang sudah sesuai: lebih tinggi, lebih utama.
double trainingWorth(Dish d, Training t) => switch (t.time) {
      // Sesi panjang perlukan lebih banyak karbohidrat, bukan sekadar buah.
      FuelTime.before => t.fuel == SportFuel.endurance
          ? d.carbs - d.fat * 2.0
          : d.carbs * 4 / d.calories * 100 - d.fat * 2,
      FuelTime.after => switch (t.fuel) {
          SportFuel.endurance => d.carbs + d.protein.toDouble(),
          SportFuel.mixed =>
            d.protein * 1.5 + d.carbs * 0.5 - d.fat - d.calories / 40,
          _ => d.protein * 2 - d.fat - d.calories / 50,
        },
      // Pinggan yang terlalu kecil bukan hidangan penuh, walaupun kaya protein.
      FuelTime.rest =>
        d.protein * 400 / d.calories - max(0, 380 - d.calories) / 3,
    };
