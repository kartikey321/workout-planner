import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models.dart';
import '../stats.dart';
import '../store.dart';
import 'common.dart';
import 'exercise_picker.dart';

enum EditorMode {
  /// Logging a workout now. Every change is kept on the device.
  active,

  /// Changing a saved workout.
  edit,

  /// Changing a routine.
  routine,
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.mode, required this.workout});

  final EditorMode mode;
  final Workout workout;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final Workout _workout = widget.workout;
  late final _name = TextEditingController(text: _workout.name);
  late final Store _store = StoreScope.read(context);
  bool _dirty = false;

  EditorMode get _mode => widget.mode;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _change(VoidCallback apply) {
    setState(apply);
    _dirty = true;
    if (_mode == EditorMode.active) _store.saveDraft(_workout);
  }

  Future<void> _addExercise() async {
    final exercise = await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(builder: (_) => const ExercisePicker()),
    );
    if (exercise == null || !mounted) return;
    final block = ExerciseBlock.of(exercise);
    final last = _store.lastPerf[exercise.id];
    if (last != null && last.sets.isNotEmpty) {
      // Same shape as last time, values left empty for the previous column.
      block.sets
        ..clear()
        ..addAll([for (final s in last.sets) SetEntry(warmup: s.warmup)]);
    }
    _change(() => _workout.exercises.add(block));
  }

  void _addSet(ExerciseBlock block) {
    final last = block.sets.lastOrNull;
    _change(() => block.sets.add(SetEntry(reps: last?.reps, kg: last?.kg)));
  }

  void _toggleDone(ExerciseBlock block, int index, bool done) {
    final set = block.sets[index];
    if (!done) {
      _change(() => set.done = false);
      return;
    }
    // Ticking an empty set means "same as last time".
    final previous = _previous(block)?.matching(block.sets, index);
    final reps = set.reps ?? previous?.reps;
    if (reps == null || reps <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Enter reps first')));
      return;
    }
    _change(() {
      set.reps = reps;
      set.kg ??= previous?.kg;
      set.done = true;
    });
  }

  LastPerf? _previous(ExerciseBlock block) {
    final perf = _store.lastPerf[block.exerciseId];
    return perf?.workoutId == _workout.id ? null : perf;
  }

  Future<void> _pickDate() async {
    final current = istDate(_workout.startedAt);
    final today = istDate(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year, today.month, today.day),
    );
    if (picked == null) return;
    // Keep the time of day and duration, move the date.
    final shift = DateTime.utc(
      picked.year,
      picked.month,
      picked.day,
    ).difference(current);
    _change(() {
      _workout.startedAt = _workout.startedAt.add(shift);
      _workout.finishedAt = _workout.finishedAt.add(shift);
    });
  }

  void _saveRoutine() {
    final name = _name.text.trim();
    if (name.isEmpty || _workout.exercises.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A routine needs a name and at least one exercise'),
        ),
      );
      return;
    }
    _store.saveRoutine(
      Routine(id: _workout.id, name: name, exercises: _workout.exercises),
    );
    _dirty = false;
    Navigator.pop(context);
  }

  Future<void> _saveWorkout() async {
    final sets = _workout.exercises.expand((e) => e.sets);
    if (!sets.any((s) => s.done)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Tick at least one set')));
      return;
    }
    final unticked = sets.where((s) => !s.done && s.reps != null).length;
    if (unticked > 0) {
      final ok = await confirm(
        context,
        'Leave out unticked sets?',
        '$unticked set(s) with reps are not ticked and will not be saved.',
        action: 'Save',
      );
      if (!ok || !mounted) return;
    }
    final name = _name.text.trim();
    final active = _mode == EditorMode.active;
    var finished = _workout.finishedAt;
    if (active) {
      // A draft moved to an earlier date has no meaningful end time.
      final now = DateTime.now();
      finished = istDate(now) == istDate(_workout.startedAt)
          ? now
          : _workout.startedAt;
    }
    _store.saveWorkout(
      Workout(
        id: _workout.id,
        name: name.isEmpty ? 'Workout' : name,
        startedAt: _workout.startedAt,
        finishedAt: finished,
        routineId: _workout.routineId,
        exercises: [
          for (final block in _workout.exercises)
            if (block.sets.any((s) => s.done))
              ExerciseBlock(
                exerciseId: block.exerciseId,
                name: block.name,
                type: block.type,
                muscle: block.muscle,
                sets: block.sets.where((s) => s.done).toList(),
              ),
        ],
      ),
    );
    if (active) await _store.clearDraft();
    _dirty = false;
    if (mounted) Navigator.pop(context);
  }

  Future<void> _discard() async {
    final active = _mode == EditorMode.active;
    final ok = await confirm(
      context,
      active ? 'Discard this workout?' : 'Delete this workout?',
      'This cannot be undone.',
      action: active ? 'Discard' : 'Delete',
    );
    if (!ok || !mounted) return;
    if (active) {
      await _store.clearDraft();
    } else {
      _store.deleteWorkout(_workout);
    }
    _dirty = false;
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    StoreScope.of(context); // Rebuild when last performance loads.
    final theme = Theme.of(context);
    return PopScope(
      // An active workout is already saved as a draft, so leaving is safe.
      canPop: _mode == EditorMode.active || !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          if (_mode == EditorMode.active) _store.draftChanged();
          return;
        }
        final leave = await confirm(
          context,
          'Discard changes?',
          'Your edits have not been saved.',
          action: 'Discard',
        );
        if (leave && context.mounted) {
          setState(() => _dirty = false);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(switch (_mode) {
            EditorMode.active => 'Log workout',
            EditorMode.edit => 'Edit workout',
            EditorMode.routine => 'Routine',
          }),
          actions: [
            if (_mode != EditorMode.routine)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: _mode == EditorMode.active ? 'Discard' : 'Delete',
                onPressed: _discard,
              ),
            TextButton(
              onPressed: _mode == EditorMode.routine
                  ? _saveRoutine
                  : _saveWorkout,
              child: Text(_mode == EditorMode.active ? 'Finish' : 'Save'),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 48),
          children: [
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: _mode == EditorMode.routine
                    ? 'Routine name'
                    : 'Workout name',
              ),
              onChanged: (v) => _change(() => _workout.name = v),
            ),
            if (_mode != EditorMode.routine)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event),
                  label: Text(dayLabel(istDate(_workout.startedAt))),
                ),
              ),
            for (final block in _workout.exercises) _block(theme, block),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _addExercise,
              icon: const Icon(Icons.add),
              label: const Text('Add exercise'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _block(ThemeData theme, ExerciseBlock block) {
    final showDone = _mode != EditorMode.routine;
    final previous = _previous(block);
    final header = theme.textTheme.labelSmall;
    var working = 0;
    return Card(
      key: ObjectKey(block),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(block.name, style: theme.textTheme.titleMedium),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Remove exercise',
                  onPressed: () async {
                    if (await confirm(
                      context,
                      'Remove ${block.name}?',
                      'Its sets are removed too.',
                      action: 'Remove',
                    )) {
                      _change(() => _workout.exercises.remove(block));
                    }
                  },
                ),
              ],
            ),
            Row(
              children: [
                SizedBox(width: 40, child: Text('SET', style: header)),
                Expanded(flex: 3, child: Text('PREVIOUS', style: header)),
                Expanded(
                  flex: 2,
                  child: Center(
                    child: Text(kgHeader(block.type), style: header),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: Center(child: Text('REPS', style: header)),
                ),
                if (showDone) const SizedBox(width: 48),
              ],
            ),
            for (final (index, set) in block.sets.indexed)
              _setRow(
                theme,
                block,
                index,
                set.warmup ? 'W' : '${++working}',
                previous?.matching(block.sets, index),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _addSet(block),
                icon: const Icon(Icons.add),
                label: const Text('Add set'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _setRow(
    ThemeData theme,
    ExerciseBlock block,
    int index,
    String label,
    SetEntry? previous,
  ) {
    final set = block.sets[index];
    return Dismissible(
      key: ObjectKey(set),
      direction: DismissDirection.endToStart,
      background: Container(
        color: theme.colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) => _change(() => block.sets.remove(set)),
      child: Container(
        color: set.done && _mode == EditorMode.active
            ? theme.colorScheme.secondaryContainer
            : null,
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                // Tap the set number to mark it as a warm-up.
                onPressed: () => _change(() => set.warmup = !set.warmup),
                child: Text(label),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                previous == null ? '–' : setLabel(block.type, previous),
                style: theme.textTheme.bodySmall,
              ),
            ),
            Expanded(
              flex: 2,
              child: NumberField(
                value: set.kg,
                onChanged: (v) => _change(() => set.kg = v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: NumberField(
                value: set.reps?.toDouble(),
                decimal: false,
                onChanged: (v) => _change(() => set.reps = v?.toInt()),
              ),
            ),
            if (_mode != EditorMode.routine)
              SizedBox(
                width: 48,
                child: Checkbox(
                  value: set.done,
                  onChanged: (v) => _toggleDone(block, index, v ?? false),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
