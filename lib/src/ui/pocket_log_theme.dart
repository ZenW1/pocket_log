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

/// A lighter shade of [color] that reads on the dark panel.
Color _lighten(Color color) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withLightness(hsl.lightness < 0.6 ? 0.68 : hsl.lightness)
      .toColor();
}

/// The colour of the panel's buttons.
Color iconBlue(BuildContext context) =>
    AppleColors.resolve(AppleColors.blue, Theme.of(context).brightness);

/// The app bar's icon colour, or `null` where the theme colours its app bars:
/// blue could be unreadable there.
IconThemeData? toolbarIcons(BuildContext context) {
  final theme = Theme.of(context);
  final bar = theme.appBarTheme;
  final themed = !theme.useMaterial3 ||
      bar.backgroundColor != null ||
      bar.foregroundColor != null ||
      bar.iconTheme != null ||
      bar.actionsIconTheme != null;
  return themed ? null : IconThemeData(color: iconBlue(context));
}

/// A tool's icon, white on a rounded square of its colour.
class IconBadge extends StatelessWidget {
  /// Shows [icon] on a square of [color], [size] wide.
  const IconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 30,
  });

  /// The icon.
  final IconData icon;

  /// The square's colour, in its light appearance.
  final Color color;

  /// The square's width.
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: ShapeDecoration(
          color: AppleColors.resolve(color, Theme.of(context).brightness),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(size * 0.26),
          ),
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.58),
      );
}
