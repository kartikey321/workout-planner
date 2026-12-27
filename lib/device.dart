import 'package:flutter/services.dart';

/// The two things the stopwatch needs from the phone. See MainActivity.kt.
const _channel = MethodChannel('in.mahawarkartikey.workout/device');

/// Stops the screen timing out while a hold is being timed.
Future<void> keepScreenOn(bool on) => _call('keepScreenOn', on);

/// A short, firm vibration, felt with the phone lying on the floor.
Future<void> buzz() => _call('buzz');

Future<void> _call(String method, [Object? argument]) async {
  try {
    await _channel.invokeMethod<void>(method, argument);
  } on MissingPluginException {
    // No phone behind this run, such as in a widget test.
  }
}
