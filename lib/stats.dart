// Everything here is derived from the workouts themselves, so edits and deletes
// can never leave a running total behind.

import 'models.dart';

/// Asia/Kolkata is UTC+05:30 all year, so no time zone database is needed.
const _istOffset = Duration(hours: 5, minutes: 30);

/// The Indian calendar date of [t], as midnight UTC so date maths is exact.
DateTime istDate(DateTime t) {
  final ist = t.toUtc().add(_istOffset);
  return DateTime.utc(ist.year, ist.month, ist.day);
}

/// The Monday of the week (Monday to Sunday, IST) containing [t].
DateTime weekStart(DateTime t) {
  final day = istDate(t);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

/// When a workout being logged ended. [startedAt] may have been moved to an
/// earlier date, in which case there is no meaningful end time.
DateTime finishTime(DateTime startedAt, DateTime now) =>
    now.difference(startedAt) < const Duration(hours: 24) ? now : startedAt;

String dateKey(DateTime day) => day.toIso8601String().substring(0, 10);

DateTime parseDateKey(String key) => DateTime.parse('${key}T00:00:00Z');

class WeekStats {
  WeekStats(this.start);

  /// Monday.
  final DateTime start;
  int workouts = 0;
  int hardSets = 0;
  int reps = 0;

  /// External load lifted in working sets. Assistance never counts.
  double volumeKg = 0;
  Duration time = Duration.zero;
  final Map<String, int> hardSetsByMuscle = {};
}

Map<DateTime, WeekStats> weeklyStats(Iterable<Workout> workouts) {
  final weeks = <DateTime, WeekStats>{};
  for (final w in workouts) {
    final start = weekStart(w.startedAt);
    final week = weeks.putIfAbsent(start, () => WeekStats(start));
    week.workouts++;
    week.time += w.finishedAt.difference(w.startedAt);
    for (final block in w.exercises) {
      for (final set in block.sets.where((s) => s.isHard)) {
        week.hardSets++;
        // Timed and carried sets have no reps, so they add neither.
        if (block.type == TrackingType.timed ||
            block.type == TrackingType.distance) {
          // Counted as a hard set only.
        } else {
          week.reps += set.reps ?? 0;
          if (block.type != TrackingType.assisted) {
            week.volumeKg += (set.kg ?? 0) * (set.reps ?? 0);
          }
        }
        final group = muscleGroup(block.muscle);
        week.hardSetsByMuscle[group] = (week.hardSetsByMuscle[group] ?? 0) + 1;
      }
    }
  }
  return weeks;
}

/// Epley estimate, only for sets short enough for it to mean something.
double? estimated1rm(double kg, int reps) {
  if (kg <= 0 || reps <= 0 || reps > 12) return null;
  return reps == 1 ? kg : kg * (1 + reps / 30);
}

class ExerciseRecords {
  ExerciseRecords(this.exerciseId, this.name, this.type);

  final String exerciseId;
  String name;
  final TrackingType type;

  /// Longest hold (timed) and farthest carry (distance).
  int? maxSeconds;
  double? maxMeters;

  /// Heaviest load (weighted, distance) or added load (bodyweight).
  double? maxKg;
  double? best1rmKg;
  double? bestSetVolumeKg;
  int? maxReps;

  /// Assisted only: the least help needed, and the most reps done with it.
  double? minAssistKg;
  int? repsAtMinAssist;

  void _add(SetEntry set) {
    final kg = set.kg ?? 0;
    if (type == TrackingType.timed) {
      final seconds = set.seconds ?? 0;
      if (seconds > (maxSeconds ?? 0)) maxSeconds = seconds;
      if (kg > (maxKg ?? 0)) maxKg = kg;
      return;
    }
    if (type == TrackingType.distance) {
      final meters = set.meters ?? 0;
      if (meters > (maxMeters ?? 0)) maxMeters = meters;
      if (kg > (maxKg ?? 0)) maxKg = kg;
      return;
    }
    final reps = set.reps ?? 0;
    if (reps <= 0) return;
    if (maxReps == null || reps > maxReps!) maxReps = reps;
    if (type == TrackingType.assisted) {
      if (set.kg == null) return;
      if (minAssistKg == null || kg < minAssistKg!) {
        minAssistKg = kg;
        repsAtMinAssist = reps;
      } else if (kg == minAssistKg && reps > repsAtMinAssist!) {
        repsAtMinAssist = reps;
      }
      return;
    }
    if (kg <= 0) return;
    if (maxKg == null || kg > maxKg!) maxKg = kg;
    if (type != TrackingType.weighted) return;
    final orm = estimated1rm(kg, reps);
    if (orm != null && (best1rmKg == null || orm > best1rmKg!)) best1rmKg = orm;
    final volume = kg * reps;
    if (bestSetVolumeKg == null || volume > bestSetVolumeKg!) {
      bestSetVolumeKg = volume;
    }
  }
}

Map<String, ExerciseRecords> records(Iterable<Workout> workouts) {
  final out = <String, ExerciseRecords>{};
  for (final w in workouts) {
    for (final block in w.exercises) {
      for (final set in block.sets.where((s) => s.isHard)) {
        (out[block.exerciseId] ??= ExerciseRecords(
          block.exerciseId,
          block.name,
          block.type,
        ))._add(set);
      }
    }
  }
  return out;
}

/// The latest session (by start time, not save time) containing [exerciseId].
LastPerf? lastPerfFor(String exerciseId, Iterable<Workout> workouts) {
  Workout? latest;
  for (final w in workouts) {
    if (!w.exerciseIds.contains(exerciseId)) continue;
    if (latest == null || w.startedAt.isAfter(latest.startedAt)) latest = w;
  }
  if (latest == null) return null;
  final blocks = [
    for (final block in latest.exercises)
      if (block.exerciseId == exerciseId) block,
  ];
  final notes = [
    for (final block in blocks)
      if ((block.note ?? '').isNotEmpty) block.note!,
  ];
  return LastPerf(
    workoutId: latest.id,
    date: latest.startedAt,
    sets: [for (final block in blocks) ...block.sets],
    note: notes.isEmpty ? null : notes.join(' · '),
  );
}

/// For each day with a weigh-in, the mean of the weigh-ins in the seven
/// calendar days ending that day.
Map<String, double> sevenDayAverage(Iterable<BodyEntry> entries) {
  final weighed = entries.where((e) => e.weightKg != null).toList();
  final out = <String, double>{};
  for (final entry in weighed) {
    final end = parseDateKey(entry.date);
    final start = end.subtract(const Duration(days: 6));
    final window = weighed.where((e) {
      final day = parseDateKey(e.date);
      return !day.isBefore(start) && !day.isAfter(end);
    }).toList();
    out[entry.date] =
        window.fold(0.0, (sum, e) => sum + e.weightKg!) / window.length;
  }
  return out;
}

/// The first unticked set after [current] in workout order, wrapping to the
/// start. With no [current] it is the first one. Null when all are ticked.
SetEntry? nextOpenSet(List<ExerciseBlock> blocks, SetEntry? current) {
  final sets = [for (final block in blocks) ...block.sets];
  final from = sets.indexWhere((s) => identical(s, current));
  for (var n = 1; n <= sets.length; n++) {
    final set = sets[(from + n) % sets.length];
    if (!set.done) return set;
  }
  return null;
}

/// The values to offer for the empty fields of the [index]th set: those of
/// [last] time's matching set, else of the nearest set above of the same kind.
SetEntry suggestion(List<SetEntry> sets, int index, SetEntry? last) {
  final warmup = sets[index].warmup;
  final above = [
    for (final s in sets.take(index))
      if (s.warmup == warmup) s,
  ].reversed;
  T? first<T extends Object>(T? Function(SetEntry) value) =>
      (last == null ? null : value(last)) ??
      above.map(value).nonNulls.firstOrNull;
  return SetEntry(
    warmup: warmup,
    reps: first((s) => s.reps),
    kg: first((s) => s.kg),
    seconds: first((s) => s.seconds),
    meters: first((s) => s.meters),
  );
}

/// The hold to aim for in a target such as "3 × 40 s · rest 1 min".
int? targetSeconds(String? target) {
  final match = RegExp(r'× (\d+) s\b').firstMatch(target ?? '');
  return match == null ? null : int.parse(match.group(1)!);
}
