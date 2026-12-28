import 'package:flutter_test/flutter_test.dart';
import 'package:workout/models.dart';
import 'package:workout/stats.dart';

Workout workout(
  String id,
  DateTime startedAt,
  List<SetEntry> sets, {
  TrackingType type = TrackingType.weighted,
  String exerciseId = 'bench',
  String muscle = 'chest',
}) => Workout(
  id: id,
  name: id,
  startedAt: startedAt,
  finishedAt: startedAt.add(const Duration(minutes: 60)),
  exercises: [
    ExerciseBlock(
      exerciseId: exerciseId,
      name: exerciseId,
      type: type,
      muscle: muscle,
      sets: sets,
    ),
  ],
);

SetEntry set(double? kg, int reps, {bool warmup = false}) =>
    SetEntry(kg: kg, reps: reps, warmup: warmup);

/// A wall-clock time in India.
DateTime ist(int y, int m, int d, [int h = 12, int min = 0]) => DateTime.parse(
  '$y-${'$m'.padLeft(2, '0')}-${'$d'.padLeft(2, '0')}T'
  '${'$h'.padLeft(2, '0')}:${'$min'.padLeft(2, '0')}:00+05:30',
);

void main() {
  group('weeks', () {
    test('run Monday to Sunday in India, whatever the UTC date is', () {
      // 3 Aug 2026 is a Monday.
      final monday = DateTime.utc(2026, 8, 3);
      // Just after midnight Monday in India is still Sunday in UTC.
      expect(weekStart(ist(2026, 8, 3, 0, 10)), monday);
      expect(weekStart(ist(2026, 8, 9, 23, 50)), monday);
      expect(weekStart(ist(2026, 8, 2, 23, 50)), DateTime.utc(2026, 7, 27));
    });

    test('totals skip warm-ups and never count assistance as volume', () {
      final weeks = weeklyStats([
        workout('a', ist(2026, 8, 3), [
          set(40, 10, warmup: true),
          set(100, 5),
          set(100, 4),
        ]),
        workout(
          'b',
          ist(2026, 8, 5),
          [set(30, 8)],
          type: TrackingType.assisted,
          exerciseId: 'pullup',
          muscle: 'lats',
        ),
      ]);
      final week = weeks[DateTime.utc(2026, 8, 3)]!;
      expect(week.workouts, 2);
      expect(week.hardSets, 3);
      expect(week.reps, 17);
      expect(week.volumeKg, 900);
      expect(week.time, const Duration(hours: 2));
      expect(week.hardSetsByMuscle, {'Chest': 2, 'Back': 1});
    });

    test('an edit that moves a workout moves its sets to the other week', () {
      final before = workout('a', ist(2026, 8, 3), [set(100, 5)]);
      final after = workout('a', ist(2026, 8, 2), [set(100, 5)]);
      expect(weeklyStats([before]).keys, [DateTime.utc(2026, 8, 3)]);
      expect(weeklyStats([after]).keys, [DateTime.utc(2026, 7, 27)]);
    });
  });

  group('finish time', () {
    test('keeps the duration of a session that crosses midnight', () {
      final start = ist(2026, 8, 3, 23, 30);
      final now = ist(2026, 8, 4, 0, 20);
      expect(finishTime(start, now), now);
    });

    test('is the start time for a workout moved to an earlier date', () {
      final start = ist(2026, 8, 1, 18);
      expect(finishTime(start, ist(2026, 8, 3, 19)), start);
      expect(finishTime(start, ist(2026, 8, 2, 18)), start);
    });
  });

  group('records', () {
    test('ignore warm-ups and fall back when the best workout is deleted', () {
      final light = workout('a', ist(2026, 8, 3), [
        set(200, 1, warmup: true),
        set(80, 8),
      ]);
      final heavy = workout('b', ist(2026, 8, 5), [set(100, 5)]);
      final both = records([light, heavy])['bench']!;
      expect(both.maxKg, 100);
      expect(both.maxReps, 8);
      expect(both.best1rmKg, closeTo(116.67, 0.01));
      expect(both.bestSetVolumeKg, 640);
      expect(records([light])['bench']!.maxKg, 80);
    });

    test('for assisted exercises less assistance is better', () {
      final r = records([
        workout('a', ist(2026, 8, 3), [
          set(30, 10),
          set(20, 4),
          set(20, 6),
          set(40, 12),
        ], type: TrackingType.assisted),
      ])['bench']!;
      expect(r.minAssistKg, 20);
      expect(r.repsAtMinAssist, 6);
      expect(r.maxReps, 12);
      expect(r.maxKg, isNull);
    });
  });

  group('last performance', () {
    final older = workout('a', ist(2026, 8, 3), [set(80, 8)]);
    final newer = workout('b', ist(2026, 8, 5), [set(90, 5)]);

    test('is the latest by date, not by the order saved', () {
      // "older" comes last, as when a past workout is logged afterwards.
      expect(lastPerfFor('bench', [newer, older])!.workoutId, 'b');
    });

    test('falls back after a delete and disappears with the last one', () {
      expect(lastPerfFor('bench', [older])!.workoutId, 'a');
      expect(lastPerfFor('bench', []), isNull);
    });

    test('lines warm-ups up with warm-ups', () {
      final perf = LastPerf(
        workoutId: 'a',
        date: ist(2026, 8, 3),
        sets: [set(40, 10, warmup: true), set(80, 8), set(80, 6)],
      );
      final current = [SetEntry(), SetEntry(), SetEntry()];
      expect(perf.matching(current, 0)!.reps, 8);
      expect(perf.matching(current, 1)!.reps, 6);
      expect(perf.matching(current, 2), isNull);
      expect(perf.matching([SetEntry(warmup: true)], 0)!.kg, 40);
    });
  });

  test('7-day average covers calendar days, not the last seven entries', () {
    final average = sevenDayAverage([
      BodyEntry(date: '2026-08-01', weightKg: 80),
      BodyEntry(date: '2026-08-02', waistCm: 90),
      BodyEntry(date: '2026-08-07', weightKg: 78),
      BodyEntry(date: '2026-08-08', weightKg: 76),
    ]);
    expect(average['2026-08-01'], 80);
    expect(average['2026-08-02'], isNull);
    expect(average['2026-08-07'], 79);
    expect(average['2026-08-08'], 77);
  });

  test('a workout survives a round trip through the local draft format', () {
    final w = workout('a', ist(2026, 8, 3), [set(72.5, 5)..done = true]);
    final map = w.toMap(withDone: true)
      ..['startedAt'] = w.startedAt.toIso8601String();
    final back = Workout.fromMap('a', map);
    expect(back.startedAt.isAtSameMomentAs(w.startedAt), isTrue);
    expect(back.exercises.single.sets.single.done, isTrue);
    expect(back.exercises.single.sets.single.kg, 72.5);
  });

  group('next open set', () {
    List<ExerciseBlock> blocks(List<bool> first, List<bool> second) => [
      for (final done in [first, second])
        ExerciseBlock(
          exerciseId: 'bench',
          name: 'Bench',
          type: TrackingType.weighted,
          muscle: 'chest',
          sets: [for (final d in done) SetEntry(done: d)],
        ),
    ];

    test('moves forward into the next exercise', () {
      final b = blocks([true, true], [false, false]);
      expect(nextOpenSet(b, b[0].sets[1]), same(b[1].sets[0]));
    });

    test('wraps round to a set skipped earlier', () {
      final b = blocks([false, true], [true, true]);
      expect(nextOpenSet(b, b[1].sets[1]), same(b[0].sets[0]));
    });

    test('starts at the top, and is null once every set is ticked', () {
      final b = blocks([true, false], [false]);
      expect(nextOpenSet(b, null), same(b[0].sets[1]));
      expect(nextOpenSet(blocks([true], [true]), null), isNull);
      expect(nextOpenSet([], null), isNull);
    });
  });

  group('timed and carried sets', () {
    final hold = SetEntry(seconds: 40, done: true);
    final carry = SetEntry(kg: 20, meters: 30, done: true);
    final workouts = [
      workout(
        'a',
        ist(2026, 8, 3),
        [hold],
        type: TrackingType.timed,
        exerciseId: 'plank',
        muscle: 'abdominals',
      ),
      workout(
        'b',
        ist(2026, 8, 4),
        [carry],
        type: TrackingType.distance,
        exerciseId: 'carry',
        muscle: 'forearms',
      ),
    ];

    test('count as hard sets but add no reps or volume', () {
      final week = weeklyStats(workouts).values.single;
      expect(week.hardSets, 2);
      expect(week.reps, 0);
      expect(week.volumeKg, 0);
      expect(week.hardSetsByMuscle, {'Abs': 1, 'Forearms': 1});
    });

    test('keep their own records', () {
      final best = records(workouts);
      expect(best['plank']!.maxSeconds, 40);
      expect(best['plank']!.maxReps, isNull);
      expect(best['carry']!.maxMeters, 30);
      expect(best['carry']!.maxKg, 20);
    });

    test('survive being stored and read back', () {
      final block = ExerciseBlock(
        exerciseId: 'plank',
        name: 'Plank',
        type: TrackingType.timed,
        muscle: 'abdominals',
        sets: [hold, carry],
        target: '3 × 40 s',
      );
      final back = ExerciseBlock.fromMap(block.copy().toMap(withDone: true));
      expect(back.type, TrackingType.timed);
      expect(back.target, '3 × 40 s');
      expect(back.sets[0].seconds, 40);
      expect(back.sets[1].meters, 30);
      expect(back.sets[0].amount(back.type), 40);
    });
  });

  test('routines follow their saved order, then their names', () {
    Routine routine(String name, [int? order]) =>
        Routine(id: name, name: name, exercises: [], order: order);
    final list = [
      routine('new'),
      routine('Legs', 2),
      routine('Arms'),
      routine('Push', 0),
      routine('Pull', 1),
    ]..sort(compareRoutines);
    expect(list.map((r) => r.name), ['Push', 'Pull', 'Legs', 'Arms', 'new']);
    expect(Routine.fromMap('a', routine('a', 3).toMap()).order, 3);
    expect(routine('a').toMap().containsKey('order'), isFalse);
  });

  group('suggested values', () {
    final sets = [
      SetEntry(warmup: true, kg: 40, reps: 10),
      SetEntry(kg: 60, reps: 8),
      SetEntry(),
    ];

    test('come from the set above of the same kind', () {
      final s = suggestion(sets, 2, null);
      expect((s.kg, s.reps), (60, 8));
    });

    test('prefer last time, field by field', () {
      final s = suggestion(sets, 2, SetEntry(reps: 6));
      expect((s.kg, s.reps), (60, 6));
    });

    test('do not take a warm-up as a working set', () {
      final s = suggestion([sets.first, SetEntry()], 1, null);
      expect(s.kg, isNull);
    });
  });

  test('the target hold is read from a routine target', () {
    expect(targetSeconds('Core · 3 × 40 s · rest 1 min'), 40);
    expect(targetSeconds('2 × 25 s each side · rest 1 min'), 25);
    expect(targetSeconds('3 × 12–15 · rest 60–90 s'), isNull);
    expect(targetSeconds(null), isNull);
  });

  test('a weighted hold keeps its weight as a record', () {
    final best = records([
      workout(
        'a',
        ist(2026, 8, 3),
        [SetEntry(kg: 20, seconds: 40, done: true)],
        type: TrackingType.timed,
        exerciseId: 'carry',
      ),
    ]);
    expect(best['carry']!.maxSeconds, 40);
    expect(best['carry']!.maxKg, 20);
  });

  test('notes are kept, and shown with last time', () {
    final logged = workout('a', ist(2026, 8, 3), [
      SetEntry(kg: 60, reps: 8, done: true),
    ], exerciseId: 'bench');
    logged.exercises.single.note = 'Seat at 4';
    final back = ExerciseBlock.fromMap(logged.exercises.single.copy().toMap());
    expect(back.note, 'Seat at 4');

    final perf = lastPerfFor('bench', [logged])!;
    expect(perf.note, 'Seat at 4');
    expect(LastPerf.fromMap({...perf.toMap()}).note, 'Seat at 4');
  });
}
