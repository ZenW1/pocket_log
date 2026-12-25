// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/json.dart';
import '../widgets/card_sliver.dart';
import '../widgets/copy_text.dart';
import '../widgets/json_view.dart';
import '../widgets/partial_selection_area.dart';
import '../widgets/pocket_log_page.dart';
import '../widgets/pocket_log_scope.dart';

/// One JSON value in full, however long.
class JsonPage extends StatelessWidget {
  /// Shows all of [value] under [title].
  const JsonPage({super.key, required this.value, required this.title});

  /// Any JSON-like value.
  final Object? value;

  /// The page's title, also named when the value is copied.
  final String title;

  @override
  Widget build(BuildContext context) => PartialSelectionArea(
        child: PocketLogPage(
          title: SelectionContainer.disabled(child: Text(title)),
          actions: [
            IconButton(
              tooltip: PocketLogScope.stringsOf(context).copy,
              icon: const Icon(Icons.copy_rounded),
              onPressed: () => copyText(context, copyableJson(value), title),
            ),
          ],
          slivers: [
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            CardSliver(sliver: JsonSliver(value: value)),
          ],
        ),
      );
}
