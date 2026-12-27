// The starting routines in assets/plan.json.

import 'dart:convert';

import 'models.dart';

/// Builds the routines in [json], with their sets left empty so that each one
/// shows what was done last time.
List<Routine> planRoutines(String json, List<Exercise> exercises) {
  final byId = {for (final e in exercises) e.id: e};
  return [
    for (final routine in jsonDecode(json) as List)
      Routine(
        id: routine['id'] as String,
        name: routine['name'] as String,
        exercises: [
          for (final item in routine['exercises'] as List)
            ExerciseBlock.of(byId[item['id']]!)
              ..target = item['target'] as String
              ..sets.addAll([
                for (var i = 1; i < (item['sets'] as int); i++) SetEntry(),
              ]),
        ],
      ),
  ];
}
