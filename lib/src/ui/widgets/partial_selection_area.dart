// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A [SelectionArea] for content that isn't all built, without "Select all":
/// that would copy only the lines built so far, and not say so. The copy
/// buttons copy everything.
class PartialSelectionArea extends StatelessWidget {
  /// Makes the text in [child] selectable.
  const PartialSelectionArea({super.key, required this.child});

  /// The content.
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
        actions: {
          SelectAllTextIntent:
              CallbackAction<SelectAllTextIntent>(onInvoke: (_) => null),
        },
        child: SelectionArea(
          contextMenuBuilder: (_, region) =>
              AdaptiveTextSelectionToolbar.buttonItems(
            anchors: region.contextMenuAnchors,
            buttonItems: [
              for (final item in region.contextMenuButtonItems)
                if (item.type != ContextMenuButtonType.selectAll) item,
            ],
          ),
          child: child,
        ),
      );
}
