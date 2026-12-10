// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The panel's own look: cool graphite neutrals, one accent, and colour kept
/// for meaning (failed, pending, succeeded).
///
/// The accent is [seed] as given in light mode and a lighter shade of it in
/// dark mode; with the default graphite seed the panel is monochrome apart
/// from status colours.
ThemeData pocketLogTheme(Brightness brightness, Color seed) {
  final dark = brightness == Brightness.dark;
  final n = dark ? _Neutrals.dark : _Neutrals.light;
  final accent = dark ? _lighten(seed) : seed;
  final onAccent =
      ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
          ? Colors.white
          : _Neutrals.light.ink;
  final error = dark ? const Color(0xFFF07A7A) : const Color(0xFFC73B3B);

  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
  ).copyWith(
    primary: accent,
    onPrimary: onAccent,
    primaryContainer: n.high,
    onPrimaryContainer: n.ink,
    secondary: n.muted,
    onSecondary: n.surface,
    secondaryContainer: n.highest,
    onSecondaryContainer: n.ink,
    tertiary: accent,
    onTertiary: onAccent,
    error: error,
    onError: dark ? n.surface : Colors.white,
    errorContainer: error.withValues(alpha: dark ? 0.16 : 0.10),
    onErrorContainer: error,
    surface: n.surface,
    onSurface: n.ink,
    onSurfaceVariant: n.muted,
    surfaceDim: n.lowest,
    surfaceBright: n.surface,
    surfaceContainerLowest: n.lowest,
    surfaceContainerLow: n.low,
    surfaceContainer: n.container,
    surfaceContainerHigh: n.high,
    surfaceContainerHighest: n.highest,
    outline: n.outline,
    outlineVariant: n.hairline,
    inverseSurface: n.ink,
    onInverseSurface: n.surface,
    inversePrimary: dark ? seed : _lighten(seed),
    surfaceTint: Colors.transparent,
    shadow: Colors.black,
    scrim: Colors.black,
  );

  final base = ThemeData(colorScheme: scheme, brightness: brightness);
  final text = base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: n.surface,
    canvasColor: n.surface,
    dividerColor: n.hairline,
    splashFactory: InkRipple.splashFactory,
    textTheme: text.copyWith(
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: n.surface,
      foregroundColor: n.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: IconThemeData(color: n.ink),
      actionsIconTheme: IconThemeData(color: n.muted),
      titleTextStyle: text.titleMedium?.copyWith(
        color: n.ink,
        fontWeight: FontWeight.w600,
        fontSize: 17,
      ),
    ),
    dividerTheme: DividerThemeData(color: n.hairline, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: n.muted),
    listTileTheme: ListTileThemeData(iconColor: n.muted),
    chipTheme: ChipThemeData(
      backgroundColor: n.surface,
      selectedColor: n.highest,
      checkmarkColor: n.ink,
      side: BorderSide(color: n.hairline),
      labelStyle: text.labelLarge?.copyWith(color: n.ink, fontSize: 12),
      secondaryLabelStyle:
          text.labelLarge?.copyWith(color: n.ink, fontSize: 12),
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: n.container,
      hintStyle: TextStyle(color: n.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.transparent
            : n.outline,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: n.ink,
      contentTextStyle: TextStyle(color: n.surface),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: n.low,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: n.hairline),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: n.ink,
      foregroundColor: n.surface,
      elevation: 2,
    ),
  );
}

/// A lighter shade of [color] that reads on the dark panel.
Color _lighten(Color color) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withLightness(hsl.lightness < 0.72 ? 0.78 : hsl.lightness)
      .withSaturation(hsl.saturation * 0.85)
      .toColor();
}

class _Neutrals {
  const _Neutrals({
    required this.lowest,
    required this.surface,
    required this.low,
    required this.container,
    required this.high,
    required this.highest,
    required this.hairline,
    required this.outline,
    required this.muted,
    required this.ink,
  });

  final Color lowest;
  final Color surface;
  final Color low;
  final Color container;
  final Color high;
  final Color highest;
  final Color hairline;
  final Color outline;
  final Color muted;
  final Color ink;

  static const light = _Neutrals(
    lowest: Color(0xFFFFFFFF),
    surface: Color(0xFFFAFAFB),
    low: Color(0xFFF2F3F5),
    container: Color(0xFFECEDF0),
    high: Color(0xFFE5E7EB),
    highest: Color(0xFFDDE0E5),
    hairline: Color(0xFFE3E5E9),
    outline: Color(0xFF9399A4),
    muted: Color(0xFF5A606C),
    ink: Color(0xFF16181D),
  );

  static const dark = _Neutrals(
    lowest: Color(0xFF0E0F11),
    surface: Color(0xFF141518),
    low: Color(0xFF1A1B1F),
    container: Color(0xFF1F2125),
    high: Color(0xFF26282D),
    highest: Color(0xFF2E3036),
    hairline: Color(0xFF2A2C32),
    outline: Color(0xFF5F6570),
    muted: Color(0xFF9EA4AF),
    ink: Color(0xFFE8E9EC),
  );
}

/// Colours that carry meaning, tuned for the current brightness. Work with
/// any theme, the panel's own or the app's.
class PocketLogTones {
  const PocketLogTones._({
    required this.success,
    required this.warning,
    required this.error,
    required this.muted,
    required this.ink,
    required this.number,
  });

  /// The tones for the theme around [context].
  factory PocketLogTones.of(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;
    return PocketLogTones._(
      success: dark ? const Color(0xFF6DC28E) : const Color(0xFF2B7A4B),
      warning: dark ? const Color(0xFFE3A94F) : const Color(0xFF9A5B06),
      error: colors.error,
      muted: colors.onSurfaceVariant,
      ink: colors.onSurface,
      number: dark ? const Color(0xFF93B4EE) : const Color(0xFF2F5BB5),
    );
  }

  /// A finished, successful request.
  final Color success;

  /// Something to notice: pending, simulated, a warning.
  final Color warning;

  /// A failure.
  final Color error;

  /// Secondary text.
  final Color muted;

  /// Primary text.
  final Color ink;

  /// Numbers and literals in JSON.
  final Color number;

  /// The colour for an HTTP [status] code.
  Color forStatus(int status) => status >= 400
      ? error
      : status >= 300
          ? muted
          : success;
}

/// Digits that line up in columns.
const tabularFigures = [FontFeature.tabularFigures()];
