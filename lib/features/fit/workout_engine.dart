import '../coach/coach_text.dart';
import 'fit_models.dart';
import 'sport_moods_data.dart';
import 'workout_dose.dart';
import 'workout_moves.dart';

/// Satu sesi yang pernah direkod (workout_sessions).
class WorkoutRecord {
  const WorkoutRecord({
    required this.day,
    required this.status,
    this.feedback,
    this.intensity = 'medium',
    this.moodId,
  });

  final DateTime day;
  final String status, intensity;
  final String? feedback, moodId;

  bool get completed => status == 'completed';

  static WorkoutRecord? fromMap(Map<String, dynamic> m) {
    final day = dayFromKey(m['date'] as String?);
    if (day == null) return null;
    return WorkoutRecord(
      day: day,
      status: m['status'] as String? ?? '',
      feedback: m['feedback'] as String?,
      intensity: m['intensity'] as String? ?? 'medium',
      moodId: m['sportMood'] as String?,
    );
  }
}

/// yyyyMMdd -> tarikh tempatan.
DateTime? dayFromKey(String? key) {
  if (key == null || !RegExp(r'^\d{8}$').hasMatch(key)) return null;
  return DateTime(int.parse(key.substring(0, 4)),
      int.parse(key.substring(4, 6)), int.parse(key.substring(6)));
}

int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// Hari latihan: pilihan pengguna, atau disebarkan sepanjang minggu.
Set<int> trainingWeekdays(FitnessProfile p) {
  final chosen = {
    for (final d in p.preferredTrainingDays)
      if (kTrainingDays.contains(d)) kTrainingDays.indexOf(d) + 1
  };
  if (chosen.isNotEmpty) return chosen;
  return switch (p.trainingDaysPerWeek) {
    <= 1 => {3},
    2 => {2, 5},
    3 => {1, 3, 5},
    4 => {1, 2, 4, 6},
    5 => {1, 2, 3, 5, 6},
    6 => {1, 2, 3, 4, 5, 6},
    _ => {1, 2, 3, 4, 5, 6, 7},
  };
}

/// Tahap beban semasa daripada maklum balas 28 hari lepas: -2 (ringan) hingga
/// 3 (berat). Setiap tiga sesi "siap" berturut-turut menaikkan satu tahap.
int loadStep(List<WorkoutRecord> history, DateTime today) {
  final recent = [
    for (final r in history)
      if (daysBetween(r.day, today) > 0 && daysBetween(r.day, today) <= 28) r
  ]..sort((a, b) => a.day.compareTo(b.day));
  var step = 0, steady = 0;
  for (final r in recent) {
    switch (r.feedback) {
      case 'tooEasy':
        step++;
        steady = 0;
      case 'tooHard':
        step--;
        steady = 0;
      case 'pain':
        step = step > 0 ? 0 : step - 1;
        steady = 0;
      default:
        if (r.completed && ++steady == 3) {
          step++;
          steady = 0;
        }
    }
    step = step.clamp(-2, 3);
  }
  return step;
}

class _Item {
  _Item(this.block, this.dose);
  final WorkoutBlock block;
  WorkoutDose dose;
}

const _warmup = [
  WorkoutBlock(
    id: 'briskWalk',
    name: 'Jalan pantas / jog ringan',
    detail: '5 min',
    nameKey: 'sportWarmupBriskWalkName',
    detailKey: 'sportWarmupBriskWalkDetail',
  ),
  WorkoutBlock(
    id: 'jointMobility',
    name: 'Mobiliti sendi',
    detail: 'Buku lali, pinggul, bahu - 3 min',
    nameKey: 'sportWarmupJointMobilityName',
    detailKey: 'sportWarmupJointMobilityDetail',
  ),
  WorkoutBlock(
    id: 'dynamicStretch',
    name: 'Dynamic stretch',
    detail: 'Leg swing, arm circle - 2 min',
    nameKey: 'sportWarmupDynamicStretchName',
    detailKey: 'sportWarmupDynamicStretchDetail',
  ),
];

const _cooldown = [
  WorkoutBlock(
    id: 'hamstring',
    name: 'Hamstring stretch',
    detail: '2 x 30 saat',
    nameKey: 'sportCooldownHamstringName',
    detailKey: 'sportCooldownHamstringDetail',
  ),
  WorkoutBlock(
    id: 'quadCalf',
    name: 'Quad + calf stretch',
    detail: '2 x 30 saat',
    nameKey: 'sportCooldownQuadCalfName',
    detailKey: 'sportCooldownQuadCalfDetail',
  ),
  WorkoutBlock(
    id: 'breathing',
    name: 'Pernafasan perlahan',
    detail: '2 min',
    nameKey: 'sportCooldownBreathingName',
    detailKey: 'sportCooldownBreathingDetail',
  ),
];

/// Bina sesi hari ini daripada mood, badan, alat, masa dan sesi lepas.
///
/// [trainAnyway]: pengguna mahu berlatih walaupun hari ini hari rehat.
DailyPlan buildDailyPlan(
  FitnessProfile profile, {
  required DateTime day,
  List<WorkoutRecord> history = const [],
  bool trainAnyway = false,
}) {
  final picked = sportMoodById(profile.selectedSportMood);
  final chosen = trainAnyway && picked.id == 'restDayNutrition'
      ? sportMoodById('homeWorkout')
      : picked;
  final past = [
    for (final r in history)
      if (daysBetween(r.day, day) > 0) r
  ]..sort((a, b) => b.day.compareTo(a.day));
  final notes = <CoachText>[];

  final pain = past.where((r) => r.feedback == 'pain').firstOrNull;
  final painDays = pain == null ? 999 : daysBetween(pain.day, day);

  if (!trainAnyway &&
      (!trainingWeekdays(profile).contains(day.weekday) ||
          chosen.id == 'restDayNutrition')) {
    final rest = sportMoodById('restDayNutrition');
    return DailyPlan(
      moodId: rest.id,
      workoutName: rest.canonicalName,
      workoutNameKey: rest.titleKey,
      durationMinutes: 25,
      intensity: 'low',
      warmup: const [],
      main: rest.mainWork,
      cooldown: const [],
      foodFocusKey: rest.foodFocusKey,
      coachNoteKey: 'fitCoachNoteRestDay',
      isRestDay: true,
    );
  }

  // Sakit dalam tiga hari lepas: hanya sesi pemulihan.
  final recovering = painDays <= 3 && !chosen.isRecovery;
  final mood = recovering ? sportMoodById('mobilityRecovery') : chosen;
  if (recovering) {
    notes.add(const CoachText('coachPlanPain'));
  }

  final injuries = {
    for (final i in profile.injuries)
      if (kInjuryAreas.contains(i)) i
  };
  final conditions = profile.medicalConditions.toSet()..remove('none');
  final gentleHeart = conditions.any(const {
    'pregnancy', 'heart', 'blood_pressure', //
  }.contains);
  final beginner = profile.fitnessLevel == 'beginner';
  final young = profile.age < 16;

  // Sendi atau beban yang mesti dielakkan hari ini.
  final avoid = {
    ...injuries,
    if (gentleHeart) ...['impact', 'hard', 'heavy'],
    if (painDays <= 14) ...['impact', 'hard', 'heavy'],
    if (beginner || young) 'heavy',
  };
  bool blocked(String id) {
    final move = kMoves[id];
    return move != null && move.strains.any(avoid.contains);
  }

  bool lacks(String id) {
    final needs = kMoves[id]?.needs;
    final access = profile.trainingAccess;
    if (needs == null || access.isEmpty || access.contains('gym')) return false;
    return !access.contains(needs);
  }

  var step = loadStep(past, day);
  if (painDays <= 14 && step > -1) step = -1;
  final last = past.where((r) => r.completed).firstOrNull;
  final gap = last == null ? 0 : daysBetween(last.day, day);
  if (gap >= 14) {
    if (step > -1) step = -1;
    notes.add(CoachText('coachPlanReturn', {'n': gap}));
  } else if (!recovering && step < 0 && painDays > 14) {
    notes.add(const CoachText('coachPlanEasier'));
  } else if (step > 0) {
    notes.add(const CoachText('coachPlanHarder'));
  }
  final hardYesterday = gap == 1 && last!.intensity == 'high';
  if (hardYesterday && mood.intensity == 'high') {
    step = step > 0 ? 0 : step;
    notes.add(const CoachText('coachPlanAfterHard'));
  }

  // Tukar gerakan yang tidak sesuai dengan yang lebih selamat.
  final items = <_Item>[];
  final used = <String>{};
  var forInjury = 0, forTools = 0, forHealth = 0;
  for (final b in mood.mainWork) {
    final id = b.id!;
    final unsafe = blocked(id), missing = !unsafe && lacks(id);
    if (!unsafe && !missing) {
      if (used.add(id)) items.add(_Item(b, WorkoutDose.parse(b.detail)));
      continue;
    }
    final kind = kMoves[id]!.kind;
    final swap = [...kSwapOrder[kind]!, ...kSwapOrder['core']!]
        .where((s) => !used.contains(s) && !blocked(s) && !lacks(s))
        .firstOrNull;
    if (kMoves[id]!.strains.any(injuries.contains)) {
      forInjury++;
    } else if (missing) {
      forTools++;
    } else {
      forHealth++;
    }
    if (swap != null) {
      used.add(swap);
      final block = kSwaps[swap]!;
      items.add(_Item(block, WorkoutDose.parse(block.detail)));
    }
  }
  if (forInjury > 0) {
    notes.add(CoachText('coachPlanInjury', {'n': forInjury}));
  }
  if (forTools > 0) notes.add(CoachText('coachPlanTools', {'n': forTools}));
  if (forHealth > 0) notes.add(CoachText('coachPlanGentle', {'n': forHealth}));

  // Beban ikut tahap dan sesi lepas.
  final levelStep = switch (profile.fitnessLevel) {
    'beginner' => -1,
    'advanced' || 'athlete' => 1,
    _ => 0,
  };
  final change = (levelStep + step).clamp(-2, 3);
  if (!mood.isRecovery) {
    for (final i in items) {
      final d = i.dose;
      if (d.sets > 0) {
        final sets = (d.sets + (change / 2).round()).clamp(2, 6);
        // Ulangan berubah perlahan; masa dan jarak kekal supaya teknik terjaga.
        final amount = d.unit == 'reps' && change != 0 && d.amount > 5
            ? (d.amount * (1 + 0.08 * change)).round()
            : d.amount;
        i.dose = amount == d.amount
            ? d.copyWith(sets: sets)
            : d.copyWith(sets: sets, amount: amount);
      } else if (d.isContinuous && d.amountMax != null) {
        final t = ((change + 2) / 5).clamp(0.0, 1.0);
        i.dose = d.copyWith(
            amount: _five(d.amount + (d.amountMax! - d.amount) * t));
      }
    }
  }

  // Muatkan sesi dalam masa yang ada.
  final noTime = past.firstOrNull?.feedback == 'noTime' &&
      daysBetween(past.first.day, day) <= 7;
  var limit = profile.sessionDurationMinutes;
  if (noTime && limit > 20) {
    limit = 20;
    notes.add(const CoachText('coachPlanShort'));
  }
  final short = limit <= 30;
  final warmup = mood.isRecovery
      ? const <WorkoutBlock>[]
      : short
          ? [_warmup.first]
          : _warmup;
  final cooldown = mood.isRecovery
      ? const <WorkoutBlock>[]
      : short
          ? [_cooldown.last]
          : _cooldown;
  final fixed = [...warmup, ...cooldown]
      .fold<double>(0, (s, b) => s + _fixedMinutes(b));
  double total() => fixed + items.fold<double>(0, (s, i) => s + i.dose.minutes);

  final wanted = {for (final i in items) i: i.dose.minutes};

  while (total() > limit + 2) {
    final over = total() - limit;
    final long = items.where((i) => i.dose.isContinuous && i.dose.minutes > 10);
    if (long.isNotEmpty) {
      final i = long.reduce((a, b) => a.dose.minutes >= b.dose.minutes ? a : b);
      final next = (i.dose.minutes - over).round();
      i.dose = i.dose.copyWith(amount: next < 10 ? 10 : next);
      continue;
    }
    final sets = items.where((i) => i.dose.sets > 2);
    if (sets.isNotEmpty) {
      final i = sets.reduce((a, b) => b.dose.sets >= a.dose.sets ? b : a);
      i.dose = i.dose.copyWith(sets: i.dose.sets - 1);
      continue;
    }
    if (items.length <= 1) break;
    items.removeLast();
  }
  // Buang satu gerakan boleh meninggalkan ruang: pulangkan kepada gerakan
  // berterusan yang tadi dipendekkan.
  for (final i in items.where((i) => i.dose.isContinuous)) {
    final room = (limit - total()).floor();
    final minutes = i.dose.minutes.round();
    if (room >= 5 && minutes < wanted[i]!) {
      final longer = minutes + room;
      final most = wanted[i]!.round();
      i.dose = i.dose.copyWith(amount: longer < most ? longer : most);
    }
  }

  // Masih banyak masa: tambah satu gerakan sokongan yang bertukar setiap sesi.
  if (!mood.isRecovery && step >= 0 && limit - total() >= 6) {
    const extra = ['gluteBridge', 'deadBug', 'sideLegRaise', 'birdDog'];
    final turn = past.where((r) => r.completed).length;
    for (var n = 0; n < extra.length; n++) {
      final id = extra[(turn + n) % extra.length];
      if (used.contains(id) || blocked(id)) continue;
      final b = kSwaps[id]!;
      items.add(_Item(b, WorkoutDose.parse(b.detail)));
      break;
    }
  }

  var intensity = mood.intensity;
  final easeOff = beginner ||
      injuries.isNotEmpty ||
      conditions.isNotEmpty ||
      young ||
      step < 0 ||
      hardYesterday;
  if (easeOff && intensity == 'high') intensity = 'medium';
  if (gentleHeart && intensity == 'medium') intensity = 'low';
  if (conditions.isNotEmpty) {
    notes.add(const CoachText('coachPlanDoctor'));
  }

  return DailyPlan(
    moodId: mood.id,
    workoutName: mood.canonicalName,
    workoutNameKey: mood.titleKey,
    durationMinutes: _five(total()).clamp(5, 240),
    intensity: intensity,
    warmup: warmup,
    main: [for (final i in items) i.block.withDose(i.dose)],
    cooldown: cooldown,
    foodFocusKey: mood.foodFocusKey,
    coachNoteKey: injuries.isNotEmpty || recovering
        ? 'fitCoachNoteInjury'
        : switch (profile.mainGoal) {
            'fatLoss' => 'fitCoachNoteFatLoss',
            'muscleGain' => 'fitCoachNoteMuscleGain',
            _ => 'fitCoachNoteDefault',
          },
    adjustments: notes,
    isRestDay: false,
  );
}

int _five(num v) => (v / 5).round() * 5;

double _fixedMinutes(WorkoutBlock b) => switch (b.id) {
      'briskWalk' => 5,
      'jointMobility' => 3,
      'dynamicStretch' || 'breathing' => 2,
      _ => 1,
    };
