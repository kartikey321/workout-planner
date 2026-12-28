import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../device.dart';
import '../models.dart';
import 'common.dart';

/// Room for a labelled stepper, so the panel keeps its height while timing.
const _inputHeight = 76.0;

/// The editor fixed under the set table: change one set with big buttons.
class SetPanel extends StatelessWidget {
  const SetPanel({
    super.key,
    required this.set,
    required this.type,
    required this.title,
    required this.suggested,
    required this.targetSeconds,
    required this.previousText,
    required this.onWarmup,
    required this.onKg,
    required this.onReps,
    required this.onSeconds,
    required this.onMeters,
    required this.timerStart,
    required this.onTimerStart,
    required this.onTimerStop,
    required this.action,
    required this.onAction,
  });

  final SetEntry set;
  final TrackingType type;
  final String title;

  /// What to show, and step from, while a value is still empty.
  final SetEntry suggested;

  /// Where the stopwatch buzzes a second time.
  final int? targetSeconds;
  final String previousText;
  final ValueChanged<bool> onWarmup;
  final ValueChanged<double?> onKg;
  final ValueChanged<int?> onReps;
  final ValueChanged<int?> onSeconds;
  final ValueChanged<double?> onMeters;

  /// When the stopwatch for this set starts counting, or null if stopped.
  final DateTime? timerStart;

  /// Null where there is nothing to time, as when editing a routine.
  final VoidCallback? onTimerStart;
  final VoidCallback onTimerStop;

  /// Label of the main button, or null to leave the button out.
  final String? action;

  /// Null disables the button.
  final VoidCallback? onAction;

  static const _kgStep = 2.5;
  static const _secondsStep = 5;
  static const _metersStep = 5;

  /// Steps from what the row shows: the entered value, else the suggested one.
  double _stepped(num? value, num? last, num by) {
    final from = (value ?? last ?? 0).toDouble();
    // Round so that repeated steps do not collect decimal noise.
    return max(0, ((from + by) * 100).round() / 100);
  }

  Widget _kg() => _Stepper(
    label: kgHeader(type),
    // A new field per set, so no text carries over.
    fieldKey: ObjectKey(set),
    value: set.kg,
    hint: suggested.kg == null ? null : number(suggested.kg!),
    decimal: true,
    onChanged: onKg,
    onLess: () => onKg(_stepped(set.kg, suggested.kg, -_kgStep)),
    onMore: () => onKg(_stepped(set.kg, suggested.kg, _kgStep)),
  );

  Widget _reps() => _Stepper(
    label: 'Reps',
    fieldKey: ObjectKey(set),
    value: set.reps?.toDouble(),
    hint: suggested.reps?.toString(),
    decimal: false,
    onChanged: (v) => onReps(v?.toInt()),
    onLess: () => onReps(_stepped(set.reps, suggested.reps, -1).toInt()),
    onMore: () => onReps(_stepped(set.reps, suggested.reps, 1).toInt()),
  );

  Widget _seconds() => _Stepper(
    label: 'Seconds',
    fieldKey: ObjectKey(set),
    value: set.seconds?.toDouble(),
    hint: suggested.seconds?.toString(),
    decimal: false,
    onChanged: (v) => onSeconds(v?.toInt()),
    onLess: () => onSeconds(
      _stepped(set.seconds, suggested.seconds, -_secondsStep).toInt(),
    ),
    onMore: () => onSeconds(
      _stepped(set.seconds, suggested.seconds, _secondsStep).toInt(),
    ),
  );

  Widget _meters() => _Stepper(
    label: 'Metres',
    fieldKey: ObjectKey(set),
    value: set.meters,
    hint: suggested.meters == null ? null : number(suggested.meters!),
    decimal: false,
    onChanged: onMeters,
    onLess: () =>
        onMeters(_stepped(set.meters, suggested.meters, -_metersStep)),
    onMore: () => onMeters(_stepped(set.meters, suggested.meters, _metersStep)),
  );

  // Weights run longer than counts, so they get more room.
  Widget _pair(Widget left, Widget right) => Row(
    children: [
      Expanded(flex: 6, child: left),
      const SizedBox(width: 8),
      Expanded(flex: 5, child: right),
    ],
  );

  Widget _inputs() {
    if (timerStart != null) {
      return _Clock(
        key: ValueKey(timerStart),
        start: timerStart!,
        target: targetSeconds,
      );
    }
    return switch (type) {
      TrackingType.timed => _pair(_kg(), _seconds()),
      TrackingType.distance => _pair(_kg(), _meters()),
      _ => _pair(_kg(), _reps()),
    };
  }

  /// The main button, with the stopwatch beside it for a timed set.
  Widget _actions(ThemeData theme) {
    final running = timerStart != null;
    final label = running ? 'Stop' : action;
    final startable =
        !running && type == TrackingType.timed && onTimerStart != null;
    final main = label == null
        ? null
        : FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              textStyle: theme.textTheme.titleMedium,
            ),
            onPressed: running ? onTimerStop : onAction,
            child: Text(label),
          );
    if (!startable) return main ?? const SizedBox.shrink();
    final start = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: theme.textTheme.titleMedium,
      ),
      onPressed: onTimerStart,
      icon: const Icon(Icons.timer_outlined),
      label: const Text('Start'),
    );
    if (main == null) return start;
    return Row(
      children: [
        Expanded(flex: 4, child: start),
        const SizedBox(width: 8),
        Expanded(flex: 5, child: main),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(
                          previousText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('Warm-up'),
                    selected: set.warmup,
                    onSelected: onWarmup,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              // A minimum, so large system text can still grow.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _inputHeight),
                child: _inputs(),
              ),
              const SizedBox(height: 8),
              _actions(theme),
            ],
          ),
        ),
      ),
    );
  }
}

/// "1:05" for 65 seconds.
String clockText(int seconds) =>
    '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}';

/// Counts down to [start], then up from it. Buzzes when counting begins and
/// again on reaching [target].
class _Clock extends StatefulWidget {
  const _Clock({super.key, required this.start, required this.target});

  final DateTime start;
  final int? target;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late final Timer _timer;
  late bool _counting = _elapsed >= Duration.zero;
  late bool _reached = _passedTarget;

  Duration get _elapsed => DateTime.now().difference(widget.start);

  bool get _passedTarget {
    final target = widget.target;
    return target != null && target > 0 && _elapsed.inSeconds >= target;
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!_counting && _elapsed >= Duration.zero) {
        _counting = true;
        buzz();
      }
      if (!_reached && _passedTarget) {
        _reached = true;
        buzz();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final elapsed = _elapsed;
    final target = widget.target;
    final waiting = elapsed.isNegative;
    final note = waiting
        ? 'Get ready'
        : target != null && target > 0
        ? 'Target ${clockText(target)}'
        : 'Holding';
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          waiting
              ? '${(-elapsed.inMilliseconds / 1000).ceil()}'
              : clockText(elapsed.inSeconds),
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: _reached ? colors.primary : colors.onSurface,
          ),
        ),
        Text(
          note,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// A number with a minus and a plus button. Tap the number to type it.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.fieldKey,
    required this.value,
    required this.hint,
    required this.decimal,
    required this.onChanged,
    required this.onLess,
    required this.onMore,
  });

  final String label;
  final Key fieldKey;
  final double? value;
  final String? hint;
  final bool decimal;
  final ValueChanged<double?> onChanged;
  final VoidCallback onLess;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.headlineSmall!.copyWith(
      fontWeight: FontWeight.w500,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Material(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.remove),
                  tooltip: 'Less $label',
                  onPressed: onLess,
                ),
                Expanded(
                  child: NumberField(
                    key: fieldKey,
                    value: value,
                    decimal: decimal,
                    selectOnTap: true,
                    style: style,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: hint,
                      hintStyle: style.copyWith(color: colors.onSurfaceVariant),
                    ),
                    onChanged: onChanged,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: 'More $label',
                  onPressed: onMore,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
