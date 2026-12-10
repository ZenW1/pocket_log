// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../widgets/pocket_log_page.dart';
import '../widgets/pocket_log_scope.dart';

/// The app's route stack, top first.
class PocketLogNavigationPage extends StatelessWidget {
  /// Creates the Navigation page.
  const PocketLogNavigationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final observer = PocketLogScope.toolOf(context).navigatorObserver;
    final colors = Theme.of(context).colorScheme;
    final strings = PocketLogScope.stringsOf(context);
    return PocketLogPage(
      title: Text(strings.routes),
      slivers: [
        ListenableBuilder(
          listenable: observer.routes,
          builder: (context, _) {
            final routes = observer.routes.items.reversed.toList();
            if (routes.isEmpty) {
              return SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      strings.noRoutes,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              );
            }
            return SliverPadding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              sliver: SliverList.builder(
                itemCount: routes.length,
                itemBuilder: (context, index) {
                  final route = routes[index];
                  final isOverlay = observer.isOverlayRoute(route);
                  return Card.filled(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    color: colors.surfaceContainerLowest,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListTile(
                      leading: Icon(
                        isOverlay
                            ? Icons.chat_bubble_outline_rounded
                            : Icons.web_asset_rounded,
                        color: colors.primary,
                      ),
                      title: Text(observer.labelOf(route)),
                      subtitle: Text(
                          isOverlay ? strings.dialogOrSheet : strings.page),
                      trailing: index == 0
                          ? Text(strings.top,
                              style: TextStyle(color: colors.primary))
                          : null,
                    ),
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }
}
