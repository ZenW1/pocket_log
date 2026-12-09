// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../pocket_log_controller.dart';
import '../pocket_log_strings.dart';

/// Gives every page inside the debug sheet its tool and the sheet's scroll
/// controller, so dragging a page's list also drags the sheet.
class PocketLogScope extends InheritedWidget {
  /// Makes [tool], [scrollController] and [strings] available below.
  const PocketLogScope({
    super.key,
    required this.tool,
    required this.scrollController,
    this.strings = const PocketLogStrings(),
    required super.child,
  });

  /// The tool the sheet belongs to.
  final PocketLog tool;

  /// The panel's text.
  final PocketLogStrings strings;

  /// The sheet's scroll controller; `null` unless the panel is a bottom sheet.
  final ScrollController? scrollController;

  static PocketLogScope? _maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PocketLogScope>();

  /// The tool the sheet belongs to, or [PocketLog.instance] outside one.
  static PocketLog toolOf(BuildContext context) =>
      _maybeOf(context)?.tool ?? PocketLog.instance;

  /// The panel's text, or the English defaults outside the sheet.
  static PocketLogStrings stringsOf(BuildContext context) =>
      _maybeOf(context)?.strings ?? const PocketLogStrings();

  /// The sheet's scroll controller, or `null` outside the sheet. Pass it to a
  /// page's main scroll view.
  static ScrollController? scrollControllerOf(BuildContext context) =>
      _maybeOf(context)?.scrollController;

  @override
  bool updateShouldNotify(PocketLogScope oldWidget) =>
      tool != oldWidget.tool ||
      scrollController != oldWidget.scrollController ||
      strings != oldWidget.strings;
}
