// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../pocket_log_controller.dart';
import '../pocket_log_item.dart';
import '../pocket_log_strings.dart';
import '../pocket_log_style.dart';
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
        title: strings.network,
        color: const Color(0xFFF44336),
        pageBuilder: (_) => const PocketLogNetworkPage(),
      ),
    PocketLogFeature.simulate => PocketLogItem(
        icon: Icons.network_check_rounded,
        title: strings.simulate,
        color: const Color(0xFF7E57C2),
        pageBuilder: (_) => const PocketLogSimulatePage(),
      ),
    PocketLogFeature.console => PocketLogItem(
        icon: Icons.terminal_rounded,
        title: strings.console,
        color: const Color(0xFF455A64),
        pageBuilder: (_) => const PocketLogConsolePage(),
      ),
    PocketLogFeature.navigation => PocketLogItem(
        icon: Icons.layers_outlined,
        title: strings.routes,
        color: const Color(0xFFF43484),
        pageBuilder: (_) => const PocketLogNavigationPage(),
      ),
    PocketLogFeature.appInfo => appInfo == null
        ? null
        : PocketLogItem(
            icon: Icons.info_outline_rounded,
            title: strings.appInfo,
            color: const Color(0xFFF48C37),
            pageBuilder: (_) => PocketLogAppInfoPage(info: appInfo),
          ),
    PocketLogFeature.hideButton => PocketLogItem(
        icon: Icons.visibility_off_outlined,
        title: strings.hideTool,
        color: const Color(0xFF5D4037),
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
    final color = item.color ?? Theme.of(context).colorScheme.primary;
    final foreground = _foreground(context, color);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      curve: Curves.easeOutCubic,
      duration: Duration(milliseconds: 220 + 25 * index.clamp(0, 12)),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.scale(scale: 0.8 + 0.2 * value, child: child),
      ),
      child: Material(
        color: color.withValues(alpha: 0.18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: color.withValues(alpha: 0.4), width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _activate(context, item),
          onLongPress:
              item.onLongPress == null ? null : () => _longPress(context, item),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(item.icon, color: foreground, size: 28),
                const SizedBox(height: 4),
                Text(
                  item.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: foreground),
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
    final color = item.color ?? Theme.of(context).colorScheme.primary;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.18),
        child: Icon(item.icon, color: _foreground(context, color)),
      ),
      title: Text(item.title),
      trailing: item.pageBuilder == null
          ? null
          : const Icon(Icons.chevron_right_rounded),
      onTap: () => _activate(context, item),
      onLongPress:
          item.onLongPress == null ? null : () => _longPress(context, item),
    );
  }
}

/// A readable shade of a tile colour: darker on light panels, lighter on
/// dark ones.
Color _foreground(BuildContext context, Color color) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return Color.alphaBlend(
    (dark ? Colors.white : Colors.black).withValues(alpha: 0.3),
    color,
  );
}
