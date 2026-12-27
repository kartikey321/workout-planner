import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../stats.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Mon 3 Aug". Pass a calendar date, such as the result of [istDate].
String dayLabel(DateTime day) =>
    '${_weekdays[day.weekday - 1]} ${day.day} ${_months[day.month - 1]}';

String shortDayLabel(DateTime day) => '${day.day} ${_months[day.month - 1]}';

/// 72.5 -> "72.5", 80.0 -> "80".
String number(double v) {
  final text = v.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

String setLabel(TrackingType type, SetEntry set) {
  final reps = set.reps ?? 0;
  final kg = set.kg;
  return switch (type) {
    TrackingType.weighted => '${number(kg ?? 0)} kg × $reps',
    TrackingType.bodyweight =>
      (kg ?? 0) > 0 ? '+${number(kg!)} kg × $reps' : '$reps reps',
    TrackingType.assisted => '−${number(kg ?? 0)} kg × $reps',
  };
}

String kgHeader(TrackingType type) => switch (type) {
  TrackingType.weighted => 'KG',
  TrackingType.bodyweight => '+KG',
  TrackingType.assisted => 'ASSIST KG',
};

Future<bool> confirm(
  BuildContext context,
  String title,
  String message, {
  String action = 'Delete',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// A compact numeric input that follows [value] when it changes from outside.
class NumberField extends StatefulWidget {
  const NumberField({
    super.key,
    required this.value,
    required this.onChanged,
    this.decimal = true,
    this.label,
    this.hint,
  });

  final double? value;
  final ValueChanged<double?> onChanged;
  final bool decimal;
  final String? label;
  final String? hint;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  late final _controller = TextEditingController(text: _format(widget.value));

  String _format(double? v) => v == null ? '' : number(v);

  double? _parse(String text) => double.tryParse(text.replaceAll(',', '.'));

  @override
  void didUpdateWidget(NumberField old) {
    super.didUpdateWidget(old);
    if (_parse(_controller.text) != widget.value) {
      _controller.text = _format(widget.value);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          widget.decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]'),
        ),
      ],
      decoration: InputDecoration(
        isDense: true,
        labelText: widget.label,
        hintText: widget.hint,
      ),
      onChanged: (text) => widget.onChanged(_parse(text)),
    );
  }
}
