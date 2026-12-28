import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../device.dart';
import '../main.dart';
import '../models.dart';
import '../stats.dart';
import '../store.dart';
import 'common.dart';
import 'exercise_picker.dart';
import 'reorder.dart';
import 'set_panel.dart';

enum EditorMode {
  /// Logging a workout now. Every change is kept on the device.
  active,

  /// Changing a saved workout.
  edit,

  /// Changing a routine.
  routine,
}

enum _Menu { date, discard }

// Column widths shared by the table header and its rows.
const _setWidth = 40.0;
const _kgWidth = 68.0;
const _repsWidth = 48.0;
const _tickWidth = 48.0;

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

  /// The set shown in the bottom panel. Null only while there are no sets.
  SetEntry? _selected;
  final _rowKeys = Expando<GlobalKey>();

  /// The set being timed, and when its stopwatch starts counting.
  SetEntry? _timedSet;
  DateTime? _timerStart;

  /// Time to get into position before the stopwatch counts.
  static const _getReady = Duration(seconds: 5);

  EditorMode get _mode => widget.mode;

  Iterable<SetEntry> get _sets => _workout.exercises.expand((e) => e.sets);

  @override
  void initState() {
    super.initState();
    _selected = _fallbackSelection();
  }

  double _keyboard = 0;

  /// Whether a note or a target is being typed, up among the sets.
  bool _typingInTable = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The keyboard takes room from the table, which can hide the set in hand.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // Unless the keyboard is for a field in the table, which must stay put.
    if (keyboard > _keyboard && !_typingInTable) _showSelected();
    _keyboard = keyboard;
  }

  @override
  void dispose() {
    if (_timedSet != null) keepScreenOn(false);
    _name.dispose();
    super.dispose();
  }

  SetEntry? _fallbackSelection() => _mode == EditorMode.active
      ? nextOpenSet(_workout.exercises, null) ?? _sets.lastOrNull
      : _sets.firstOrNull;

  /// Where the selected set is, or null if nothing is selected.
  (ExerciseBlock, int)? _locateSelected() {
    for (final block in _workout.exercises) {
      final index = block.sets.indexWhere((s) => identical(s, _selected));
      if (index >= 0) return (block, index);
    }
    return null;
  }

  void _change(VoidCallback apply) {
    setState(apply);
    _dirty = true;
    if (_mode == EditorMode.active) _store.saveDraft(_workout);
  }

  void _startTimer(SetEntry set) {
    FocusManager.instance.primaryFocus?.unfocus();
    keepScreenOn(true);
    setState(() {
      _timedSet = set;
      _timerStart = DateTime.now().add(_getReady);
    });
  }

  /// Stops the stopwatch and, if it counted, writes the time to its set.
  void _stopTimer({bool keep = true}) {
    final set = _timedSet;
    if (set == null) return;
    final seconds = DateTime.now().difference(_timerStart!).inSeconds;
    keepScreenOn(false);
    _timedSet = null;
    _timerStart = null;
    if (keep && seconds > 0) {
      _change(() => set.seconds = seconds);
    } else {
      setState(() {});
    }
  }

  void _select(SetEntry? set) {
    if (!identical(set, _timedSet)) _stopTimer();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _selected = set);
    _showSelected();
  }

  /// Scrolls the selected row into view, only if it is off screen.
  void _showSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final set = _selected;
      final row = set == null ? null : _rowKeys[set]?.currentContext;
      if (row == null) return;
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(
          row,
          alignmentPolicy: policy,
          duration: const Duration(milliseconds: 200),
        );
      }
    });
  }

  Future<void> _reorder() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final order = await showReorderSheet(
      context,
      title: 'Reorder exercises',
      items: _workout.exercises,
      label: (e) => e.name,
    );
    if (!mounted || listEquals(order, _workout.exercises)) return;
    _change(
      () => _workout.exercises
        ..clear()
        ..addAll(order),
    );
    _showSelected();
  }

  Future<void> _addExercise() async {
    _stopTimer();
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
    _change(() {
      _workout.exercises.add(block);
      // Adding several exercises up front must not move off the first one.
      final waiting = _locateSelected() != null && !_selected!.done;
      if (!waiting || _mode == EditorMode.routine) {
        _selected = block.sets.first;
      }
    });
    _showSelected();
  }

  void _addSet(ExerciseBlock block) {
    _stopTimer();
    // Copy what the row above shows, entered or suggested.
    final last = block.sets.lastOrNull;
    final shown = last == null
        ? null
        : _suggested(block, block.sets.length - 1);
    final set = SetEntry(
      reps: last?.reps ?? shown?.reps,
      kg: last?.kg ?? shown?.kg,
      seconds: last?.seconds ?? shown?.seconds,
      meters: last?.meters ?? shown?.meters,
    );
    FocusManager.instance.primaryFocus?.unfocus();
    _change(() {
      block.sets.add(set);
      _selected = set;
    });
    _showSelected();
  }

  void _removeSet(ExerciseBlock block, SetEntry set) {
    if (identical(set, _timedSet)) _stopTimer(keep: false);
    _change(() {
      block.sets.remove(set);
      if (identical(set, _selected)) _selected = _fallbackSelection();
    });
  }

  Future<void> _removeExercise(ExerciseBlock block) async {
    final ok = await confirm(
      context,
      'Remove ${block.name}?',
      'Its sets are removed too.',
      action: 'Remove',
    );
    if (!ok || !mounted) return;
    if (block.sets.any((s) => identical(s, _timedSet))) {
      _stopTimer(keep: false);
    }
    _change(() {
      _workout.exercises.remove(block);
      if (_locateSelected() == null) _selected = _fallbackSelection();
    });
  }

  /// What the empty fields of a set show, and take on when it is ticked.
  SetEntry _suggested(ExerciseBlock block, int index) => suggestion(
    block.sets,
    index,
    _previous(block)?.matching(block.sets, index),
  );

  /// Ticks a set. Ticking an empty set takes the suggested values.
  void _tick(ExerciseBlock block, int index) {
    final set = block.sets[index];
    if (identical(set, _timedSet)) _stopTimer();
    final suggested = _suggested(block, index);
    final amount = set.amount(block.type) ?? suggested.amount(block.type);
    if (amount == null || amount <= 0) {
      _select(set); // The panel asks for it.
      return;
    }
    final wasSelected = identical(set, _selected);
    _change(() {
      set.reps ??= suggested.reps;
      set.seconds ??= suggested.seconds;
      set.meters ??= suggested.meters;
      set.kg ??= suggested.kg;
      set.done = true;
      if (wasSelected) {
        _selected = nextOpenSet(_workout.exercises, set) ?? set;
      }
    });
    if (wasSelected) _showSelected();
  }

  void _untick(SetEntry set) {
    _change(() {
      set.done = false;
      _selected ??= set;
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

  /// A message that stays clear of the bottom panel, unlike a snack bar.
  Future<void> _tell(String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  void _saveRoutine() {
    final name = _name.text.trim();
    if (name.isEmpty || _workout.exercises.isEmpty) {
      _tell('A routine needs a name and at least one exercise');
      return;
    }
    _store.saveRoutine(
      Routine(id: _workout.id, name: name, exercises: _workout.exercises),
    );
    _dirty = false;
    Navigator.pop(context);
  }

  Future<void> _saveWorkout() async {
    _stopTimer();
    if (!_sets.any((s) => s.done)) {
      await _tell('Tick at least one set');
      return;
    }
    final unticked = [
      for (final block in _workout.exercises)
        ...block.sets.where((s) => !s.done && s.amount(block.type) != null),
    ].length;
    if (unticked > 0) {
      final ok = await confirm(
        context,
        'Leave out unticked sets?',
        '$unticked filled-in set(s) are not ticked and will not be saved.',
        action: 'Save',
      );
      if (!ok || !mounted) return;
    }
    final name = _name.text.trim();
    final active = _mode == EditorMode.active;
    final finished = active
        ? finishTime(_workout.startedAt, DateTime.now())
        : _workout.finishedAt;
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
                target: block.target,
                note: block.note?.trim(),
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
    _stopTimer(keep: false);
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
    final selected = _locateSelected();
    return PopScope(
      // An active workout is already saved as a draft, so leaving is safe.
      canPop: _mode == EditorMode.active || !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          _stopTimer();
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
        appBar: _appBar(theme),
        body: Column(
          children: [
            Expanded(
              // Not a ListView: every row must exist to be scrolled to.
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: (focused) =>
                    setState(() => _typingInTable = focused),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final block in _workout.exercises)
                        _block(theme, block),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
                        child: OutlinedButton(
                          onPressed: _addExercise,
                          child: const Text('Add exercise'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Typing above needs the room, and the panel is for sets. The field
            // keeps focus when Back hides the keyboard, so check both.
            if (selected != null &&
                !(_typingInTable &&
                    MediaQuery.viewInsetsOf(context).bottom > 0))
              _panel(selected.$1, selected.$2),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _appBar(ThemeData theme) {
    return AppBar(
      titleSpacing: 0,
      title: TextField(
        controller: _name,
        textCapitalization: TextCapitalization.sentences,
        style: theme.textTheme.titleLarge,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: _mode == EditorMode.routine
              ? 'Routine name'
              : 'Workout name',
        ),
        onChanged: (v) => _change(() => _workout.name = v),
      ),
      actions: [
        TextButton(
          onPressed: _mode == EditorMode.routine ? _saveRoutine : _saveWorkout,
          child: Text(_mode == EditorMode.active ? 'Finish' : 'Save'),
        ),
        if (_mode != EditorMode.routine)
          PopupMenuButton<_Menu>(
            onSelected: (item) => item == _Menu.date ? _pickDate() : _discard(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _Menu.date,
                child: Text('Date: ${dayLabel(istDate(_workout.startedAt))}'),
              ),
              PopupMenuItem(
                value: _Menu.discard,
                child: Text(
                  _mode == EditorMode.active
                      ? 'Discard workout'
                      : 'Delete workout',
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _block(ThemeData theme, ExerciseBlock block) {
    final showTick = _mode != EditorMode.routine;
    final previous = _previous(block);
    final header = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    var working = 0;
    return Column(
      key: ObjectKey(block),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, top: 8),
          child: Row(
            children: [
              Expanded(child: SectionTitle(block.name)),
              if (_workout.exercises.length > 1)
                IconButton(
                  icon: const Icon(Icons.swap_vert, size: 20),
                  color: theme.colorScheme.onSurfaceVariant,
                  tooltip: 'Reorder exercises',
                  onPressed: _reorder,
                ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                color: theme.colorScheme.onSurfaceVariant,
                tooltip: 'Remove exercise',
                onPressed: () => _removeExercise(block),
              ),
            ],
          ),
        ),
        if (_mode == EditorMode.routine)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: TextFormField(
              initialValue: block.target,
              style: theme.textTheme.bodySmall,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Target, such as 3 × 8–12 · rest 2 min',
              ),
              onChanged: (v) => _change(() => block.target = v.trim()),
            ),
          )
        else if ((block.target ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Text(block.target!, style: header),
          ),
        if (_mode != EditorMode.routine)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: TextFormField(
              initialValue: block.note,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                // Last time's note shows until something is typed.
                hintText: previous?.note == null
                    ? 'Add note'
                    : 'Last note: ${previous!.note}',
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                hintMaxLines: 3,
              ),
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              onChanged: (v) => _change(() => block.note = v),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              SizedBox(
                width: _setWidth,
                child: Center(child: Text('Set', style: header)),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text('Previous', style: header)),
              SizedBox(
                width: _kgWidth,
                child: Center(child: Text(kgHeader(block.type), style: header)),
              ),
              SizedBox(
                width: _repsWidth,
                child: Center(
                  child: Text(amountHeader(block.type), style: header),
                ),
              ),
              if (showTick) const SizedBox(width: _tickWidth),
            ],
          ),
        ),
        const SizedBox(height: 4),
        for (final (index, set) in block.sets.indexed)
          _setRow(
            theme,
            block,
            index,
            set.warmup ? 'W' : '${++working}',
            previous?.matching(block.sets, index),
          ),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => _addSet(block),
          child: const Text('Add set'),
        ),
      ],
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
    final colors = theme.colorScheme;
    final selected = identical(set, _selected);
    final tinted = set.done && _mode == EditorMode.active;
    final value = theme.textTheme.titleMedium!;
    // Values not entered yet show last time's, greyed.
    final hint = value.copyWith(color: colors.onSurfaceVariant);
    final amber = theme.brightness == Brightness.light
        ? const Color(0xFF9A5B00)
        : const Color(0xFFFFB95C);
    final suggested = _suggested(block, index);
    final kg = set.kg ?? suggested.kg;
    final amount = set.amount(block.type) ?? suggested.amount(block.type);

    return Dismissible(
      key: ObjectKey(set),
      direction: DismissDirection.endToStart,
      background: Container(
        color: colors.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) => _removeSet(block, set),
      child: Container(
        key: _rowKeys[set] ??= GlobalKey(),
        // The outline is drawn on top, so selecting a row does not resize it.
        foregroundDecoration: selected
            ? BoxDecoration(
                border: Border.all(color: colors.primary, width: 2),
                borderRadius: BorderRadius.circular(8),
              )
            : null,
        decoration: BoxDecoration(
          color: tinted
              ? Color.alphaBlend(
                  colors.primary.withValues(alpha: 0.10),
                  colors.surface,
                )
              : colors.surface,
          borderRadius: BorderRadius.circular(8),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                child: InkWell(
                  onTap: () => _select(set),
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        SizedBox(
                          width: _setWidth,
                          child: Center(
                            child: Text(
                              label,
                              style: set.warmup
                                  ? value.copyWith(color: amber)
                                  : value,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            previous == null
                                ? '–'
                                : setLabel(block.type, previous),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: _kgWidth,
                          child: Center(
                            child: Text(
                              kg == null ? '–' : number(kg),
                              style: set.kg == null ? hint : value,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: _repsWidth,
                          child: Center(
                            child: Text(
                              amount == null ? '–' : number(amount.toDouble()),
                              style: set.amount(block.type) == null
                                  ? hint
                                  : value,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_mode != EditorMode.routine)
              SizedBox(
                width: _tickWidth,
                height: 48,
                child: Transform.scale(
                  scale: 1.3,
                  child: Checkbox(
                    value: set.done,
                    semanticLabel: 'Set $label done',
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    onChanged: (v) =>
                        v == true ? _tick(block, index) : _untick(set),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _panel(ExerciseBlock block, int index) {
    final set = block.sets[index];
    final previous = _previous(block)?.matching(block.sets, index);
    final suggested = _suggested(block, index);
    final working = block.sets.take(index + 1).where((s) => !s.warmup).length;
    final setName = set.warmup ? 'Warm-up' : 'Set $working';
    final amount = set.amount(block.type) ?? suggested.amount(block.type) ?? 0;

    final String? action;
    final VoidCallback? onAction;
    if (_mode == EditorMode.routine) {
      action = null;
      onAction = null;
    } else if (set.done) {
      // Changes to a ticked set apply at once, so there is nothing to save.
      final next = nextOpenSet(_workout.exercises, set);
      if (next != null) {
        action = 'Next set';
        onAction = () => _select(next);
      } else {
        action = _mode == EditorMode.active ? 'All sets logged' : null;
        onAction = null;
      }
    } else if (amount > 0) {
      action = 'Log ${setName.toLowerCase()}';
      onAction = () {
        FocusManager.instance.primaryFocus?.unfocus();
        _tick(block, index);
      };
    } else {
      action = switch (block.type) {
        TrackingType.timed => 'Enter a time',
        TrackingType.distance => 'Enter a distance',
        _ => 'Enter reps',
      };
      onAction = null;
    }

    return SetPanel(
      set: set,
      type: block.type,
      title: '$setName · ${block.name}',
      suggested: suggested,
      targetSeconds: targetSeconds(block.target) ?? suggested.seconds,
      previousText: previous == null
          ? 'No previous set'
          : 'Last ${setLabel(block.type, previous)}',
      onWarmup: (v) => _change(() => set.warmup = v),
      onKg: (v) => _change(() => set.kg = v),
      onReps: (v) => _change(() => set.reps = v),
      onSeconds: (v) => _change(() => set.seconds = v),
      onMeters: (v) => _change(() => set.meters = v),
      timerStart: identical(set, _timedSet) ? _timerStart : null,
      onTimerStart: _mode == EditorMode.routine ? null : () => _startTimer(set),
      onTimerStop: _stopTimer,
      action: action,
      onAction: onAction,
    );
  }
}
