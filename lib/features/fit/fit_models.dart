/// MakanMana V3 - Fit Coach data models.
/// Semua model ringan (Map-based Firestore) - selari dengan corak V1/V2.
library;

import '../coach/coach_text.dart';
import 'workout_dose.dart';

/// Profil kecergasan pengguna: fitness_profiles/{uid}.
class FitnessProfile {
  const FitnessProfile({
    required this.heightCm,
    required this.weightKg,
    required this.age,
    required this.gender,
    required this.mainGoal,
    required this.fitnessLevel,
    this.bodyFatPercentage,
    this.muscleMassKg,
    this.waistCm,
    this.targetWeightKg,
    this.trainingAccess = const [],
    this.injuries = const [],
    this.medicalConditions = const [],
    this.trainingDaysPerWeek = 3,
    this.preferredTrainingDays = const [],
    this.sessionDurationMinutes = 45,
    this.halalPreference = true,
    this.allergies = const [],
    this.foodDislikes = const [],
    this.budgetMin = 8,
    this.budgetMax = 20,
    this.stepTarget = 8000,
    this.waterTargetMl = 2500,
    this.selectedSportMood,
    this.energyFactor = 1,
  });

  final double heightCm;
  final double weightKg;
  final int age;
  final String gender; // male | female
  final String mainGoal;
  final String fitnessLevel; // beginner | intermediate | advanced | athlete
  final double? bodyFatPercentage;
  final double? muscleMassKg;
  final double? waistCm;
  final double? targetWeightKg;
  final List<String> trainingAccess;
  final List<String> injuries;
  final List<String> medicalConditions;
  final int trainingDaysPerWeek;
  final List<String> preferredTrainingDays;
  final int sessionDurationMinutes;
  final bool halalPreference;
  final List<String> allergies;
  final List<String> foodDislikes;
  final int budgetMin;
  final int budgetMax;
  final int stepTarget;
  final int waterTargetMl;
  final String? selectedSportMood;

  /// Pelarasan tenaga daripada rekod pengguna sendiri; 1 = ikut formula.
  final double energyFactor;

  FitnessProfile withEnergyFactor(double factor) =>
      copyWith(energyFactor: factor);

  /// Salinan dengan jawapan borang; medan lain (contohnya ukuran badan)
  /// dikekalkan supaya menyimpan borang tidak memadamnya.
  FitnessProfile copyWith({
    double? heightCm,
    double? weightKg,
    int? age,
    String? gender,
    String? mainGoal,
    String? fitnessLevel,
    double? Function()? targetWeightKg,
    List<String>? trainingAccess,
    List<String>? injuries,
    List<String>? medicalConditions,
    int? trainingDaysPerWeek,
    List<String>? preferredTrainingDays,
    int? sessionDurationMinutes,
    int? budgetMin,
    int? budgetMax,
    int? stepTarget,
    String? selectedSportMood,
    double? energyFactor,
  }) =>
      FitnessProfile(
        heightCm: heightCm ?? this.heightCm,
        weightKg: weightKg ?? this.weightKg,
        age: age ?? this.age,
        gender: gender ?? this.gender,
        mainGoal: mainGoal ?? this.mainGoal,
        fitnessLevel: fitnessLevel ?? this.fitnessLevel,
        bodyFatPercentage: bodyFatPercentage,
        muscleMassKg: muscleMassKg,
        waistCm: waistCm,
        targetWeightKg:
            targetWeightKg == null ? this.targetWeightKg : targetWeightKg(),
        trainingAccess: trainingAccess ?? this.trainingAccess,
        injuries: injuries ?? this.injuries,
        medicalConditions: medicalConditions ?? this.medicalConditions,
        trainingDaysPerWeek: trainingDaysPerWeek ?? this.trainingDaysPerWeek,
        preferredTrainingDays:
            preferredTrainingDays ?? this.preferredTrainingDays,
        sessionDurationMinutes:
            sessionDurationMinutes ?? this.sessionDurationMinutes,
        halalPreference: halalPreference,
        allergies: allergies,
        foodDislikes: foodDislikes,
        budgetMin: budgetMin ?? this.budgetMin,
        budgetMax: budgetMax ?? this.budgetMax,
        stepTarget: stepTarget ?? this.stepTarget,
        waterTargetMl: waterTargetMl,
        selectedSportMood: selectedSportMood ?? this.selectedSportMood,
        energyFactor: energyFactor ?? this.energyFactor,
      );

  Map<String, dynamic> toMap() => {
        'heightCm': heightCm,
        'weightKg': weightKg,
        'age': age,
        'gender': gender,
        'mainGoal': mainGoal,
        'fitnessLevel': fitnessLevel,
        'bodyFatPercentage': bodyFatPercentage,
        'muscleMassKg': muscleMassKg,
        'waistCm': waistCm,
        'targetWeightKg': targetWeightKg,
        'trainingAccess': trainingAccess,
        'injuries': injuries,
        'medicalConditions': medicalConditions,
        'trainingDaysPerWeek': trainingDaysPerWeek,
        'preferredTrainingDays': preferredTrainingDays,
        'sessionDurationMinutes': sessionDurationMinutes,
        'halalPreference': halalPreference,
        'allergies': allergies,
        'foodDislikes': foodDislikes,
        'budgetMin': budgetMin,
        'budgetMax': budgetMax,
        'stepTarget': stepTarget,
        'waterTargetMl': waterTargetMl,
        'selectedSportMood': selectedSportMood,
        'energyFactor': energyFactor,
      };

  static FitnessProfile? fromMap(Map<String, dynamic>? m) {
    if (m == null || m['heightCm'] == null) return null;
    List<String> strList(dynamic v) =>
        (v as List?)?.map((e) => '$e').toList() ?? const [];
    double? d(dynamic v) => (v as num?)?.toDouble();
    return FitnessProfile(
      heightCm: d(m['heightCm']) ?? 170,
      weightKg: d(m['weightKg']) ?? 70,
      age: (m['age'] as num?)?.toInt() ?? 25,
      gender: m['gender'] as String? ?? 'male',
      mainGoal: m['mainGoal'] as String? ?? 'healthyLifestyle',
      fitnessLevel: m['fitnessLevel'] as String? ?? 'beginner',
      bodyFatPercentage: d(m['bodyFatPercentage']),
      muscleMassKg: d(m['muscleMassKg']),
      waistCm: d(m['waistCm']),
      targetWeightKg: d(m['targetWeightKg']),
      trainingAccess: strList(m['trainingAccess']),
      injuries: strList(m['injuries']),
      medicalConditions: strList(m['medicalConditions']),
      trainingDaysPerWeek: (m['trainingDaysPerWeek'] as num?)?.toInt() ?? 3,
      preferredTrainingDays: strList(m['preferredTrainingDays']),
      sessionDurationMinutes:
          (m['sessionDurationMinutes'] as num?)?.toInt() ?? 45,
      halalPreference: m['halalPreference'] as bool? ?? true,
      allergies: strList(m['allergies']),
      foodDislikes: strList(m['foodDislikes']),
      budgetMin: (m['budgetMin'] as num?)?.toInt() ?? 8,
      budgetMax: (m['budgetMax'] as num?)?.toInt() ?? 20,
      stepTarget: (m['stepTarget'] as num?)?.toInt() ?? 8000,
      waterTargetMl: (m['waterTargetMl'] as num?)?.toInt() ?? 2500,
      selectedSportMood: m['selectedSportMood'] as String?,
      energyFactor:
          (d(m['energyFactor']) ?? 1).clamp(kFactorMin, kFactorMax).toDouble(),
    );
  }
}

/// Had pelarasan tenaga daripada rekod pengguna.
const kFactorMin = 0.8, kFactorMax = 1.25;

/// Orang yang sasarannya tidak patut diubah oleh app: bawah 18, mengandung,
/// berat sudah rendah, atau ada penyakit yang doktor beri sasaran sendiri.
bool canLearnTarget(FitnessProfile p) {
  final bmi = p.weightKg / (p.heightCm * p.heightCm / 10000);
  return p.age >= 18 &&
      bmi >= 18.5 &&
      !p.medicalConditions.any(
          const {'pregnancy', 'diabetes', 'kidney', 'heart'}.contains);
}

/// Sasaran nutrisi harian dikira dari profil.
class NutritionTargets {
  const NutritionTargets({
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.waterMl,
    this.cautions = const [],
    this.basal = 0,
    this.activity = 1,
    this.maintenance = 0,
    this.goalChange = 0,
    this.restChange = 0,
  });

  /// Langkah kiraan, untuk diterangkan kepada pengguna: tenaga berehat, faktor
  /// latihan, tenaga sehari, perubahan ikut matlamat dan hari rehat.
  final int basal, maintenance, goalChange, restChange;
  final double activity;

  /// Perubahan berat seminggu yang dijangka jika sasaran ini diikuti.
  double get kgPerWeek => maintenance == 0
      ? 0
      : (calories - restChange - maintenance) * 7 / 7700;

  final int calories;
  final int proteinG;
  final int carbsG;
  final int fatG;
  final int waterMl;

  /// Had keselamatan yang mengubah sasaran ini.
  final List<CoachText> cautions;

  /// Dewasa: Mifflin-St Jeor. Bawah 18: Schofield (10-18 tahun).
  ///
  /// Kalori TIDAK dikurangkan untuk bawah 18 tahun, berat yang sudah rendah,
  /// kehamilan, atau apabila berat sasaran sudah dicapai, dan tidak pernah
  /// lebih rendah daripada keperluan asas badan.
  static NutritionTargets fromProfile(FitnessProfile p,
      {bool trainingDay = true}) {
    final female = p.gender == 'female';
    final young = p.age < 18;
    final m2 = p.heightCm * p.heightCm / 10000;
    final bmi = p.weightKg / m2;
    final conditions = p.medicalConditions.toSet();
    final pregnant = conditions.contains('pregnancy');

    final bmr = young
        ? (female ? 13.384 * p.weightKg + 692.6 : 17.686 * p.weightKg + 658.2)
        : 10 * p.weightKg + 6.25 * p.heightCm - 5 * p.age + (female ? -161 : 5);
    // Faktor aktiviti dari kekerapan latihan.
    final activity = switch (p.trainingDaysPerWeek) {
      <= 1 => 1.3,
      <= 3 => 1.45,
      <= 5 => 1.6,
      _ => 1.72,
    };
    var goal = switch (p.mainGoal) {
      'fatLoss' => -400,
      'leanBody' => -250,
      'bodyRecomp' => -100,
      'muscleGain' => 300,
      _ => 0,
    };
    final cautions = <CoachText>[];
    final under = !young && bmi < 18.5;
    final reached = p.targetWeightKg != null && p.weightKg <= p.targetWeightKg!;
    if (young) {
      cautions.add(const CoachText('fitSafeYoung'));
    } else if (pregnant) {
      cautions.add(const CoachText('fitSafePregnant'));
    } else if (under) {
      cautions.add(const CoachText('fitSafeUnderweight'));
    } else if (goal < 0 && reached) {
      cautions.add(const CoachText('fitSafeReached'));
    }
    if (goal < 0 && (young || pregnant || under || reached)) goal = 0;
    if (conditions.any(const {'diabetes', 'kidney', 'heart'}.contains)) {
      cautions.add(const CoachText('fitSafeCondition'));
    }

    final rest = trainingDay || young || pregnant || under ? 0 : -100;
    final lowest = [bmr, female ? 1200.0 : 1400.0]
        .reduce((a, b) => a > b ? a : b);
    // Dibundarkan kepada 10 kcal: anggaran ini tidak setepat satu kalori.
    final maintenance =
        (bmr * activity * (canLearnTarget(p) ? p.energyFactor : 1) / 10)
                .round() *
            10;
    final calories = ((maintenance + goal + rest)
                    .clamp(lowest, lowest > 4200 ? lowest : 4200.0) /
                10)
            .ceil() *
        10;

    // Protein ikut berat; untuk berat tinggi, ikut berat yang dilaraskan
    // supaya sasarannya munasabah.
    final healthyTop = 25 * m2;
    final weight = p.weightKg <= healthyTop || (young && bmi <= 30)
        ? p.weightKg
        : healthyTop + 0.25 * (p.weightKg - healthyTop);
    var perKg = switch (p.mainGoal) {
      'muscleGain' => 2.0,
      'fatLoss' || 'bodyRecomp' || 'leanBody' => 1.8,
      'fighterFitness' || 'sportPerformance' => 1.7,
      _ => 1.4,
    };
    if (young && perKg > 1.4) perKg = 1.4;
    if (conditions.contains('kidney')) perKg = 0.8;
    final proteinG = (weight * perKg).round();
    final fatG = (calories * 0.25 / 9).round();
    final carbsG =
        ((calories - proteinG * 4 - fatG * 9) / 4).clamp(60, 600).round();
    final waterMl = (weight * 35).clamp(young ? 1500 : 2000, 4000).round();

    return NutritionTargets(
      calories: calories,
      proteinG: proteinG,
      carbsG: carbsG,
      fatG: fatG,
      waterMl: waterMl,
      cautions: cautions,
      basal: bmr.round(),
      activity: activity,
      maintenance: maintenance,
      goalChange: goal,
      restChange: rest,
    );
  }
}

/// Metrik harian: fitness_metrics/{uid_yyyyMMdd}.
class DailyMetrics {
  const DailyMetrics({
    this.caloriesIn = 0,
    this.proteinG = 0,
    this.carbsG = 0,
    this.fatG = 0,
    this.waterMl = 0,
    this.steps = 0,
    this.workoutCompleted = false,
    this.workoutSkipped = false,
    this.mealCount = 0,
    this.healthyMealCount = 0,
    this.sugaryDrinkCount = 0,
    this.removedLogs = const {},
  });

  final int caloriesIn;
  final int proteinG;
  final int carbsG;
  final int fatG;
  final int waterMl;
  final int steps;
  final bool workoutCompleted;
  final bool workoutSkipped;
  final int mealCount;
  final int healthyMealCount;
  final int sugaryDrinkCount;

  /// ID meal_logs yang dibatalkan pengguna. Rekod itu sendiri tidak boleh
  /// dipadam (peraturan pangkalan data), jadi ia disembunyikan di sini.
  final Set<String> removedLogs;

  /// Ada apa-apa yang direkod pada hari ini.
  bool get hasData =>
      caloriesIn > 0 ||
      mealCount > 0 ||
      steps > 0 ||
      waterMl > 0 ||
      sugaryDrinkCount > 0 ||
      workoutCompleted ||
      workoutSkipped;

  static DailyMetrics fromMap(Map<String, dynamic>? m) {
    if (m == null) return const DailyMetrics();
    int i(dynamic v) {
      final n = (v as num?)?.toInt() ?? 0;
      return n < 0 ? 0 : n;
    }

    return DailyMetrics(
      caloriesIn: i(m['caloriesIn']),
      proteinG: i(m['protein']),
      carbsG: i(m['carbs']),
      fatG: i(m['fat']),
      waterMl: i(m['waterMl']),
      steps: i(m['steps']),
      workoutCompleted: m['workoutCompleted'] == true,
      workoutSkipped: m['workoutSkipped'] == true,
      mealCount: i(m['mealCount']),
      healthyMealCount: i(m['healthyMealCount']),
      sugaryDrinkCount: i(m['sugaryDrinkCount']),
      removedLogs: {
        for (final id in (m['removedMealLogs'] as List?) ?? const []) '$id'
      },
    );
  }

  /// Daily Fit Score 0-100. Pada hari rehat tiada latihan untuk disiapkan,
  /// jadi 20 mata latihan dikeluarkan dan markah lain diskala ke 100.
  int fitScore(NutritionTargets t, int stepTarget, {bool restDay = false}) {
    double part(num done, num target) =>
        target <= 0 ? 1 : (done / target).clamp(0, 1).toDouble();
    double score = 0;
    // Langkah (20)
    score += 20 * part(steps, stepTarget);
    // Kalori dekat sasaran (20): penuh jika 85-110%.
    if (caloriesIn > 0) {
      final ratio = caloriesIn / t.calories;
      score += ratio >= 0.85 && ratio <= 1.10
          ? 20
          : ratio >= 0.6 && ratio < 0.85
              ? 12
              : ratio > 1.10 && ratio <= 1.25
                  ? 10
                  : 5;
    }
    // Protein (20), latihan (20), air (10), hidangan seimbang (10)
    score += 20 * part(proteinG, t.proteinG);
    if (workoutCompleted) score += 20;
    score += 10 * part(waterMl, t.waterMl);
    if (mealCount > 0) score += 10 * part(healthyMealCount, mealCount);
    if (restDay && !workoutCompleted) score *= 100 / 80;
    // Penalti
    if (caloriesIn > t.calories * 1.3) score -= 10;
    if (workoutSkipped && !workoutCompleted && !restDay) score -= 10;
    if (sugaryDrinkCount >= 2) score -= 4;
    return score.clamp(0, 100).round();
  }
}

/// Satu blok senaman dalam pelan harian.
///
/// [name] dan [detail] ialah teks kanonik yang stabil - ia kekal sebagai
/// muatan persistence dan TIDAK pernah diterjemah. [nameKey] / [detailKey]
/// ialah medan masa-jalan sahaja untuk paparan; ia sengaja dikecualikan
/// daripada [toMap] supaya format tersimpan kekal sama seperti sebelum ini.
class WorkoutBlock {
  const WorkoutBlock({
    required this.name,
    required this.detail,
    this.id,
    this.nameKey,
    this.detailKey,
    this.dose,
  });

  final String name;
  final String detail;

  /// Jumlah yang sudah dilaraskan untuk hari ini; null = ikut [detail].
  final WorkoutDose? dose;

  WorkoutBlock withDose(WorkoutDose dose) => WorkoutBlock(
        id: id,
        name: name,
        detail: detail,
        nameKey: nameKey,
        detailKey: detailKey,
        dose: dose,
      );

  /// ID stabil blok (masa-jalan sahaja).
  final String? id;

  /// Kunci localization tajuk blok (masa-jalan sahaja).
  final String? nameKey;

  /// Kunci localization butiran blok (masa-jalan sahaja).
  final String? detailKey;

  /// Muatan persistence - kekal {name, detail} sahaja.
  Map<String, dynamic> toMap() => {'name': name, 'detail': detail};
}

/// Pelan latihan harian dijana dari Sport Mood + profil.
///
/// Pelan ini TIDAK disimpan ke Firestore - ia dijana semula pada masa-jalan
/// daripada profil. Satu-satunya medan pelan yang ditulis ke Firestore ialah
/// {sportMood, workoutName, durationMinutes, intensity} dalam
/// `workout_sessions` (lihat FitService.logWorkout). Oleh itu [workoutName]
/// mesti kekal teks kanonik English dan bukan label terjemahan.
class DailyPlan {
  const DailyPlan({
    required this.moodId,
    required this.workoutName,
    required this.durationMinutes,
    required this.intensity,
    required this.warmup,
    required this.main,
    required this.cooldown,
    required this.isRestDay,
    this.workoutNameKey,
    this.foodFocusKey,
    this.coachNoteKey,
    this.adjustments = const [],
  });

  /// Sebab pelan hari ini berbeza daripada pelan asal mood itu.
  final List<CoachText> adjustments;

  /// ID Sport Mood stabil - sumber kebenaran untuk paparan berbilang bahasa.
  final String moodId;

  /// Nama kanonik (English) - ditulis ke workout_sessions.workoutName.
  final String workoutName;

  final int durationMinutes;
  final String intensity;
  final List<WorkoutBlock> warmup;
  final List<WorkoutBlock> main;
  final List<WorkoutBlock> cooldown;
  final bool isRestDay;

  /// Kunci paparan (masa-jalan sahaja - tidak pernah disimpan).
  final String? workoutNameKey;
  final String? foodFocusKey;
  final String? coachNoteKey;
}
