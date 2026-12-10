// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../pocket_log_controller.dart';
import '../pocket_log_item.dart';
import '../pocket_log_strings.dart';
import '../pocket_log_style.dart';
import '../pocket_log_theme.dart';
import '../widgets/pocket_log_scope.dart';
import 'app_info_page.dart';
import 'console_page.dart';
import 'navigation_page.dart';
import 'network_page.dart';
import 'simulate_page.dart';

/// The tile for a built-in [feature], or `null` when it has nothing to show
/// (App Info without an `appInfo`).
PocketLogItem? pocketLogFeatureItem(
  PocketLogFeature feature, {
  required PocketLog tool,
  Map<String, Object?> Function()? appInfo,
  PocketLogStrings strings = const PocketLogStrings(),
}) {
  return switch (feature) {
    PocketLogFeature.network => PocketLogItem(
        icon: Icons.swap_vert_rounded,
        color: AppleColors.blue,
        title: strings.network,
        pageBuilder: (_) => const PocketLogNetworkPage(),
      ),
    PocketLogFeature.simulate => PocketLogItem(
        icon: Icons.network_check_rounded,
        color: AppleColors.orange,
        title: strings.simulate,
        pageBuilder: (_) => const PocketLogSimulatePage(),
      ),
    PocketLogFeature.console => PocketLogItem(
        icon: Icons.terminal_rounded,
        color: AppleColors.indigo,
        title: strings.console,
        pageBuilder: (_) => const PocketLogConsolePage(),
      ),
    PocketLogFeature.navigation => PocketLogItem(
        icon: Icons.layers_outlined,
        color: AppleColors.teal,
        title: strings.routes,
        pageBuilder: (_) => const PocketLogNavigationPage(),
      ),
    PocketLogFeature.appInfo => appInfo == null
        ? null
        : PocketLogItem(
            icon: Icons.info_outline_rounded,
            color: AppleColors.green,
            title: strings.appInfo,
            pageBuilder: (_) => PocketLogAppInfoPage(info: appInfo),
          ),
    PocketLogFeature.hideButton => PocketLogItem(
        icon: Icons.visibility_off_outlined,
        color: AppleColors.gray,
        title: strings.hideTool,
        onTap: (_) => tool.hideButton(),
      ),
  };
}

/// The panel's first page: every tool, as a grid or a list.
class PocketLogHomePage extends StatelessWidget {
  /// Creates the home page; the overlay builds it from its own settings.
  const PocketLogHomePage({
    super.key,
    required this.title,
    required this.features,
    required this.items,
    this.appInfo,
    this.layout = PocketLogHomeLayout.grid,
    this.showTitle = true,
    this.tileExtent = 100,
  });

  /// The heading shown above the tiles.
  final String title;

  /// Which built-in tools to show, in order; Hide always comes last.
  final List<PocketLogFeature> features;

  /// Your own tools, placed after the built-in ones.
  final List<PocketLogItem> items;

  /// What the App Info page shows; without it, that tile is left out.
  final Map<String, Object?> Function()? appInfo;

  /// Whether the tools show as a grid or a list.
  final PocketLogHomeLayout layout;

  /// Whether [title] is shown.
  final bool showTitle;

  /// The largest width of a grid tile.
  final double tileExtent;

  List<PocketLogItem> _tiles(PocketLog tool, PocketLogStrings strings) {
    PocketLogItem? item(PocketLogFeature f) =>
        pocketLogFeatureItem(f, tool: tool, appInfo: appInfo, strings: strings);
    return [
      for (final f in features)
        if (f != PocketLogFeature.hideButton)
          if (item(f) case final tile?) tile,
      ...items,
      // Hiding stays last, whatever order it was listed in.
      if (features.contains(PocketLogFeature.hideButton))
        item(PocketLogFeature.hideButton)!,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tiles = _tiles(
      PocketLogScope.toolOf(context),
      PocketLogScope.stringsOf(context),
    );
    return Scaffold(
      body: CustomScrollView(
        controller: PocketLogScope.scrollControllerOf(context),
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverToBoxAdapter(
              child: showTitle
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    )
                  : const SizedBox(height: 16),
            ),
          ),
          switch (layout) {
            PocketLogHomeLayout.grid => SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: tileExtent,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                  ),
                  itemCount: tiles.length,
                  itemBuilder: (context, index) =>
                      _GridTile(index: index, item: tiles[index]),
                ),
              ),
            PocketLogHomeLayout.list => SliverList.builder(
                itemCount: tiles.length,
                itemBuilder: (context, index) => _ListTile(item: tiles[index]),
              ),
          },
          const SliverSafeArea(
            top: false,
            sliver: SliverToBoxAdapter(child: SizedBox(height: 16)),
          ),
        ],
      ),
    );
  }
}

/// Runs a tile's action. A throwing custom tool is reported in the console
/// and a snack bar instead of tearing the panel down.
void _activate(BuildContext context, PocketLogItem item) {
  if (item.pageBuilder case final builder?) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: builder));
    return;
  }
  final tool = PocketLogScope.toolOf(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  // Read now: the panel may be gone once the tool has run.
  final strings = PocketLogScope.stringsOf(context);
  // Close first, so an action that navigates the app does it in the open.
  if (item.closeOnTap) tool.close();
  try {
    item.onTap?.call(context);
  } catch (error, stack) {
    tool.console.log('"${item.title}" failed: $error\n$stack', isError: true);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          strings.toolFailed(item.title, error),
        ),
      ),
    );
  }
}

void _longPress(BuildContext context, PocketLogItem item) {
  try {
    item.onLongPress?.call(context);
  } catch (error, stack) {
    PocketLogScope.toolOf(context).console.log(
        '"${item.title}" long press failed: $error\n$stack',
        isError: true);
  }
}

class _GridTile extends StatelessWidget {
  const _GridTile({required this.index, required this.item});

  final int index;
  final PocketLogItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      curve: Curves.easeOutQuart,
      duration: Duration(milliseconds: 180 + 20 * index.clamp(0, 10)),
      builder: (context, value, child) => Opacity(opacity: value, child: child),
      child: Material(
        color: colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _activate(context, item),
          onLongPress:
              item.onLongPress == null ? null : () => _longPress(context, item),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Badge(item: item, size: 34),
                const SizedBox(height: 7),
                // Shrinks rather than overflow with a long translation.
                Flexible(
                  child: Text(
                    item.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w500,
                      fontSize: 11.5,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ListTile extends StatelessWidget {
  const _ListTile({required this.item});

  final PocketLogItem item;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      tileColor: colors.surfaceContainerLowest,
      leading: _Badge(item: item, size: 30),
      title: Text(item.title),
      trailing: item.pageBuilder == null
          ? null
          : Icon(Icons.chevron_right_rounded, color: colors.outline),
      onTap: () => _activate(context, item),
      onLongPress:
          item.onLongPress == null ? null : () => _longPress(context, item),
    );
  }
}

/// The tool's icon, white on a rounded square of its colour, as in the
/// iOS Settings app.
class _Badge extends StatelessWidget {
  const _Badge({required this.item, required this.size});

  final PocketLogItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final color =
        AppleColors.resolve(item.color ?? AppleColors.gray, brightness);
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(size * 0.26),
        ),
      ),
      child: Icon(item.icon, color: Colors.white, size: size * 0.58),
    );
  }
}
