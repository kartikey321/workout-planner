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
    return ListView.builder(
      itemCount: workouts.length,
      itemBuilder: (context, i) {
        final w = workouts[i];
        return ListTile(
          title: Text('${w.name} · ${dayLabel(istDate(w.startedAt))}'),
          subtitle: Text(
            [
              for (final e in w.exercises)
                '${e.sets.where((s) => s.isHard).length} × ${e.name}',
            ].join('\n'),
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
