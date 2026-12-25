// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../network/network_filter.dart';
import '../../network/network_log_entry.dart';
import 'entry_card.dart';
import 'format.dart';
import 'pocket_log_scope.dart';

/// One entry of the network list: what was called, from which screen, and
/// how it went.
class NetworkLogTile extends StatelessWidget {
  /// Creates a tile for [entry]; it updates as the entry changes.
  const NetworkLogTile({
    super.key,
    required this.entry,
    this.onTap,
    this.onLongPress,
  });

  /// The entry shown.
  final NetworkLogEntry entry;

  /// Runs when the tile is tapped.
  final VoidCallback? onTap;

  /// Runs when the tile is long-pressed.
  final VoidCallback? onLongPress;

  /// The icon for an entry of [type], as in [PocketLogKey.type].
  static IconData iconFor(String type) => switch (type) {
        'http' => Icons.http,
        'socket_request' => Icons.electrical_services,
        _ => Icons.cell_tower,
      };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: entry,
        builder: (context, _) => Semantics(
          container: true,
          button: onTap != null,
          label: _semantics(context),
          excludeSemantics: true,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onTap,
              onLongPress: onLongPress,
              child: EntryCard(entry: entry),
            ),
          ),
        ),
      );

  String _semantics(BuildContext context) {
    final entry = this.entry;
    final strings = PocketLogScope.stringsOf(context);
    final http = entry is HttpLogEntry ? entry : null;
    final status = http?.statusCode;
    final duration = PocketLogNetworkStats.durationOf(entry);
    return [
      if (http != null) '${http.method} ${http.url}' else entry.title,
      if (http?.graphQL case final operation?)
        '${strings.graphQLLabel}${operation.label}',
      if (status != null) '${strings.statusLabel}$status',
      if (duration != null)
        '${strings.tookLabel}${formatDuration(duration)}'
      else if (entry.isPending)
        strings.waitingForAnswer,
      if (entry.pageName case final page?) '${strings.pageLabel}$page',
      if (http?.simulation case final simulation?)
        '${strings.simulatedLabel}$simulation',
      if (entry.error case final error?)
        '${strings.errorLabel}${error.split('\n').first}',
    ].join(', ');
  }
}
