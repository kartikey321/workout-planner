// Plain data classes. No Firebase imports, so stats can be unit tested.

/// [timed] sets are measured in seconds and [distance] sets in metres carried.
enum TrackingType { weighted, bodyweight, assisted, timed, distance }

TrackingType _type(Object? v) =>
    TrackingType.values.asNameMap()[v] ?? TrackingType.weighted;

/// Accepts a DateTime, an ISO string or a Firestore Timestamp.
DateTime readDate(Object? v) {
  if (v is DateTime) return v;
  if (v is String) return DateTime.parse(v);
  return (v as dynamic).toDate() as DateTime;
}

List<Map<String, dynamic>> _maps(Object? v) => [
  for (final e in (v as List? ?? const [])) Map<String, dynamic>.from(e as Map),
];

/// Primary muscle from the exercise database to the group shown in stats.
const muscleGroups = <String, String>{
  'chest': 'Chest',
  'lats': 'Back',
  'middle back': 'Back',
  'lower back': 'Back',
  'traps': 'Back',
  'shoulders': 'Shoulders',
  'biceps': 'Biceps',
  'triceps': 'Triceps',
  'forearms': 'Forearms',
  'quadriceps': 'Quads',
  'hamstrings': 'Hamstrings',
  'glutes': 'Glutes',
  'abductors': 'Glutes',
  'adductors': 'Adductors',
  'calves': 'Calves',
  'abdominals': 'Abs',
  'neck': 'Neck',
};

String muscleGroup(String muscle) => muscleGroups[muscle] ?? 'Other';

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.muscle,
    required this.equipment,
    required this.type,
    this.custom = false,
  });

  final String id;
  final String name;
  final String muscle;
  final String equipment;
  final TrackingType type;
  final bool custom;

  factory Exercise.fromMap(Map<String, dynamic> m, {bool custom = false}) =>
      Exercise(
        id: m['id'] as String,
        name: m['name'] as String,
        muscle: m['muscle'] as String? ?? '',
        equipment: m['equipment'] as String? ?? 'other',
        type: _type(m['type']),
        custom: custom,
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'muscle': muscle,
    'equipment': equipment,
    'type': type.name,
  };
}

/// One set. [kg] is the load for weighted, the added load for bodyweight and
/// the assistance (positive) for assisted exercises.
class SetEntry {
  SetEntry({
    this.reps,
    this.kg,
    this.seconds,
    this.meters,
    this.warmup = false,
    this.done = false,
  });

  int? reps;
  double? kg;
  int? seconds;
  double? meters;
  bool warmup;

  /// Ticked in the workout screen. Only ticked sets are saved.
  bool done;

  /// A completed, non-warm-up set.
  bool get isHard =>
      !warmup && ((reps ?? 0) > 0 || (seconds ?? 0) > 0 || (meters ?? 0) > 0);

  /// What a set of [type] is counted in: reps, seconds or metres.
  num? amount(TrackingType type) => switch (type) {
    TrackingType.timed => seconds,
    TrackingType.distance => meters,
    _ => reps,
  };

  factory SetEntry.fromMap(Map<String, dynamic> m) => SetEntry(
    reps: (m['reps'] as num?)?.toInt(),
    kg: (m['kg'] as num?)?.toDouble(),
    seconds: (m['seconds'] as num?)?.toInt(),
    meters: (m['meters'] as num?)?.toDouble(),
    warmup: m['warmup'] as bool? ?? false,
    done: m['done'] as bool? ?? false,
  );

  Map<String, dynamic> toMap({bool withDone = false}) => {
    'reps': reps,
    'kg': kg,
    if (seconds != null) 'seconds': seconds,
    if (meters != null) 'meters': meters,
    'warmup': warmup,
    if (withDone) 'done': done,
  };

  SetEntry copy({bool? done}) => SetEntry(
    reps: reps,
    kg: kg,
    seconds: seconds,
    meters: meters,
    warmup: warmup,
    done: done ?? this.done,
  );
}

/// An exercise inside a workout or routine. Name, type and muscle are copied
/// so history still reads correctly if the exercise changes later.
class ExerciseBlock {
  ExerciseBlock({
    required this.exerciseId,
    required this.name,
    required this.type,
    required this.muscle,
    required this.sets,
    this.target,
    this.note,
  });

  /// What to aim for, such as "3 × 6–10 · rest 2 min". Set on routines.
  String? target;

  /// Anything worth remembering about this session of the exercise.
  String? note;

  final String exerciseId;
  final String name;
  final TrackingType type;
  final String muscle;
  final List<SetEntry> sets;

  factory ExerciseBlock.of(Exercise e) => ExerciseBlock(
    exerciseId: e.id,
    name: e.name,
    type: e.type,
    muscle: e.muscle,
    sets: [SetEntry()],
  );

  factory ExerciseBlock.fromMap(Map<String, dynamic> m) => ExerciseBlock(
    exerciseId: m['exerciseId'] as String,
    name: m['name'] as String,
    type: _type(m['type']),
    muscle: m['muscle'] as String? ?? '',
    sets: _maps(m['sets']).map(SetEntry.fromMap).toList(),
    target: m['target'] as String?,
    note: m['note'] as String?,
  );

  Map<String, dynamic> toMap({bool withDone = false}) => {
    if (target != null && target!.isNotEmpty) 'target': target,
    if (note != null && note!.isNotEmpty) 'note': note,
    'exerciseId': exerciseId,
    'name': name,
    'type': type.name,
    'muscle': muscle,
    'sets': [for (final s in sets) s.toMap(withDone: withDone)],
  };

  ExerciseBlock copy({bool? done}) => ExerciseBlock(
    exerciseId: exerciseId,
    name: name,
    type: type,
    muscle: muscle,
    sets: [for (final s in sets) s.copy(done: done)],
    target: target,
    note: note,
  );
}

class Workout {
  Workout({
    required this.id,
    required this.name,
    required this.startedAt,
    required this.finishedAt,
    required this.exercises,
    this.routineId,
  });

  final String id;
  String name;
  DateTime startedAt;
  DateTime finishedAt;
  final String? routineId;
  final List<ExerciseBlock> exercises;

  Set<String> get exerciseIds => {for (final e in exercises) e.exerciseId};

  factory Workout.fromMap(String id, Map<String, dynamic> m) => Workout(
    id: id,
    name: m['name'] as String? ?? 'Workout',
    startedAt: readDate(m['startedAt']),
    finishedAt: readDate(m['finishedAt']),
    routineId: m['routineId'] as String?,
    exercises: _maps(m['exercises']).map(ExerciseBlock.fromMap).toList(),
  );

  Map<String, dynamic> toMap({bool withDone = false}) => {
    'name': name,
    'startedAt': startedAt,
    'finishedAt': finishedAt,
    'routineId': routineId,
    'exerciseIds': exerciseIds.toList(),
    'exercises': [for (final e in exercises) e.toMap(withDone: withDone)],
  };
}

class Routine {
  Routine({
    required this.id,
    required this.name,
    required this.exercises,
    this.order,
  });

  /// Place in the list. Null until the routines are first reordered.
  int? order;

  final String id;
  String name;
  final List<ExerciseBlock> exercises;

  factory Routine.fromMap(String id, Map<String, dynamic> m) => Routine(
    id: id,
    name: m['name'] as String? ?? 'Routine',
    exercises: _maps(m['exercises']).map(ExerciseBlock.fromMap).toList(),
    order: (m['order'] as num?)?.toInt(),
  );

  Map<String, dynamic> toMap() => {
    'name': name,
    if (order != null) 'order': order,
    'exercises': [for (final e in exercises) e.toMap()],
  };
}

/// Placed routines first, in their order; the rest after them by name.
int compareRoutines(Routine a, Routine b) {
  final x = a.order, y = b.order;
  if (x != y) {
    if (x == null) return 1;
    if (y == null) return -1;
    return x - y;
  }
  return a.name.toLowerCase().compareTo(b.name.toLowerCase());
}

/// The sets done for an exercise the last time it was trained.
class LastPerf {
  LastPerf({
    required this.workoutId,
    required this.date,
    required this.sets,
    this.note,
  });

  final String workoutId;
  final DateTime date;
  final List<SetEntry> sets;
  final String? note;

  factory LastPerf.fromMap(Map<String, dynamic> m) => LastPerf(
    workoutId: m['workoutId'] as String,
    date: readDate(m['date']),
    sets: _maps(m['sets']).map(SetEntry.fromMap).toList(),
    note: m['note'] as String?,
  );

  Map<String, dynamic> toMap() => {
    'workoutId': workoutId,
    'date': date,
    if (note != null) 'note': note,
    'sets': [for (final s in sets) s.toMap()],
  };

  /// The set matching the [index]th set of [sets]: warm-ups line up with
  /// warm-ups and working sets with working sets.
  SetEntry? matching(List<SetEntry> current, int index) {
    final warmup = current[index].warmup;
    final nth = current.take(index).where((s) => s.warmup == warmup).length;
    return sets.where((s) => s.warmup == warmup).elementAtOrNull(nth);
  }
}

class BodyEntry {
  BodyEntry({required this.date, this.weightKg, this.waistCm});

  /// Calendar date as yyyy-MM-dd, which is also the document id.
  final String date;
  final double? weightKg;
  final double? waistCm;

  factory BodyEntry.fromMap(String id, Map<String, dynamic> m) => BodyEntry(
    date: id,
    weightKg: (m['weightKg'] as num?)?.toDouble(),
    waistCm: (m['waistCm'] as num?)?.toDouble(),
  );

  Map<String, dynamic> toMap() => {'weightKg': weightKg, 'waistCm': waistCm};
}
