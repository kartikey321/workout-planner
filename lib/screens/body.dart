import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models.dart';
import '../stats.dart';
import 'common.dart';

const _waistColor = Colors.orange;

class BodyTab extends StatefulWidget {
  const BodyTab({super.key});

  @override
  State<BodyTab> createState() => _BodyTabState();
}

class _BodyTabState extends State<BodyTab> {
  /// Days shown on the chart, or null for everything.
  int? _range = 90;

  Future<void> _edit([BodyEntry? existing]) async {
    final store = StoreScope.read(context);
    final today = istDate(DateTime.now());
    var day = existing == null ? today : parseDateKey(existing.date);
    if (existing == null) {
      final picked = await showDatePicker(
        context: context,
        helpText: 'Date of measurement',
        initialDate: DateTime(today.year, today.month, today.day),
        firstDate: DateTime(2000),
        lastDate: DateTime(today.year, today.month, today.day),
      );
      if (picked == null || !mounted) return;
      day = DateTime.utc(picked.year, picked.month, picked.day);
    }
    // One document per date, so start from whatever that date already has.
    final current =
        existing ?? store.body.where((e) => e.date == dateKey(day)).firstOrNull;
    var weight = current?.weightKg;
    var waist = current?.waistCm;
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(dayLabel(day)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NumberField(
              value: weight,
              label: 'Body weight (kg)',
              onChanged: (v) => weight = v,
            ),
            NumberField(
              value: waist,
              label: 'Waist (cm)',
              onChanged: (v) => waist = v,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save != true) return;
    if (weight == null && waist == null) return;
    store.saveBody(
      BodyEntry(date: dateKey(day), weightKg: weight, waistCm: waist),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final theme = Theme.of(context);
    final average = sevenDayAverage(store.body);
    final cutoff = _range == null
        ? null
        : istDate(DateTime.now()).subtract(Duration(days: _range! - 1));
    final visible = store.body
        .where((e) => cutoff == null || !parseDateKey(e.date).isBefore(cutoff))
        .toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: 'Add measurement',
        onPressed: _edit,
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
        children: [
          Center(
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 90, label: Text('3 months')),
                ButtonSegment(value: 365, label: Text('1 year')),
                ButtonSegment(value: 0, label: Text('All')),
              ],
              selected: {_range ?? 0},
              onSelectionChanged: (s) =>
                  setState(() => _range = s.first == 0 ? null : s.first),
            ),
          ),
          const SizedBox(height: 12),
          if (visible.isEmpty)
            const SizedBox(
              height: 220,
              child: Center(child: Text('No measurements in this range.')),
            )
          else
            SizedBox(
              height: 260,
              child: CustomPaint(
                size: Size.infinite,
                painter: _BodyChart(
                  entries: visible,
                  average: average,
                  weightColor: theme.colorScheme.primary,
                  textColor: theme.colorScheme.onSurfaceVariant,
                  gridColor: theme.colorScheme.outlineVariant,
                ),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            children: [
              _legend(theme.colorScheme.primary, 'Weight, 7-day average (kg)'),
              _legend(
                theme.colorScheme.primary.withValues(alpha: 0.4),
                'Weigh-ins',
              ),
              _legend(_waistColor, 'Waist (cm, right axis)'),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(),
          for (final e in store.body.reversed) ...[
            ListTile(
              contentPadding: const EdgeInsets.only(left: 4),
              title: Text(dayLabel(parseDateKey(e.date))),
              subtitle: Text(
                [
                  if (e.weightKg != null) '${number(e.weightKg!)} kg',
                  if (average[e.date] != null)
                    '7-day avg ${average[e.date]!.toStringAsFixed(1)}',
                  if (e.waistCm != null) 'waist ${number(e.waistCm!)} cm',
                ].join(' · '),
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              onTap: () => _edit(e),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Delete',
                onPressed: () async {
                  if (await confirm(
                    context,
                    'Delete measurement?',
                    dayLabel(parseDateKey(e.date)),
                  )) {
                    store.deleteBody(e);
                  }
                },
              ),
            ),
            const Divider(),
          ],
        ],
      ),
    );
  }

  Widget _legend(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 10, color: color),
      const SizedBox(width: 4),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

/// Weight on the left axis, waist on the right, sharing one date axis.
class _BodyChart extends CustomPainter {
  _BodyChart({
    required this.entries,
    required this.average,
    required this.weightColor,
    required this.textColor,
    required this.gridColor,
  });

  final List<BodyEntry> entries;
  final Map<String, double> average;
  final Color weightColor;
  final Color textColor;
  final Color gridColor;

  static const _side = 40.0;
  static const _bottom = 20.0;
  static const _top = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Rect.fromLTRB(
      _side,
      _top,
      size.width - _side,
      size.height - _bottom,
    );
    final first = parseDateKey(entries.first.date);
    final days = parseDateKey(entries.last.date).difference(first).inDays;

    double x(BodyEntry e) => days == 0
        ? area.center.dx
        : area.left +
              area.width * parseDateKey(e.date).difference(first).inDays / days;

    final weights = [
      for (final e in entries)
        if (e.weightKg != null) ...[e.weightKg!, average[e.date]!],
    ];
    final waists = [
      for (final e in entries)
        if (e.waistCm != null) e.waistCm!,
    ];
    final weightAxis = _Axis.of(weights);
    final waistAxis = _Axis.of(waists);

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = area.bottom - area.height * i / 4;
      canvas.drawLine(Offset(area.left, y), Offset(area.right, y), grid);
      if (weightAxis != null) {
        _text(canvas, weightAxis.label(i), Offset(0, y - 7), weightColor);
      }
      if (waistAxis != null) {
        _text(
          canvas,
          waistAxis.label(i),
          Offset(area.right + 6, y - 7),
          _waistColor,
        );
      }
    }
    _text(canvas, shortDayLabel(first), Offset(area.left, area.bottom + 4));
    if (days > 0) {
      _text(
        canvas,
        shortDayLabel(parseDateKey(entries.last.date)),
        Offset(area.right - 36, area.bottom + 4),
      );
    }

    void series(
      _Axis? axis,
      double? Function(BodyEntry) value,
      Color color, {
      bool line = true,
    }) {
      if (axis == null) return;
      final points = [
        for (final e in entries)
          if (value(e) case final v?)
            Offset(x(e), area.bottom - area.height * axis.fraction(v)),
      ];
      if (line && points.length > 1) {
        canvas.drawPath(
          Path()..addPolygon(points, false),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      final dot = Paint()..color = color;
      for (final p in points) {
        canvas.drawCircle(p, line ? (points.length == 1 ? 4 : 2) : 3, dot);
      }
    }

    series(
      weightAxis,
      (e) => e.weightKg,
      weightColor.withValues(alpha: 0.4),
      line: false,
    );
    series(
      weightAxis,
      (e) => e.weightKg == null ? null : average[e.date],
      weightColor,
    );
    series(waistAxis, (e) => e.waistCm, _waistColor);
  }

  void _text(Canvas canvas, String text, Offset at, [Color? color]) {
    TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(color: color ?? textColor, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )
      ..layout()
      ..paint(canvas, at)
      ..dispose();
  }

  @override
  bool shouldRepaint(_BodyChart old) => true;
}

class _Axis {
  _Axis(this.low, this.high);

  final double low;
  final double high;

  static _Axis? of(List<double> values) {
    if (values.isEmpty) return null;
    var low = (values.reduce(min) - 0.5).floorToDouble();
    var high = (values.reduce(max) + 0.5).ceilToDouble();
    // Four gridlines, so keep the span a multiple of four for whole labels.
    final span = ((high - low) / 4).ceil() * 4.0;
    high = low + span;
    return _Axis(low, high);
  }

  double fraction(double v) => (v - low) / (high - low);

  String label(int step) => number(low + (high - low) * step / 4);
}
