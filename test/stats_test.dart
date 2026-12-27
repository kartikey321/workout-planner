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
}
