import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models.dart';
import 'common.dart';
import 'editor.dart';
import 'reorder.dart';

class WorkoutTab extends StatelessWidget {
  const WorkoutTab({super.key});

  Future<void> _open(BuildContext context, EditorMode mode, Workout workout) =>
      Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => EditorScreen(mode: mode, workout: workout),
        ),
      );

  Future<void> _start(BuildContext context, {Routine? routine}) async {
    final store = StoreScope.read(context);
    if (store.draft != null) {
      final discard = await confirm(
        context,
        'Discard the workout in progress?',
        'Only one workout can be open at a time.',
        action: 'Discard',
      );
      if (!discard || !context.mounted) return;
      await store.clearDraft();
      if (!context.mounted) return;
    }
    final now = DateTime.now();
    final workout = Workout(
      id: store.newId('workouts'),
      name: routine?.name ?? 'Workout',
      startedAt: now,
      finishedAt: now,
      routineId: routine?.id,
      exercises: [
        for (final e in routine?.exercises ?? const <ExerciseBlock>[])
          e.copy(done: false),
      ],
    );
    store.saveDraft(workout);
    store.draftChanged();
    await _open(context, EditorMode.active, workout);
  }

  Future<void> _reorder(BuildContext context) async {
    final store = StoreScope.read(context);
    final before = store.routines;
    final order = await showReorderSheet(
      context,
      title: 'Reorder routines',
      items: before,
      label: (r) => r.name,
    );
    if (!listEquals(order, before)) store.reorderRoutines(order);
  }

  /// Routines reuse the workout editor, so wrap one in a throwaway workout.
  Future<void> _editRoutine(BuildContext context, [Routine? routine]) {
    final store = StoreScope.read(context);
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    return _open(
      context,
      EditorMode.routine,
      Workout(
        id: routine?.id ?? store.newId('routines'),
        name: routine?.name ?? '',
        startedAt: epoch,
        finishedAt: epoch,
        exercises: [
          for (final e in routine?.exercises ?? const <ExerciseBlock>[])
            e.copy(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = Theme.of(context).colorScheme;
    final draft = store.draft;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (draft != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Material(
              color: colors.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                title: Text('${draft.name} in progress'),
                subtitle: const Text('Tap to resume'),
                trailing: Icon(Icons.play_arrow, color: colors.primary),
                onTap: () => _open(context, EditorMode.active, draft),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () => _start(context),
            child: const Text('Start empty workout'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 8, 0),
          child: Row(
            children: [
              const Expanded(child: SectionTitle('Routines')),
              if (store.routines.length > 1)
                IconButton(
                  icon: const Icon(Icons.swap_vert, size: 20),
                  color: colors.onSurfaceVariant,
                  tooltip: 'Reorder routines',
                  onPressed: () => _reorder(context),
                ),
              TextButton(
                onPressed: () => _editRoutine(context),
                child: const Text('New routine'),
              ),
            ],
          ),
        ),
        if (store.routines.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'No routines yet.',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ),
        for (final routine in store.routines) ...[
          ListTile(
            title: Text(routine.name),
            subtitle: Text(
              routine.exercises.map((e) => e.name).join(', '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            onTap: () => _start(context, routine: routine),
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'edit') {
                  await _editRoutine(context, routine);
                } else if (await confirm(
                  context,
                  'Delete ${routine.name}?',
                  'Past workouts are kept.',
                )) {
                  store.deleteRoutine(routine);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ),
          const Divider(indent: 16, endIndent: 16),
        ],
      ],
    );
  }
}
