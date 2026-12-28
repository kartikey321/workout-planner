import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models.dart';
import '../stats.dart';
import 'common.dart';

class StatsTab extends StatefulWidget {
  const StatsTab({super.key});

  @override
  State<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<StatsTab> {
  /// 0 is the current week, 1 the one before, and so on.
  int _weeksAgo = 0;

  @override
  Widget build(BuildContext context) {
    final workouts = StoreScope.of(context).workouts;
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final start = weekStart(DateTime.now())
        .subtract(Duration(days: 7 * _weeksAgo));
    final week = weeklyStats(workouts)[start] ?? WeekStats(start);
    final best = records(workouts).values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final groups = muscleGroups.values.toSet().toList()
      ..sort(
        (a, b) => (week.hardSetsByMuscle[b] ?? 0).compareTo(
          week.hardSetsByMuscle[a] ?? 0,
        ),
      );
    final most = week.hardSetsByMuscle.values.fold(10, (a, b) => b > a ? b : a);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              tooltip: 'Previous week',
              onPressed: () => setState(() => _weeksAgo++),
            ),
            Expanded(
              child: Text(
                '${dayLabel(start)} – '
                '${dayLabel(start.add(const Duration(days: 6)))}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              tooltip: 'Next week',
              onPressed: _weeksAgo == 0
                  ? null
                  : () => setState(() => _weeksAgo--),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          runSpacing: 16,
          children: [
            _total('Workouts', '${week.workouts}'),
            _total('Hard sets', '${week.hardSets}'),
            _total('Reps', '${week.reps}'),
            _total('Volume', '${number(week.volumeKg.roundToDouble())} kg'),
            _total('Time', '${week.time.inMinutes} min'),
          ],
        ),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 16),
        const SectionTitle('Hard sets by muscle'),
        const SizedBox(height: 8),
        for (final group in groups)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(width: 90, child: Text(group)),
                Expanded(
                  child: LinearProgressIndicator(
                    value: (week.hardSetsByMuscle[group] ?? 0) / most,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    backgroundColor: theme.colorScheme.surfaceContainerHigh,
                  ),
                ),
                SizedBox(
                  width: 32,
                  child: Text(
                    '${week.hardSetsByMuscle[group] ?? 0}',
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 16),
        const SectionTitle('Records'),
        if (best.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('No working sets logged yet.', style: muted),
          ),
        for (final r in best) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(r.name),
            subtitle: Text(_describe(r), style: muted),
          ),
          const Divider(),
        ],
      ],
    );
  }

  /// One of three figures in a row.
  Widget _total(String label, String value) {
    final theme = Theme.of(context);
    return FractionallySizedBox(
      widthFactor: 1 / 3,
      child: Column(
        children: [
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  String _describe(ExerciseRecords r) => [
    if (r.type == TrackingType.timed) ...[
      'Longest ${r.maxSeconds ?? 0} s',
      if (r.maxKg != null) 'Heaviest ${number(r.maxKg!)} kg',
    ] else if (r.type == TrackingType.distance) ...[
      if (r.maxKg != null) 'Heaviest ${number(r.maxKg!)} kg',
      'Farthest ${number(r.maxMeters ?? 0)} m',
    ] else if (r.type == TrackingType.assisted) ...[
      if (r.minAssistKg != null)
        'Least assist ${number(r.minAssistKg!)} kg × ${r.repsAtMinAssist}',
      'Most reps ${r.maxReps}',
    ] else if (r.type == TrackingType.bodyweight) ...[
      'Most reps ${r.maxReps}',
      if (r.maxKg != null) 'Most added ${number(r.maxKg!)} kg',
    ] else ...[
      if (r.maxKg != null) 'Heaviest ${number(r.maxKg!)} kg',
      if (r.best1rmKg != null) 'Est. 1RM ${r.best1rmKg!.toStringAsFixed(1)} kg',
      if (r.bestSetVolumeKg != null)
        'Best set ${number(r.bestSetVolumeKg!)} kg',
      if (r.maxKg == null) 'Most reps ${r.maxReps}',
    ],
  ].join(' · ');
}
