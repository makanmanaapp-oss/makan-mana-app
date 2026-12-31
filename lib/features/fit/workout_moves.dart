import 'fit_models.dart';

part 'more_moves.dart';

/// Kawasan badan yang boleh direkod sebagai cedera.
const kInjuryAreas = ['knee', 'ankle', 'back', 'shoulder', 'wrist'];

/// Keadaan kesihatan yang mengubah pelan. Ini bukan diagnosis.
const kHealthConditions = [
  'pregnancy', 'heart', 'blood_pressure', 'diabetes', 'kidney', 'asthma', //
];

/// Tempat atau alat latihan. Kosong bermakna belum dijawab.
const kTrainingAccess = ['home', 'dumbbell', 'gym'];

const kTrainingDays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

/// cardio | legs | push | pull | core | skill | easy
typedef MoveInfo = ({String kind, Set<String> strains, String? needs});

MoveInfo _m(String kind, [String strains = '', String? needs]) => (
      kind: kind,
      strains: {
        for (final s in strains.split(' '))
          if (s.isNotEmpty) s
      },
      needs: needs,
    );

/// Beban setiap gerakan: sendi yang ditekan, hentakan (`impact`), angkatan
/// berat (`heavy`) dan alat yang diperlukan. Setiap blok dalam kSportMoods
/// mesti ada di sini.
final Map<String, MoveInfo> kMoves = {
  // Tinju dan lawan
  'skipping': _m('cardio', 'knee ankle impact'),
  'shadowBoxing': _m('skill', 'shoulder'),
  'burpees': _m('cardio', 'knee ankle back shoulder wrist impact'),
  'pushUp': _m('push', 'shoulder wrist'),
  'sitUpTwist': _m('core', 'back'),
  'jabCross': _m('skill', 'shoulder wrist'),
  'speedPunches': _m('skill', 'shoulder wrist'),
  'plankShoulderTap': _m('core', 'shoulder wrist'),
  'jumpRopeSprint': _m('cardio', 'knee ankle impact'),
  'teepDrill': _m('skill', 'knee ankle back'),
  'roundhouse': _m('skill', 'knee ankle back'),
  'kneeStrikes': _m('skill', 'knee back'),
  'squatJump': _m('legs', 'knee ankle back impact'),
  'corePlank': _m('core', 'shoulder'),
  'sprawlDrill': _m('cardio', 'knee ankle back shoulder wrist impact'),
  'shadowStriking': _m('skill', 'shoulder knee'),
  'bearCrawl': _m('core', 'knee shoulder wrist back'),
  'hipEscape': _m('core', 'back shoulder'),
  'squatPress': _m('legs', 'knee back shoulder', 'dumbbell'),
  'palmStrike': _m('skill', 'shoulder wrist'),
  'kneeElbow': _m('skill', 'knee shoulder'),
  'footwork': _m('skill', 'knee ankle'),
  // Larian
  'easyRun': _m('cardio', 'knee ankle impact'),
  'strides': _m('cardio', 'knee ankle impact'),
  'interval400': _m('cardio', 'knee ankle impact hard'),
  'hillSprint': _m('cardio', 'knee ankle impact hard'),
  'tempoRun': _m('cardio', 'knee ankle impact hard'),
  'interval1km': _m('cardio', 'knee ankle impact hard'),
  'longSteady': _m('cardio', 'knee ankle impact'),
  'surge': _m('cardio', 'knee ankle impact hard'),
  'trailRun': _m('cardio', 'knee ankle impact'),
  'calfRaises': _m('legs', 'ankle'),
  'longRun': _m('cardio', 'knee ankle impact'),
  'refuel': _m('easy'),
  // Gim
  'squatLegPress': _m('legs', 'knee back', 'gym'),
  'benchPushUp': _m('push', 'shoulder wrist'),
  'rowPulldown': _m('pull', 'back shoulder', 'gym'),
  'shoulderPress': _m('push', 'shoulder back', 'dumbbell'),
  'armSuperset': _m('push', 'wrist shoulder', 'dumbbell'),
  'circuitSquat': _m('legs', 'knee'),
  'circuitPushUp': _m('push', 'shoulder wrist'),
  'circuitMountainClimber': _m('cardio', 'knee shoulder wrist impact'),
  'circuitRowing': _m('cardio', 'knee ankle back impact'),
  'finisherWalk': _m('easy', 'ankle'),
  'gobletSquat': _m('legs', 'knee back', 'dumbbell'),
  'romanianDeadlift': _m('legs', 'back', 'dumbbell'),
  'pushUpBench': _m('push', 'shoulder wrist'),
  'oneArmRow': _m('pull', 'back shoulder', 'dumbbell'),
  'farmerCarry': _m('pull', 'back shoulder wrist', 'dumbbell'),
  'heavySquat': _m('legs', 'knee back heavy', 'gym'),
  'deadlift': _m('legs', 'back wrist heavy', 'gym'),
  'overheadPress': _m('push', 'shoulder back heavy', 'gym'),
  'weightedPlank': _m('core', 'back shoulder heavy', 'gym'),
  'pullUpRow': _m('pull', 'shoulder back', 'gym'),
  'lateralRaise': _m('push', 'shoulder', 'dumbbell'),
  'bicepCurl': _m('pull', 'wrist', 'dumbbell'),
  'tricepDip': _m('push', 'shoulder wrist'),
  'squat': _m('legs', 'knee'),
  'walkingLunge': _m('legs', 'knee ankle'),
  'hipThrust': _m('legs'),
  'calfRaise': _m('legs', 'ankle'),
  'plank': _m('core', 'shoulder'),
  'deadBug': _m('core'),
  'russianTwist': _m('core', 'back'),
  'legRaise': _m('core', 'back'),
  'sidePlank': _m('core', 'shoulder'),
  'bodyweightSquat': _m('legs', 'knee'),
  'reverseLunge': _m('legs', 'knee ankle'),
  'supermanHold': _m('core', 'back'),
  'jumpingJack': _m('cardio', 'knee ankle impact'),
  'emom20': _m('cardio', 'knee shoulder wrist'),
  // Sukan
  'dynamicStretch': _m('easy'),
  'shortSprint': _m('cardio', 'knee ankle impact hard'),
  'passingDrill': _m('skill', 'knee ankle'),
  'agilityLadder': _m('skill', 'knee ankle impact'),
  'footworkDrill': _m('skill', 'knee ankle impact'),
  'shadowSwing': _m('skill', 'shoulder wrist'),
  'lateralShuffle': _m('cardio', 'knee ankle impact'),
  'suicideSprint': _m('cardio', 'knee ankle impact hard'),
  'defensiveSlide': _m('legs', 'knee ankle'),
  'layupDrill': _m('skill', 'knee ankle shoulder impact'),
  'shadowStroke': _m('skill', 'shoulder wrist'),
  'sideShuffle': _m('cardio', 'knee ankle impact'),
  'medBallRotation': _m('core', 'back shoulder'),
  'wallRally': _m('skill', 'shoulder wrist knee ankle'),
  'steadyRide': _m('cardio'),
  'cadenceDrill': _m('cardio', 'hard'),
  'warmupLaps': _m('cardio', 'shoulder'),
  'mainSet': _m('cardio', 'shoulder'),
  'kickDrill': _m('cardio', 'knee'),
  'stepUp': _m('legs', 'knee ankle'),
  'inclineWalk': _m('cardio', 'knee ankle'),
  'farmerCarryPack': _m('pull', 'back shoulder'),
  'dynamicWarmup': _m('easy'),
  'gamePlay': _m('skill', 'knee ankle back shoulder impact'),
  'coolWalk': _m('easy', 'ankle'),
  // Pemulihan
  'catCow': _m('easy', 'wrist'),
  'hipOpener': _m('easy', 'knee'),
  'hamstringStretch': _m('easy'),
  'thoracicRotation': _m('easy'),
  'deepBreathing': _m('easy'),
  'easyWalk': _m('easy', 'ankle'),
  'lightStretch': _m('easy'),
  // Pengganti (kSwaps)
  'lowImpactRide': _m('cardio'),
  'marchInPlace': _m('cardio', 'ankle knee'),
  'seatedPunches': _m('cardio', 'shoulder'),
  'gluteBridge': _m('legs'),
  'sideLegRaise': _m('legs'),
  'backpackSquat': _m('legs', 'knee back'),
  'wallPushUp': _m('push', 'shoulder wrist'),
  'backpackRow': _m('pull', 'back shoulder'),
  'birdDog': _m('core', 'wrist knee'),
  'forearmPlank': _m('core', 'shoulder'),
  ..._moreMoves,
};

WorkoutBlock _swap(String id, String name, String detail) {
  final key = 'fitSwap${id[0].toUpperCase()}${id.substring(1)}';
  return WorkoutBlock(
    id: id,
    name: name,
    detail: detail,
    nameKey: '${key}Name',
    detailKey: '${key}Detail',
  );
}

/// Gerakan pengganti yang boleh dibuat di rumah.
final Map<String, WorkoutBlock> kSwaps = {
  for (final b in [
    _swap('lowImpactRide', 'Basikal statik atau berenang', '15-20 min, perlahan'),
    _swap('marchInPlace', 'Kawad setempat', '4 x 60 saat'),
    _swap('seatedPunches', 'Tumbukan sambil duduk', '4 x 45 saat'),
    _swap('gluteBridge', 'Glute bridge', '3 x 12'),
    _swap('sideLegRaise', 'Angkat kaki sisi sambil baring', '3 x 12 setiap sisi'),
    _swap('backpackSquat', 'Squat dengan beg galas', '3 x 12'),
    _swap('wallPushUp', 'Push-up dinding', '3 x 12'),
    _swap('backpackRow', 'Row dengan beg galas', '3 x 12 setiap sisi'),
    _swap('birdDog', 'Bird dog', '3 x 8 setiap sisi'),
    _swap('forearmPlank', 'Plank lengan', '3 x 25 saat'),
    _swap('deadBug', 'Dead bug', '3 x 10 setiap sisi'),
    _swap('bodyweightSquat', 'Squat badan', '3 x 12'),
  ])
    b.id!: b,
};

/// Pilihan pengganti ikut jenis gerakan, yang paling hampir dahulu.
const Map<String, List<String>> kSwapOrder = {
  'cardio': ['marchInPlace', 'lowImpactRide', 'seatedPunches'],
  'skill': ['seatedPunches', 'marchInPlace', 'lowImpactRide'],
  'legs': ['backpackSquat', 'bodyweightSquat', 'gluteBridge', 'sideLegRaise'],
  'push': ['wallPushUp', 'forearmPlank', 'gluteBridge'],
  'pull': ['backpackRow', 'birdDog', 'gluteBridge'],
  'core': ['deadBug', 'forearmPlank', 'birdDog'],
  'easy': [],
};
