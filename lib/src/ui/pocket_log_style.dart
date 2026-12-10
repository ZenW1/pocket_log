// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// How the tool's panel appears.
enum PocketLogPresentation {
  /// A draggable bottom sheet. The default.
  bottomSheet,

  /// Covers the whole screen, under the status bar.
  fullScreen,

  /// A panel along the right edge, for tablets, desktop and the web.
  sidePanel,

  /// [sidePanel] on wide screens (see [PocketLogStyle.sidePanelBreakpoint]),
  /// [bottomSheet] otherwise.
  adaptive,
}

/// How the home page lays out its tools.
enum PocketLogHomeLayout {
  /// Square tiles. The default.
  grid,

  /// One row per tool, with room for longer titles.
  list,
}

/// Which theme the panel uses.
enum PocketLogThemeMode {
  /// The tool's own theme, light or dark to match the app. The default.
  /// [PocketLogStyle.theme] is used instead when given.
  auto,

  /// The host app's theme (or [PocketLogStyle.theme] when given).
  inherit,

  /// A light theme of the tool's own, whatever the app uses.
  light,

  /// A dark theme of the tool's own, whatever the app uses.
  dark,
}

/// How the floating button looks and moves.
@immutable
class PocketLogButtonStyle {
  /// Creates a button style; every argument is optional.
  const PocketLogButtonStyle({
    this.size = 48,
    this.icon = Icons.bug_report,
    this.backgroundColor,
    this.foregroundColor,
    this.child,
    this.initialAlignment = const Alignment(1, 0.3),
    this.snapToEdge = true,
    this.margin = 8,
    this.idleOpacity,
    this.idleDelay = const Duration(seconds: 3),
    this.showErrorBadge = true,
    this.tooltip = 'Open debug tool',
  });

  /// The button's diameter.
  final double size;

  /// The button's icon, unless [child] replaces it.
  final IconData icon;

  /// Defaults to graphite.
  final Color? backgroundColor;

  /// Defaults to an off-white.
  final Color? foregroundColor;

  /// Replaces the whole default button; [size] still sets the hit area.
  final Widget? child;

  /// Where the button starts, within the safe area.
  final Alignment initialAlignment;

  /// Whether a dropped button springs to the nearer side. When `false` it
  /// stays where it is let go.
  final bool snapToEdge;

  /// The gap kept between the button and the safe area's edges.
  final double margin;

  /// Fades the button to this opacity after [idleDelay] untouched, so it
  /// stays out of screenshots and the way. `null` keeps it solid.
  final double? idleOpacity;

  /// How long the button waits untouched before fading to [idleOpacity].
  final Duration idleDelay;

  /// Shows how many requests failed since the panel was last opened.
  final bool showErrorBadge;

  /// The screen-reader label.
  final String tooltip;

  /// A copy with the given fields replaced.
  PocketLogButtonStyle copyWith({
    double? size,
    IconData? icon,
    Color? backgroundColor,
    Color? foregroundColor,
    Widget? child,
    Alignment? initialAlignment,
    bool? snapToEdge,
    double? margin,
    double? idleOpacity,
    Duration? idleDelay,
    bool? showErrorBadge,
    String? tooltip,
  }) {
    return PocketLogButtonStyle(
      size: size ?? this.size,
      icon: icon ?? this.icon,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      foregroundColor: foregroundColor ?? this.foregroundColor,
      child: child ?? this.child,
      initialAlignment: initialAlignment ?? this.initialAlignment,
      snapToEdge: snapToEdge ?? this.snapToEdge,
      margin: margin ?? this.margin,
      idleOpacity: idleOpacity ?? this.idleOpacity,
      idleDelay: idleDelay ?? this.idleDelay,
      showErrorBadge: showErrorBadge ?? this.showErrorBadge,
      tooltip: tooltip ?? this.tooltip,
    );
  }
}

/// Everything about how the tool looks. Every field has a default, so pass
/// only what you want to change:
///
/// ```dart
/// PocketLogOverlay(
///   style: const PocketLogStyle(
///     presentation: PocketLogPresentation.adaptive,
///     themeMode: PocketLogThemeMode.dark,
///     button: PocketLogButtonStyle(idleOpacity: 0.4),
///   ),
///   child: child!,
/// )
/// ```
@immutable
class PocketLogStyle {
  /// Creates a style; every argument is optional.
  const PocketLogStyle({
    this.presentation = PocketLogPresentation.bottomSheet,
    this.homeLayout = PocketLogHomeLayout.grid,
    this.themeMode = PocketLogThemeMode.auto,
    this.theme,
    this.seedColor = const Color(0xFF16181D),
    this.button = const PocketLogButtonStyle(),
    this.initialSheetSize = 0.7,
    this.minSheetSize = 0.25,
    this.snapSheetSizes,
    this.sidePanelWidth = 420,
    this.sidePanelBreakpoint = 720,
    this.borderRadius = 16,
    this.barrierColor = const Color(0x4D000000),
    this.barrierDismissible = true,
    this.showTitle = true,
    this.tileExtent = 100,
    this.animationDuration = const Duration(milliseconds: 220),
  })  : assert(minSheetSize > 0 && minSheetSize <= initialSheetSize),
        assert(initialSheetSize <= 1);

  /// How the panel appears: a bottom sheet, full screen or a side panel.
  final PocketLogPresentation presentation;

  /// Whether the home page shows its tools as a grid or a list.
  final PocketLogHomeLayout homeLayout;

  /// Whether the panel uses its own theme (light, dark, or matching the app)
  /// or the app's.
  final PocketLogThemeMode themeMode;

  /// A theme for the panel, used as given with [PocketLogThemeMode.auto] and
  /// [PocketLogThemeMode.inherit].
  final ThemeData? theme;

  /// The accent of the tool's own theme: switches, selection and buttons.
  /// Graphite by default, which leaves colour to status alone.
  final Color seedColor;

  /// How the floating button looks and moves.
  final PocketLogButtonStyle button;

  /// How much of the screen height the bottom sheet first takes.
  final double initialSheetSize;

  /// How far the bottom sheet can be dragged down before it stops.
  final double minSheetSize;

  /// Heights the bottom sheet settles at after a drag, such as
  /// `[0.4, 0.7]`. `null` lets it rest anywhere.
  final List<double>? snapSheetSizes;

  /// The side panel's width, capped at 90% of the screen.
  final double sidePanelWidth;

  /// The screen width from which [PocketLogPresentation.adaptive] uses a side
  /// panel.
  final double sidePanelBreakpoint;

  /// The panel's corner radius.
  final double borderRadius;

  /// The dim layer over the app while the panel is open. Use
  /// `Colors.transparent` to keep the app fully visible.
  final Color barrierColor;

  /// Whether tapping the dim layer closes the panel.
  final bool barrierDismissible;

  /// Whether the home page shows its heading.
  final bool showTitle;

  /// The largest width of a grid tile.
  final double tileExtent;

  /// How long the panel takes to slide in.
  final Duration animationDuration;

  /// [presentation] with [PocketLogPresentation.adaptive] resolved for a screen
  /// [width] wide.
  PocketLogPresentation resolvePresentation(double width) {
    if (presentation != PocketLogPresentation.adaptive) return presentation;
    return width >= sidePanelBreakpoint
        ? PocketLogPresentation.sidePanel
        : PocketLogPresentation.bottomSheet;
  }

  /// A copy with the given fields replaced.
  PocketLogStyle copyWith({
    PocketLogPresentation? presentation,
    PocketLogHomeLayout? homeLayout,
    PocketLogThemeMode? themeMode,
    ThemeData? theme,
    Color? seedColor,
    PocketLogButtonStyle? button,
    double? initialSheetSize,
    double? minSheetSize,
    List<double>? snapSheetSizes,
    double? sidePanelWidth,
    double? sidePanelBreakpoint,
    double? borderRadius,
    Color? barrierColor,
    bool? barrierDismissible,
    bool? showTitle,
    double? tileExtent,
    Duration? animationDuration,
  }) {
    return PocketLogStyle(
      presentation: presentation ?? this.presentation,
      homeLayout: homeLayout ?? this.homeLayout,
      themeMode: themeMode ?? this.themeMode,
      theme: theme ?? this.theme,
      seedColor: seedColor ?? this.seedColor,
      button: button ?? this.button,
      initialSheetSize: initialSheetSize ?? this.initialSheetSize,
      minSheetSize: minSheetSize ?? this.minSheetSize,
      snapSheetSizes: snapSheetSizes ?? this.snapSheetSizes,
      sidePanelWidth: sidePanelWidth ?? this.sidePanelWidth,
      sidePanelBreakpoint: sidePanelBreakpoint ?? this.sidePanelBreakpoint,
      borderRadius: borderRadius ?? this.borderRadius,
      barrierColor: barrierColor ?? this.barrierColor,
      barrierDismissible: barrierDismissible ?? this.barrierDismissible,
      showTitle: showTitle ?? this.showTitle,
      tileExtent: tileExtent ?? this.tileExtent,
      animationDuration: animationDuration ?? this.animationDuration,
    );
  }
}
