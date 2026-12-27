import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'plan.dart';
import 'stats.dart';

const schemaVersion = 2;

/// All data lives under users/{uid}. Writes are never awaited: offline, a
/// Firestore write only completes once the server has it, while the local
/// cache (and so the UI) is updated immediately.
class Store extends ChangeNotifier {
  Store(this._db, this.uid, this._seeded, this._prefs) {
    _root = _db.collection('users').doc(uid);
    _listen('workouts', (docs) {
      workouts = [for (final d in docs) Workout.fromMap(d.id, d.data())]
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    });
    _listen('routines', (docs) {
      routines = [for (final d in docs) Routine.fromMap(d.id, d.data())]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    });
    _listen('exercises', (docs) {
      _custom = [
        for (final d in docs) Exercise.fromMap(d.data(), custom: true),
      ];
      _allExercises = null;
    });
    _listen('lastPerf', (docs) {
      lastPerf = {for (final d in docs) d.id: LastPerf.fromMap(d.data())};
    });
    _listen('body', (docs) {
      body = [for (final d in docs) BodyEntry.fromMap(d.id, d.data())]
        ..sort((a, b) => a.date.compareTo(b.date));
    });
  }

  static const _collections = [
    'workouts',
    'routines',
    'exercises',
    'lastPerf',
    'body',
  ];

  static Future<List<Exercise>> loadSeedExercises() async {
    final text = await rootBundle.loadString('assets/exercises.json');
    return [
      for (final m in jsonDecode(text) as List)
        Exercise.fromMap(m as Map<String, dynamic>),
    ];
  }

  final FirebaseFirestore _db;
  final String uid;
  final List<Exercise> _seeded;
  final SharedPreferences _prefs;
  late final DocumentReference<Map<String, dynamic>> _root;
  final _subscriptions = <StreamSubscription<Object?>>[];

  List<Workout> workouts = [];
  List<Routine> routines = [];
  List<Exercise> _custom = [];
  Map<String, LastPerf> lastPerf = {};
  List<BodyEntry> body = [];
  String? error;

  List<Exercise>? _allExercises;
  List<Exercise> get exercises =>
      _allExercises ??= [..._custom, ..._seeded]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  void _listen(
    String collection,
    void Function(List<QueryDocumentSnapshot<Map<String, dynamic>>>) apply,
  ) {
    _subscriptions.add(
      _root
          .collection(collection)
          .snapshots()
          .listen(
            (snapshot) {
              apply(snapshot.docs);
              notifyListeners();
            },
            onError: (Object e) {
              error = 'Could not load $collection: $e';
              notifyListeners();
            },
          ),
    );
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  String newId(String collection) => _root.collection(collection).doc().id;

  DocumentReference<Map<String, dynamic>> _doc(String collection, String id) =>
      _root.collection(collection).doc(id);

  Map<String, dynamic> _stamped(Map<String, dynamic> data) => {
    ...data,
    'schemaVersion': schemaVersion,
    'updatedAt': DateTime.now(),
    'updatedBy': uid,
  };

  void _send(Future<void> write) {
    unawaited(
      write.catchError((Object e) {
        // The server refused the write and the SDK has rolled it back.
        error = 'A change was rejected and undone: $e';
        notifyListeners();
      }),
    );
  }

  // Workouts. The lastPerf docs are rewritten in the same batch.

  void saveWorkout(Workout workout) {
    final old = workouts.where((w) => w.id == workout.id).firstOrNull;
    final after = [...workouts.where((w) => w.id != workout.id), workout];
    final batch = _db.batch()
      ..set(_doc('workouts', workout.id), _stamped(workout.toMap()));
    _writeLastPerf(batch, {
      ...?old?.exerciseIds,
      ...workout.exerciseIds,
    }, after);
    _send(batch.commit());
  }

  void deleteWorkout(Workout workout) {
    // The copy passed in may have unsaved edits, so the stored workout decides
    // which exercises need their last performance recomputed.
    final old = workouts.where((w) => w.id == workout.id).firstOrNull;
    final after = workouts.where((w) => w.id != workout.id).toList();
    final batch = _db.batch()..delete(_doc('workouts', workout.id));
    _writeLastPerf(batch, {
      ...?old?.exerciseIds,
      ...workout.exerciseIds,
    }, after);
    _send(batch.commit());
  }

  void _writeLastPerf(
    WriteBatch batch,
    Set<String> exerciseIds,
    List<Workout> history,
  ) {
    for (final id in exerciseIds) {
      final perf = lastPerfFor(id, history);
      if (perf == null) {
        batch.delete(_doc('lastPerf', id));
      } else {
        batch.set(_doc('lastPerf', id), perf.toMap());
      }
    }
  }

  void saveRoutine(Routine r) =>
      _send(_doc('routines', r.id).set(_stamped(r.toMap())));

  void deleteRoutine(Routine r) => _send(_doc('routines', r.id).delete());

  /// Adds the plan's routines that are missing, so that adding twice does not
  /// overwrite changes made to them. Returns how many were added.
  Future<int> addPlan() async {
    final json = await rootBundle.loadString('assets/plan.json');
    final have = {for (final r in routines) r.id};
    // Just after a reinstall the list here can be empty while the server
    // already has the routines, so ask it before writing over them.
    try {
      final stored = await _root
          .collection('routines')
          .get()
          .timeout(const Duration(seconds: 5));
      have.addAll(stored.docs.map((d) => d.id));
    } catch (_) {
      // Offline: go by what is here.
    }
    final missing = [
      for (final r in planRoutines(json, _seeded))
        if (!have.contains(r.id)) r,
    ];
    missing.forEach(saveRoutine);
    return missing.length;
  }

  void saveExercise(Exercise e) =>
      _send(_doc('exercises', e.id).set(_stamped(e.toMap())));

  void saveBody(BodyEntry e) =>
      _send(_doc('body', e.date).set(_stamped(e.toMap())));

  void deleteBody(BodyEntry e) => _send(_doc('body', e.date).delete());

  // The workout in progress is kept on the device so it survives the app
  // being killed between sets.

  String get _draftKey => 'draft.$uid';

  Workout? get draft {
    final text = _prefs.getString(_draftKey);
    if (text == null) return null;
    final map = jsonDecode(text) as Map<String, dynamic>;
    return Workout.fromMap(map['id'] as String, map);
  }

  void saveDraft(Workout w) {
    _prefs.setString(
      _draftKey,
      jsonEncode({
        'id': w.id,
        ...w.toMap(withDone: true),
      }, toEncodable: (v) => (v as DateTime).toIso8601String()),
    );
  }

  Future<void> clearDraft() async {
    await _prefs.remove(_draftKey);
    notifyListeners();
  }

  void draftChanged() => notifyListeners();

  /// Every stored document, read from the local cache so it works offline.
  Future<String> exportJson() async {
    final out = <String, dynamic>{
      'schemaVersion': schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
    };
    for (final name in _collections) {
      final snapshot = await _root
          .collection(name)
          .get(const GetOptions(source: Source.cache));
      out[name] = {for (final d in snapshot.docs) d.id: d.data()};
    }
    return const JsonEncoder.withIndent('  ', _encode).convert(out);
  }

  static Object? _encode(Object? v) => switch (v) {
    Timestamp t => t.toDate().toUtc().toIso8601String(),
    DateTime d => d.toUtc().toIso8601String(),
    _ => v.toString(),
  };
}
