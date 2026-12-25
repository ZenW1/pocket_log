// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The rounded card behind a page's content, around a sliver so that long
/// content still builds lazily.
class CardSliver extends StatelessWidget {
  /// A card around [sliver], in a light shade of [tint].
  const CardSliver({super.key, required this.sliver, this.tint});

  /// The content.
  final Widget sliver;

  /// The theme's primary colour when omitted.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final tint = this.tint ?? Theme.of(context).colorScheme.primary;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(6),
        ),
        sliver: SliverPadding(
          padding: const EdgeInsets.all(8),
          sliver: sliver,
        ),
      ),
    );
  }
}
