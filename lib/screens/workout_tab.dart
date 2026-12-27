import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models.dart';
import 'common.dart';
import 'editor.dart';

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
    final draft = store.draft;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (draft != null)
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: ListTile(
              title: Text('${draft.name} in progress'),
              subtitle: const Text('Tap to resume'),
              trailing: const Icon(Icons.play_arrow),
              onTap: () => _open(context, EditorMode.active, draft),
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () => _start(context),
          icon: const Icon(Icons.add),
          label: const Text('Start empty workout'),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                'Routines',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            TextButton.icon(
              onPressed: () => _editRoutine(context),
              icon: const Icon(Icons.add),
              label: const Text('New routine'),
            ),
          ],
        ),
        if (store.routines.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No routines yet.'),
          ),
        for (final routine in store.routines)
          Card(
            child: ListTile(
              title: Text(routine.name),
              subtitle: Text(
                routine.exercises.map((e) => e.name).join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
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
          ),
      ],
    );
  }
}
