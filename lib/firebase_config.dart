import 'package:flutter/foundation.dart';

/// Debug builds can run against the local Firebase emulators:
///   flutter run --dart-define=EMULATOR=true
/// Release builds ignore the flag.
const useEmulator = kDebugMode && bool.fromEnvironment('EMULATOR');

/// The Android emulator's name for the host machine.
const emulatorHost = '10.0.2.2';
