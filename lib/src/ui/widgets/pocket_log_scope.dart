// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../pocket_log_controller.dart';

/// Gives every page inside the debug sheet its tool and the sheet's scroll
/// controller, so dragging a page's list also drags the sheet.
class PocketLogScope extends InheritedWidget {
  const PocketLogScope({
    super.key,
    required this.tool,
    required this.scrollController,
    required super.child,
  });

  final PocketLog tool;
  final ScrollController? scrollController;

  static PocketLogScope? _maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PocketLogScope>();

  /// The tool the sheet belongs to, or [PocketLog.instance] outside one.
  static PocketLog toolOf(BuildContext context) =>
      _maybeOf(context)?.tool ?? PocketLog.instance;

  /// The sheet's scroll controller, or `null` outside the sheet. Pass it to a
  /// page's main scroll view.
  static ScrollController? scrollControllerOf(BuildContext context) =>
      _maybeOf(context)?.scrollController;

  @override
  bool updateShouldNotify(PocketLogScope oldWidget) =>
      tool != oldWidget.tool || scrollController != oldWidget.scrollController;
}
