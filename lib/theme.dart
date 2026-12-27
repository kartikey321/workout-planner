import 'package:material_ui/material_ui.dart';

/// One look for every screen: flat white (or near-black) surfaces, neutral
/// greys, one teal accent and hairlines instead of cards and shadows.
ThemeData appTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  Color pick(int lightValue, int darkValue) =>
      Color(light ? lightValue : darkValue);

  final colors =
      ColorScheme.fromSeed(
        seedColor: Colors.teal,
        brightness: brightness,
      ).copyWith(
        primary: pick(0xFF00695C, 0xFF6FD8C8),
        onPrimary: pick(0xFFFFFFFF, 0xFF00201C),
        surface: pick(0xFFFFFFFF, 0xFF121314),
        onSurface: pick(0xFF1A1C1E, 0xFFE6E8EA),
        onSurfaceVariant: pick(0xFF5F6368, 0xFFA7ADB3),
        surfaceContainerLowest: pick(0xFFFFFFFF, 0xFF0E0F10),
        surfaceContainerLow: pick(0xFFFFFFFF, 0xFF1A1B1D),
        surfaceContainer: pick(0xFFF5F6F7, 0xFF1A1C1E),
        surfaceContainerHigh: pick(0xFFF1F3F4, 0xFF222527),
        surfaceContainerHighest: pick(0xFFE9EBED, 0xFF2C2F32),
        outlineVariant: pick(0xFFE6E8EA, 0xFF2F3336),
      );
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );

  return ThemeData(
    colorScheme: colors,
    appBarTheme: const AppBarTheme(
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: colors.primary.withValues(alpha: 0.12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: rounded,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        foregroundColor: colors.onSurface,
        shape: rounded,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colors.primary,
      foregroundColor: colors.onPrimary,
      elevation: 1,
    ),
  );
}
