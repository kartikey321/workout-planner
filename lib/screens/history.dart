import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models.dart';
import '../stats.dart';
import 'common.dart';
import 'editor.dart';

class HistoryTab extends StatelessWidget {
  const HistoryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final workouts = StoreScope.of(context).workouts;
    if (workouts.isEmpty) {
      return const Center(child: Text('Finished workouts appear here.'));
    }
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ListView.separated(
      itemCount: workouts.length,
      separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
      itemBuilder: (context, i) {
        final w = workouts[i];
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          title: Row(
            children: [
              Expanded(child: SectionTitle(w.name)),
              const SizedBox(width: 8),
              Text(dayLabel(istDate(w.startedAt)), style: muted),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              [
                for (final e in w.exercises)
                  '${e.sets.where((s) => s.isHard).length} × ${e.name}',
              ].join('\n'),
              style: muted,
            ),
          ),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => EditorScreen(
                mode: EditorMode.edit,
                // Edit a copy so that backing out changes nothing.
                workout: Workout(
                  id: w.id,
                  name: w.name,
                  startedAt: w.startedAt,
                  finishedAt: w.finishedAt,
                  routineId: w.routineId,
                  exercises: [for (final e in w.exercises) e.copy(done: true)],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
