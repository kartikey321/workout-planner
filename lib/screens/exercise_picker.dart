import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models.dart';

/// Pops with the chosen [Exercise].
class ExercisePicker extends StatefulWidget {
  const ExercisePicker({super.key});

  @override
  State<ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<ExercisePicker> {
  String _query = '';
  String? _group;

  Future<void> _create() async {
    final exercise = await showDialog<Exercise>(
      context: context,
      builder: (_) => _NewExerciseDialog(
        id: 'custom_${StoreScope.read(context).newId('exercises')}',
        name: _query.trim(),
      ),
    );
    if (exercise == null || !mounted) return;
    StoreScope.read(context).saveExercise(exercise);
    Navigator.pop(context, exercise);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final words = _query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    final matches = store.exercises.where((e) {
      if (_group != null && muscleGroup(e.muscle) != _group) return false;
      final name = e.name.toLowerCase();
      return words.every(name.contains);
    }).toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Search exercises',
            border: InputBorder.none,
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'New exercise',
            onPressed: _create,
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (final group in muscleGroups.values.toSet())
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      label: Text(group),
                      selected: _group == group,
                      onSelected: (on) =>
                          setState(() => _group = on ? group : null),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              separatorBuilder: (_, _) =>
                  const Divider(indent: 16, endIndent: 16),
              itemCount: matches.length,
              itemBuilder: (context, i) {
                final e = matches[i];
                final last = store.lastPerf[e.id];
                return ListTile(
                  title: Text(e.name),
                  subtitle: Text(
                    '${muscleGroup(e.muscle)} · ${e.equipment} · ${e.type.name}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: last == null ? null : const Icon(Icons.history),
                  onTap: () => Navigator.pop(context, e),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _NewExerciseDialog extends StatefulWidget {
  const _NewExerciseDialog({required this.id, required this.name});

  final String id;
  final String name;

  @override
  State<_NewExerciseDialog> createState() => _NewExerciseDialogState();
}

class _NewExerciseDialogState extends State<_NewExerciseDialog> {
  late final _name = TextEditingController(text: widget.name);
  String _muscle = 'chest';
  TrackingType _type = TrackingType.weighted;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New exercise'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            DropdownButtonFormField<String>(
              initialValue: _muscle,
              decoration: const InputDecoration(labelText: 'Main muscle'),
              items: [
                for (final m in muscleGroups.keys)
                  DropdownMenuItem(value: m, child: Text(m)),
              ],
              onChanged: (v) => _muscle = v!,
            ),
            DropdownButtonFormField<TrackingType>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Tracking'),
              items: [
                for (final t in TrackingType.values)
                  DropdownMenuItem(value: t, child: Text(t.name)),
              ],
              onChanged: (v) => _type = v!,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _name.text.trim();
            if (name.isEmpty) return;
            Navigator.pop(
              context,
              Exercise(
                id: widget.id,
                name: name,
                muscle: _muscle,
                equipment: 'other',
                type: _type,
                custom: true,
              ),
            );
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
