// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/json.dart';
import '../widgets/pocket_log_page.dart';
import '../widgets/pocket_log_scope.dart';
import '../widgets/json_view.dart';

/// Shows whatever the app passed as `appInfo`, plus a few things Flutter
/// knows about the screen. Read fresh each time the page opens.
class PocketLogAppInfoPage extends StatelessWidget {
  /// Creates the page, reading [info] each time it builds.
  const PocketLogAppInfoPage({super.key, required this.info});

  /// Returns the app's own values to show, such as version or flavor.
  final Map<String, Object?> Function() info;

  Map<String, Object?> _collect(BuildContext context) {
    final media = MediaQuery.of(context);
    final view = View.of(context);
    final sanitizer = PocketLogScope.toolOf(context).sanitizer;
    Map<String, Object?> app;
    try {
      app = info();
    } catch (error) {
      app = {'error': 'appInfo threw: $error'};
    }
    return {
      ...sanitizer.snapshot(app) as Map<String, dynamic>,
      'screen': {
        'logicalSize': '${media.size.width.toStringAsFixed(1)} × '
            '${media.size.height.toStringAsFixed(1)}',
        'physicalSize': '${view.physicalSize.width.toInt()} × '
            '${view.physicalSize.height.toInt()}',
        'devicePixelRatio': view.devicePixelRatio,
        'textScale': media.textScaler.scale(1),
        'padding': {
          'top': media.padding.top,
          'bottom': media.padding.bottom,
          'left': media.padding.left,
          'right': media.padding.right,
        },
        'platformBrightness': media.platformBrightness.name,
      },
      'locale': Localizations.maybeLocaleOf(context)?.toLanguageTag(),
      'platform': Theme.of(context).platform.name,
    };
  }

  @override
  Widget build(BuildContext context) {
    final data = _collect(context);
    final strings = PocketLogScope.stringsOf(context);
    return PocketLogPage(
      title: Text(strings.appInfo),
      actions: [
        IconButton(
          tooltip: strings.copy,
          icon: const Icon(Icons.copy_rounded),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: prettyJson(data)));
            if (!context.mounted) return;
            ScaffoldMessenger.maybeOf(context)
              ?..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(strings.copiedAppInfo)));
          },
        ),
      ],
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverToBoxAdapter(
            child: Card.filled(
              margin: EdgeInsets.zero,
              color: Theme.of(context).colorScheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: JsonView(value: data),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
