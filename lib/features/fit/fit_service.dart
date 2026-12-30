import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../core/utils/time_slot_utils.dart';
import '../../models/event_log.dart';
import '../../repositories/event_repository.dart';
import '../coach/dish_advisor.dart';
import '../coach/foods.dart';
import 'fit_advice.dart';
import 'fit_models.dart';
import 'workout_engine.dart';

/// Enjin MakanMana Fit Coach (V3).
/// Semua tulisan log guna corak fire-and-forget (jangan tunggu ack server).
class FitService {
  FitService({
    required this.firebaseReady,
    required this.uid,
    required this.plan,
    required this.languageCode,
    required EventRepository events,
  }) : _events = events;

  final bool firebaseReady;
  final String uid;
  final String plan;
  final String languageCode;
  final EventRepository _events;
  static final _removed = <String>{};

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  bool get _ready => firebaseReady && uid.isNotEmpty;

  static String dateKey(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  static String weekKey(DateTime d) {
    return dateKey(DateTime(d.year, d.month, d.day - d.weekday + 1));
  }

  void logEvent(String type, {Map<String, dynamic> metadata = const {}}) {
    unawaited(_events.log(EventLog(
      userId: uid,
      eventType: type,
      timeSlot: TimeSlotUtils.now(),
      languageCode: languageCode,
      plan: plan,
      metadata: metadata,
    )));
  }

  void _fireAndForget(Future<void> future, String label) {
    unawaited(future.then(
      (v) {},
      onError: (Object e) => debugPrint('MakanMana Fit: $label gagal: $e'),
    ));
  }

  // ---------- Profil ----------

  Future<void> saveProfile(FitnessProfile profile) async {
    if (!_ready) return;
    _fireAndForget(
      _db.collection('fitness_profiles').doc(uid).set({
        ...profile.toMap(),
        'userId': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      'saveProfile',
    );
    logEvent('fit_onboarding_completed',
        metadata: {'goal': profile.mainGoal, 'level': profile.fitnessLevel});
  }

  Future<void> updateProfileFields(Map<String, dynamic> fields) async {
    if (!_ready) return;
    _fireAndForget(
      _db.collection('fitness_profiles').doc(uid).set({
        ...fields,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      'updateProfile',
    );
  }

  /// Guna sasaran daripada rekod badan sendiri; 1 = kembali kepada formula.
  void useEnergyFactor(double factor) {
    updateProfileFields({'energyFactor': factor});
    logEvent('fit_energy_target_changed', metadata: {'factor': factor});
  }

  void selectSportMood(String moodId) {
    updateProfileFields({'selectedSportMood': moodId});
    _fireAndForget(
      _db.collection('sport_preferences').doc(uid).set({
        'userId': uid,
        'selectedSportMoods': FieldValue.arrayUnion([moodId]),
        'primarySportGoal': moodId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      'sportPreference',
    );
    logEvent('sport_mood_selected', metadata: {'mood': moodId});
  }

  // ---------- Ukuran badan ----------

  void addBodyMeasurement({
    required double weightKg,
    double? bodyFatPercentage,
    double? muscleMassKg,
    double? waistCm,
    String? notes,
  }) {
    if (!_ready) return;
    final now = DateTime.now();
    _fireAndForget(
      _db
          .collection('body_measurements')
          .doc(uid)
          .collection('entries')
          .doc(dateKey(now))
          .set({
        'userId': uid,
        'date': dateKey(now),
        'weightKg': weightKg,
        'bodyFatPercentage': bodyFatPercentage,
        'muscleMassKg': muscleMassKg,
        'waistCm': waistCm,
        'notes': notes,
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      'bodyMeasurement',
    );
    // Segerakkan berat terkini ke profil (sasaran dikira dari sini).
    updateProfileFields({
      'weightKg': weightKg,
      if (bodyFatPercentage != null) 'bodyFatPercentage': bodyFatPercentage,
      if (muscleMassKg != null) 'muscleMassKg': muscleMassKg,
      if (waistCm != null) 'waistCm': waistCm,
    });
    logEvent('body_measurement_added');
  }

  // ---------- Metrik harian ----------

  DocumentReference<Map<String, dynamic>> _metricsDoc([DateTime? day]) => _db
      .collection('fitness_metrics')
      .doc('${uid}_${dateKey(day ?? DateTime.now())}');

  void _touchMetrics(Map<String, dynamic> fields) {
    if (!_ready) return;
    final now = DateTime.now();
    _fireAndForget(
      _metricsDoc(now).set({
        'userId': uid,
        'date': dateKey(now),
        ...fields,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      'metrics',
    );
  }

  /// Rekod makanan atau minuman yang nombornya diisi sendiri. Memulangkan
  /// rekod itu untuk [removeMeals], atau null jika tidak dapat disimpan
  /// (belum log masuk).
  List<Map<String, dynamic>>? logMeal({
    required String menuName,
    required int calories,
    required int proteinG,
    required int carbsG,
    required int fatG,
    required String source, // manual | quick_log | coach
    String? placeId,
    String? placeName,
    bool isHealthy = true,
    bool sugaryDrink = false,
    bool isDrink = false,
    String mealTime = 'lunch',
    String? notes,
    DateTime? day,
  }) =>
      _writeMeals([
        {
          'mealTime': mealTime,
          'source': source,
          'placeId': placeId,
          'placeNameSnapshot': placeName,
          'menuName': menuName,
          'caloriesEstimate': calories,
          'proteinEstimate': proteinG,
          'carbsEstimate': carbsG,
          'fatEstimate': fatG,
          'isHealthy': isHealthy,
          'isDrink': isDrink,
          'sugaryDrink': sugaryDrink,
          'notes': notes,
        }
      ], day);

  /// Rekod satu pinggan daripada senarai makanan.
  List<Map<String, dynamic>>? logPlate(
    List<Portion> items, {
    required String mealTime,
    String source = 'quick_log',
    DateTime? day,
  }) =>
      _writeMeals(plateLogs(items, mealTime: mealTime, source: source), day);

  /// Semua makanan dalam satu pinggan ialah SATU hidangan; setiap minuman
  /// ialah satu rekod sendiri, kerana minuman bukan hidangan.
  static List<Map<String, dynamic>> plateLogs(List<Portion> items,
      {required String mealTime, required String source}) {
    Map<String, dynamic> log(List<Portion> part, {required bool drink}) {
      final t = plateTotals(part);
      return {
        'mealTime': mealTime,
        'source': source,
        'menuName': part.map((i) => i.food.canonicalName).join(' + '),
        'caloriesEstimate': t.calories,
        'proteinEstimate': t.protein,
        'carbsEstimate': t.carbs,
        'fatEstimate': t.fat,
        'isHealthy': !drink && plateBalanced(part),
        'isDrink': drink,
        'sugaryDrink': drink && part.any((i) => i.food.sugary),
        'items': [for (final i in part) i.toMap()],
      };
    }

    final foods = [for (final i in items) if (!i.food.isDrink) i];
    return [
      if (foods.isNotEmpty) log(foods, drink: false),
      for (final i in items)
        if (i.food.isDrink) log([i], drink: true),
    ];
  }

  /// Rekod dan jumlah hari itu ditulis SERENTAK: kedua-duanya masuk, atau
  /// kedua-duanya tidak. Dahulu dua tulisan berasingan boleh berbeza.
  List<Map<String, dynamic>>? _writeMeals(
      List<Map<String, dynamic>> logs, DateTime? day) {
    if (!_ready || logs.isEmpty) return null;
    final when = day ?? DateTime.now();
    final batch = _db.batch();
    final written = <Map<String, dynamic>>[];
    final totals = <String, int>{};
    for (final log in logs) {
      final doc = _db.collection('meal_logs').doc();
      final data = {'userId': uid, 'date': dateKey(when), ...log};
      batch.set(doc, {...data, 'createdAt': FieldValue.serverTimestamp()});
      mealTotals(data)
          .forEach((k, v) => totals[k] = (totals[k] ?? 0) + v);
      written.add({...data, 'id': doc.id});
    }
    batch.set(
      _metricsDoc(when),
      {
        'userId': uid,
        'date': dateKey(when),
        for (final e in totals.entries) e.key: FieldValue.increment(e.value),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    _fireAndForget(batch.commit(), 'mealLog');
    for (final log in logs) {
      logEvent('meal_logged', metadata: {
        'source': log['source'],
        'calories': log['caloriesEstimate'],
        'protein': log['proteinEstimate'],
      });
    }
    return written;
  }

  /// Sumbangan satu rekod kepada jumlah harian. Minuman bukan satu hidangan.
  static Map<String, int> mealTotals(Map<String, dynamic> log) {
    int n(String k) => (log[k] as num?)?.round() ?? 0;
    final meal = log['isDrink'] != true;
    return {
      'caloriesIn': n('caloriesEstimate'),
      'protein': n('proteinEstimate'),
      'carbs': n('carbsEstimate'),
      'fat': n('fatEstimate'),
      if (meal) 'mealCount': 1,
      if (meal && log['isHealthy'] == true) 'healthyMealCount': 1,
      if (log['sugaryDrink'] == true) 'sugaryDrinkCount': 1,
    }..removeWhere((_, v) => v == 0);
  }

  void removeMeals(Iterable<Map<String, dynamic>> logs) =>
      logs.forEach(removeMeal);

  /// Batalkan satu rekod: tolak daripada jumlah hari itu dan sembunyikan.
  void removeMeal(Map<String, dynamic> log) {
    final id = log['id'] as String?;
    final day = log['date'] as String?;
    // Dua ketukan pantas tidak boleh menolak jumlah dua kali.
    if (!_ready || id == null || day == null || !_removed.add(id)) return;
    _fireAndForget(
      _db.collection('fitness_metrics').doc('${uid}_$day').set({
        'userId': uid,
        'date': day,
        for (final e in mealTotals(log).entries)
          e.key: FieldValue.increment(-e.value),
        'removedMealLogs': FieldValue.arrayUnion([id]),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      'removeMeal',
    );
    logEvent('meal_log_removed');
  }

  void logWater(int ml) => _touchMetrics({'waterMl': FieldValue.increment(ml)});

  void logSteps(int steps, int stepTarget) {
    _touchMetrics({'steps': steps});
    final now = DateTime.now();
    _fireAndForget(
      _db.collection('activity_daily').doc('${uid}_${dateKey(now)}').set({
        'userId': uid,
        'date': dateKey(now),
        'steps': steps,
        'stepTarget': stepTarget,
        'source': 'manual',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      'activity',
    );
  }

  // ---------- Workout ----------

  void logWorkout({
    required DailyPlan plan_,
    required String status, // completed | skipped
    String? feedback, // done | tooEasy | tooHard | noTime | pain
  }) {
    if (!_ready) return;
    final now = DateTime.now();
    _fireAndForget(
      _db.collection('workout_sessions').add({
        'userId': uid,
        'date': dateKey(now),
        'sportMood': plan_.moodId,
        'workoutName': plan_.workoutName,
        'durationMinutes': plan_.durationMinutes,
        'intensity': plan_.intensity,
        'status': status,
        'feedback': feedback,
        'painReported': feedback == 'pain',
        'completedAt':
            status == 'completed' ? FieldValue.serverTimestamp() : null,
        'createdAt': FieldValue.serverTimestamp(),
      }),
      'workoutSession',
    );
    _touchMetrics({
      if (status == 'completed') 'workoutCompleted': true,
      if (status == 'skipped') 'workoutSkipped': true,
    });
    logEvent(
      status == 'completed' ? 'workout_completed' : 'workout_skipped',
      metadata: {'mood': plan_.moodId, 'feedback': feedback},
    );
    if (feedback == 'tooEasy' || feedback == 'tooHard') {
      logEvent('workout_feedback_submitted', metadata: {'feedback': feedback});
    }
  }

  // ---------- Pelan, menu dan laporan ----------

  DailyPlan generateDailyPlan(
    FitnessProfile profile, {
    DateTime? day,
    List<WorkoutRecord> history = const [],
    bool trainAnyway = false,
  }) =>
      buildDailyPlan(profile,
          day: day ?? DateTime.now(),
          history: history,
          trainAnyway: trainAnyway);

  /// Rekod hidangan yang dicadangkan sebagai SUDAH dimakan. Kedai tidak
  /// disimpan: cadangan kedai ialah tempat untuk dicuba, bukan bukti dimakan.
  List<Map<String, dynamic>>? logDish(
      DishPick pick, FitnessProfile? profile) {
    final d = pick.dish;
    if (_ready) {
      _fireAndForget(
        _db.collection('menu_recommendations').add({
          'userId': uid,
          'date': dateKey(DateTime.now()),
          'placeId': pick.shop?.placeId,
          'placeNameSnapshot': pick.shop?.name,
          'menuName': d.canonicalName,
          'estimatedCalories': d.calories,
          'estimatedProtein': d.protein,
          'fitScore': pick.score,
          'goalMode': profile?.mainGoal,
          'sportMood': profile?.selectedSportMood,
          'accepted': true,
          'createdAt': FieldValue.serverTimestamp(),
        }),
        'menuRecommendation',
      );
    }
    logEvent('menu_recommendation_accepted',
        metadata: {'menu': d.canonicalName, 'fitScore': pick.score});
    return logPlate([Portion(foodById(d.id)!)],
        source: 'coach', mealTime: TimeSlotUtils.now());
  }

  /// Metrik beberapa hari, dibaca serentak. Dokumen sehari bersaiz kecil.
  Future<List<(DateTime, DailyMetrics)>> readDays(Iterable<DateTime> days) =>
      Future.wait(days.map((d) async =>
          (d, DailyMetrics.fromMap((await _metricsDoc(d).get()).data()))));

  /// Laporan minggu ini berbanding minggu lepas, dan simpan salinannya.
  Future<Map<String, dynamic>> buildWeeklyReport(
      FitnessProfile profile, NutritionTargets targets) async {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    DateTime at(int i) =>
        DateTime(monday.year, monday.month, monday.day + i);
    final read = _ready
        ? await readDays([for (var i = -7; i < now.weekday; i++) at(i)])
        : const <(DateTime, DailyMetrics)>[];
    final week = buildFitWeek(
      profile: profile,
      targets: targets,
      now: now,
      thisWeek: read.skip(7).toList(),
      lastWeek: read.take(7).toList(),
    );
    final report = week.toReport();
    if (!_ready) return report;
    _fireAndForget(
      _db.collection('weekly_reports').doc('${uid}_${weekKey(now)}').set({
        ...report,
        'userId': uid,
        'weekStartDate': dateKey(monday),
        'weekEndDate': dateKey(now),
        // Kod, bukan ayat: bahasa boleh bertukar.
        'coachSummary': week.summary.key,
        'comparison': week.comparison?.key,
        'recommendations': [for (final t in week.tips) t.key],
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      'weeklyReport',
    );
    logEvent('weekly_report_viewed');
    return report;
  }

  // ---------- Kebenaran kesihatan / wearable ----------

  void saveHealthPermissions(Map<String, bool> perms) {
    if (!_ready) return;
    _fireAndForget(
      _db.collection('health_permissions').doc(uid).set({
        'userId': uid,
        ...perms,
        'lastPermissionCheck': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
      'healthPermissions',
    );
    logEvent('health_permission_granted', metadata: perms);
  }
}
