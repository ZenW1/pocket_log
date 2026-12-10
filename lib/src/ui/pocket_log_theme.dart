// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Apple's system colours, as the Human Interface Guidelines list them
/// (updated June 2025), in their light appearance. [resolve] gives the dark
/// one.
abstract final class AppleColors {
  /// systemBlue.
  static const blue = Color(0xFF0088FF);

  /// systemGreen.
  static const green = Color(0xFF34C759);

  /// systemIndigo.
  static const indigo = Color(0xFF6155F5);

  /// systemOrange.
  static const orange = Color(0xFFFF8D28);

  /// systemPink.
  static const pink = Color(0xFFFF2D55);

  /// systemPurple.
  static const purple = Color(0xFFCB30E0);

  /// systemRed.
  static const red = Color(0xFFFF383C);

  /// systemTeal.
  static const teal = Color(0xFF00C3D0);

  /// systemYellow.
  static const yellow = Color(0xFFFFCC00);

  /// systemMint.
  static const mint = Color(0xFF00C8B3);

  /// systemCyan.
  static const cyan = Color(0xFF00C0E8);

  /// systemBrown.
  static const brown = Color(0xFFAC7F5E);

  /// systemGray.
  static const gray = Color(0xFF8E8E93);

  static final _dark = <Color, Color>{
    blue: Color(0xFF0091FF),
    green: Color(0xFF30D158),
    indigo: Color(0xFF6D7CFF),
    orange: Color(0xFFFF9230),
    pink: Color(0xFFFF375F),
    purple: Color(0xFFDB34F2),
    red: Color(0xFFFF4245),
    teal: Color(0xFF00D2E0),
    yellow: Color(0xFFFFD600),
    mint: Color(0xFF00DAC3),
    cyan: Color(0xFF3CD3FE),
    brown: Color(0xFFB78A66),
    gray: Color(0xFF8E8E93),
  };

  /// [color] in the appearance for [brightness]: a system colour swaps to
  /// its dark variant, any other colour is lightened a little for dark.
  static Color resolve(Color color, Brightness brightness) {
    if (brightness == Brightness.light) return color;
    return _dark[color] ?? _lighten(color);
  }
}

/// The panel's own look, after iOS: grouped grey backgrounds with white
/// cards (black and charcoal in dark), Apple's system colours, a blue
/// accent and green switches.
ThemeData pocketLogTheme(Brightness brightness, Color seed) {
  final dark = brightness == Brightness.dark;
  final n = dark ? _Neutrals.dark : _Neutrals.light;
  final accent = AppleColors.resolve(seed, brightness);
  final onAccent =
      ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
          ? Colors.white
          : _Neutrals.light.ink;
  final error = AppleColors.resolve(AppleColors.red, brightness);
  final green = AppleColors.resolve(AppleColors.green, brightness);

  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
  ).copyWith(
    primary: accent,
    onPrimary: onAccent,
    primaryContainer: accent.withValues(alpha: dark ? 0.24 : 0.14),
    onPrimaryContainer: accent,
    secondary: n.muted,
    onSecondary: n.card,
    secondaryContainer: n.fill,
    onSecondaryContainer: n.ink,
    tertiary: accent,
    onTertiary: onAccent,
    error: error,
    onError: Colors.white,
    errorContainer: error.withValues(alpha: dark ? 0.18 : 0.10),
    onErrorContainer: error,
    surface: n.grouped,
    onSurface: n.ink,
    onSurfaceVariant: n.muted,
    surfaceDim: n.grouped,
    surfaceBright: n.card,
    surfaceContainerLowest: n.card,
    surfaceContainerLow: n.card,
    surfaceContainer: n.fill,
    surfaceContainerHigh: n.fillStrong,
    surfaceContainerHighest: n.fillStrong,
    outline: n.outline,
    outlineVariant: n.separator,
    inverseSurface: n.ink,
    onInverseSurface: n.card,
    inversePrimary: accent,
    surfaceTint: Colors.transparent,
    shadow: Colors.black,
    scrim: Colors.black,
  );

  final base = ThemeData(colorScheme: scheme, brightness: brightness);
  final text = base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: n.grouped,
    canvasColor: n.grouped,
    dividerColor: n.separator,
    splashFactory: InkRipple.splashFactory,
    textTheme: text.copyWith(
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: n.grouped,
      foregroundColor: n.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      iconTheme: IconThemeData(color: accent),
      actionsIconTheme: IconThemeData(color: accent),
      titleTextStyle: text.titleMedium?.copyWith(
        color: n.ink,
        fontWeight: FontWeight.w600,
        fontSize: 17,
      ),
    ),
    dividerTheme:
        DividerThemeData(color: n.separator, thickness: 0.5, space: 1),
    iconTheme: IconThemeData(color: n.muted),
    listTileTheme: ListTileThemeData(iconColor: n.muted),
    chipTheme: ChipThemeData(
      backgroundColor: n.fill,
      selectedColor: accent,
      checkmarkColor: Colors.white,
      side: BorderSide.none,
      labelStyle: text.labelLarge?.copyWith(color: n.ink, fontSize: 12),
      secondaryLabelStyle:
          text.labelLarge?.copyWith(color: Colors.white, fontSize: 12),
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: n.fill,
      hintStyle: TextStyle(color: n.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? green : n.fillStrong,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? n.fillStrong : n.ink,
      contentTextStyle: const TextStyle(color: Colors.white),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: n.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: onAccent,
      elevation: 2,
      shape: const CircleBorder(),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
  );
}

/// A lighter shade of [color] that reads on the dark panel.
Color _lighten(Color color) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withLightness(hsl.lightness < 0.6 ? 0.68 : hsl.lightness)
      .toColor();
}

class _Neutrals {
  const _Neutrals({
    required this.grouped,
    required this.card,
    required this.fill,
    required this.fillStrong,
    required this.separator,
    required this.outline,
    required this.muted,
    required this.ink,
  });

  /// systemGroupedBackground.
  final Color grouped;

  /// secondarySystemGroupedBackground: cards and rows.
  final Color card;

  /// A field or an unselected chip on the grouped background.
  final Color fill;

  /// A stronger fill: an off switch.
  final Color fillStrong;

  /// An opaque separator.
  final Color separator;

  /// Outlines, where one is needed.
  final Color outline;

  /// Secondary label, a little darker than Apple's for small text.
  final Color muted;

  /// Label.
  final Color ink;

  static const light = _Neutrals(
    grouped: Color(0xFFF2F2F7),
    card: Color(0xFFFFFFFF),
    fill: Color(0xFFE3E3E8),
    fillStrong: Color(0xFFD1D1D6),
    separator: Color(0xFFD8D8DC),
    outline: Color(0xFFAEAEB2),
    muted: Color(0xFF6E6E73),
    ink: Color(0xFF1D1D1F),
  );

  static const dark = _Neutrals(
    grouped: Color(0xFF000000),
    card: Color(0xFF1C1C1E),
    fill: Color(0xFF2C2C2E),
    fillStrong: Color(0xFF3A3A3C),
    separator: Color(0xFF38383A),
    outline: Color(0xFF636366),
    muted: Color(0xFF98989F),
    ink: Color(0xFFF5F5F7),
  );
}

/// Colours that carry meaning, tuned for the current brightness. Work with
/// any theme, the panel's own or the app's.
///
/// Text uses Apple's increased-contrast variants on light backgrounds, where
/// the standard green and orange are too faint for small type; fills use
/// the standard system colours.
class PocketLogTones {
  const PocketLogTones._({
    required this.brightness,
    required this.success,
    required this.warning,
    required this.error,
    required this.muted,
    required this.ink,
    required this.card,
  });

  /// The tones for the theme around [context].
  factory PocketLogTones.of(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;
    return PocketLogTones._(
      brightness: theme.brightness,
      success: dark ? const Color(0xFF30D158) : const Color(0xFF248A3D),
      warning: dark ? const Color(0xFFFF9230) : const Color(0xFFC93400),
      error: dark ? const Color(0xFFFF4245) : const Color(0xFFD70015),
      muted: colors.onSurfaceVariant,
      ink: colors.onSurface,
      card: colors.surfaceContainerLowest,
    );
  }

  /// Light or dark.
  final Brightness brightness;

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

  /// Rows and cards on the grouped background.
  final Color card;

  /// The colour for an HTTP [status] code.
  Color forStatus(int status) => status >= 400
      ? error
      : status >= 300
          ? muted
          : success;

  /// A system colour in this appearance, for fills and badges.
  Color system(Color color) => AppleColors.resolve(color, brightness);

  /// The system colour for an HTTP [method].
  Color forMethod(String method) => system(switch (method.toUpperCase()) {
        'GET' => AppleColors.blue,
        'POST' => AppleColors.green,
        'PUT' => AppleColors.orange,
        'PATCH' => AppleColors.purple,
        'DELETE' => AppleColors.red,
        _ => AppleColors.gray,
      });

  /// Readable text in [color] on a light tint of it.
  Color textOn(Color color) => brightness == Brightness.dark
      ? color
      : Color.alphaBlend(Colors.black.withValues(alpha: 0.28), color);
}

/// Digits that line up in columns.
const tabularFigures = [FontFeature.tabularFigures()];
