// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The built-in tools the sheet can show.
enum PocketLogFeature {
  /// HTTP, socket and event log.
  network,

  /// Network simulation: offline, delays and fake errors.
  simulate,

  /// `debugPrint` output and errors, once captured.
  console,

  /// The app's route stack.
  navigation,

  /// The map passed as `appInfo`. Shown only when there is one.
  appInfo,

  /// A tile that hides the floating button.
  hideButton,
}

/// A tile on the debug sheet's home grid.
///
/// Give it a [pageBuilder] to open a page inside the sheet (build it with
/// `PocketLogPage`), or an [onTap] to run an action in place — switch the
/// language, clear a session, fire a test notification.
class PocketLogItem {
  /// Creates a tile. It needs an [onTap] or a [pageBuilder]; given both, the
  /// page opens and [onTap] is not called.
  const PocketLogItem({
    required this.icon,
    required this.title,
    this.color,
    this.onTap,
    this.pageBuilder,
    this.onLongPress,
    this.closeOnTap = false,
  }) : assert(
          onTap != null || pageBuilder != null,
          'A PocketLogItem needs an onTap or a pageBuilder',
        );

  /// The tile's icon.
  final IconData icon;

  /// The tile's label.
  final String title;

  /// The colour of the tile and of the square behind its icon; the theme's
  /// primary colour when omitted. Apple's system colours switch to their dark
  /// variants in dark mode.
  final Color? color;

  /// Runs when the tile is tapped. [context] is inside the sheet.
  final void Function(BuildContext context)? onTap;

  /// Builds a page that is pushed inside the sheet when the tile is tapped.
  final WidgetBuilder? pageBuilder;

  /// Runs when the tile is long-pressed. [context] is inside the sheet.
  final void Function(BuildContext context)? onLongPress;

  /// Closes the sheet after [onTap] runs, for actions whose result shows in
  /// the app itself.
  final bool closeOnTap;
}
