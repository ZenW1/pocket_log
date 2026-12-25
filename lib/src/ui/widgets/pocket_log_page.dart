// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../pocket_log_theme.dart';
import 'pocket_log_scope.dart';

/// The frame every debug-tool page uses: a pinned app bar over a scroll view
/// that drags the sheet with it.
///
/// Build your own tools with it so they behave like the built-in ones:
///
/// ```dart
/// PocketLogPage.box(
///   title: const Text('Feature flags'),
///   child: Column(children: [...]),
/// )
/// ```
class PocketLogPage extends StatelessWidget {
  /// A page whose content is a list of [slivers], under the app bar.
  const PocketLogPage({
    super.key,
    required this.title,
    required this.slivers,
    this.actions,
    this.backgroundColor,
    this.floatingActionButton,
  });

  /// A page whose content is a single box widget.
  PocketLogPage.box({
    super.key,
    required this.title,
    required Widget child,
    this.actions,
    this.backgroundColor,
    this.floatingActionButton,
  }) : slivers = [SliverToBoxAdapter(child: child)];

  /// The app bar's title, usually a [Text].
  final Widget title;

  /// The page's content, below the app bar.
  final List<Widget> slivers;

  /// Buttons at the end of the app bar.
  final List<Widget>? actions;

  /// The page's background; the theme's when omitted.
  final Color? backgroundColor;

  /// A button floating over the page, as in [Scaffold].
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      floatingActionButton: floatingActionButton,
      body: CustomScrollView(
        controller: PocketLogScope.scrollControllerOf(context),
        slivers: [
          SliverAppBar(
            pinned: true,
            title: title,
            actions: actions,
            shape: const Border(),
            iconTheme: toolbarIcons(context),
            actionsIconTheme: toolbarIcons(context),
          ),
          ...slivers,
          const SliverSafeArea(
            top: false,
            sliver: SliverToBoxAdapter(child: SizedBox(height: 16)),
          ),
        ],
      ),
    );
  }
}
