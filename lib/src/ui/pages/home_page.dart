import 'dart:math' as math;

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

  /// As many columns as [tileExtent] allows, whatever the text size, and
  /// tiles as tall as the longest title needs. Large text is brought down
  /// just enough to keep the longest word in one piece.
  ({SliverGridDelegate delegate, TextScaler titleScaler}) _grid(
      BuildContext context, double width, List<PocketLogItem> tiles) {
    const spacing = 10.0;
    final columns = math.max(1, (width / (tileExtent + spacing)).ceil());
    final tileWidth =
        math.max(0.0, (width - (columns - 1) * spacing) / columns);
    final titleWidth = math.max(0.0, tileWidth - _GridTile.padding.horizontal);

    var style = DefaultTextStyle.of(context)
        .style
        .merge(_GridTile.titleStyle(context, null));
    if (MediaQuery.boldTextOf(context)) {
      style = style.copyWith(fontWeight: FontWeight.bold);
    }
    final painter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    double largest(double Function() measure) {
      var most = 0.0;
      for (final tile in tiles) {
        painter
          ..text = TextSpan(text: tile.title, style: style)
          ..layout(maxWidth: titleWidth);
        most = math.max(most, measure());
      }
      return most;
    }

    const size = _GridTile.titleSize;
    final scale = painter.textScaler.scale(size) / size;
    final smallest = math.min(scale, 1.0);
    var fitting = scale;
    // Letter spacing doesn't scale, so one step may fall just short.
    for (var step = 0; step < 5 && fitting > smallest; step++) {
      final longestWord = largest(() => painter.minIntrinsicWidth);
      if (longestWord <= titleWidth) break;
      fitting = math.max(smallest, fitting * (titleWidth - 1) / longestWord);
      painter.textScaler = TextScaler.linear(fitting);
    }
    final tallest = largest(() => painter.height);
    final titleScaler = painter.textScaler;
    painter.dispose();
    return (
      titleScaler: titleScaler,
      delegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: spacing,
        crossAxisSpacing: spacing,
        mainAxisExtent: math.max(
          tileWidth,
          // Two spare pixels for rounding.
          _GridTile.padding.vertical +
              _GridTile.badgeSize +
              _GridTile.gap +
              tallest +
              2,
        ),
      ),
    );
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
                sliver: SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final grid =
                        _grid(context, constraints.crossAxisExtent, tiles);
                    return SliverGrid.builder(
                      gridDelegate: grid.delegate,
                      itemCount: tiles.length,
                      itemBuilder: (context, index) => _GridTile(
                        index: index,
                        item: tiles[index],
                        titleScaler: grid.titleScaler,
                      ),
                    );
                  },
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
  const _GridTile({
    required this.index,
    required this.item,
    required this.titleScaler,
  });

  // Also used to work out how tall the tiles must be.
  static const padding = EdgeInsets.all(6);
  static const badgeSize = 34.0;
  static const gap = 5.0;
  static const titleSize = 11.0;

  static TextStyle? titleStyle(BuildContext context, Color? color) =>
      Theme.of(context)
          .textTheme
          .labelSmall
          ?.copyWith(color: color, fontSize: titleSize, height: 1.2);

  final int index;
  final PocketLogItem item;
  final TextScaler titleScaler;

  @override
  Widget build(BuildContext context) {
    final color = _colorOf(context, item);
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
            padding: padding,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconBadge(
                  icon: item.icon,
                  color: _baseColorOf(context, item),
                  size: badgeSize,
                ),
                const SizedBox(height: gap),
                Flexible(
                  child: Text(
                    item.title,
                    textAlign: TextAlign.center,
                    textScaler: titleScaler,
                    style: titleStyle(context, _readable(context, color)),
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
    return ListTile(
      leading: IconBadge(
        icon: item.icon,
        color: _baseColorOf(context, item),
        size: 34,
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

/// The item's colour in its light appearance.
Color _baseColorOf(BuildContext context, PocketLogItem item) =>
    item.color ?? Theme.of(context).colorScheme.primary;

/// The item's colour in the panel's light or dark appearance.
Color _colorOf(BuildContext context, PocketLogItem item) => AppleColors.resolve(
    _baseColorOf(context, item), Theme.of(context).brightness);

/// A shade of a tile's [color] that reads on it: darker on light panels,
/// lighter on dark ones.
Color _readable(BuildContext context, Color color) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return Color.alphaBlend(
    dark
        ? Colors.white.withValues(alpha: 0.4)
        : Colors.black.withValues(alpha: 0.5),
    color,
  );
}
