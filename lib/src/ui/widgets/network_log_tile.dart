// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../network/network_filter.dart';
import '../../network/network_log_entry.dart';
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
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: entry,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final entry = this.entry;
    final strings = PocketLogScope.stringsOf(context);
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurfaceVariant;
    final tint = entry.hasError
        ? colors.error
        : entry.isPending
            ? Colors.blue
            : colors.primary;
    const small = TextStyle(fontSize: 10);

    TextSpan field(String label, String? value, Color color) => TextSpan(
          children: [
            TextSpan(text: label, style: TextStyle(color: muted)),
            TextSpan(text: value ?? '--', style: TextStyle(color: color)),
          ],
        );

    final rows = <TextSpan>[
      if (entry is HttpLogEntry && entry.graphQL != null)
        field(strings.graphQLLabel, entry.graphQL!.label, Colors.purple),
      switch (entry) {
        HttpLogEntry() => field('[${entry.method}] ', entry.url, Colors.blue),
        SocketRequestLogEntry() =>
          field(strings.eventLabel, entry.event, Colors.blue),
        EventLogEntry() => field(
            strings.eventLabel,
            '${entry.event}  (${entry.source})',
            Colors.blue,
          ),
      },
      field(strings.pageLabel, entry.pageName, Colors.orange),
      if (entry is HttpLogEntry && entry.statusCode != null)
        field(
          strings.statusLabel,
          '${entry.statusCode}',
          entry.statusCode! >= 400 ? colors.error : Colors.green,
        ),
      if (entry is EventLogEntry)
        field(
            strings.receivedAtLabel, formatClock(entry.receivedAt), Colors.blue)
      else
        field(strings.sentAtLabel, formatClock(entry.timestamp), Colors.blue),
      if (PocketLogNetworkStats.durationOf(entry) case final duration?)
        field(strings.tookLabel, formatDuration(duration), Colors.pinkAccent)
      else if (entry.isPending)
        TextSpan(
            text: strings.waitingForAnswer, style: TextStyle(color: muted)),
      if (entry is HttpLogEntry && entry.simulation != null)
        field(strings.simulatedLabel, entry.simulation, Colors.deepPurple),
      if (entry.restored)
        TextSpan(
          text: strings.fromPreviousSession,
          style: TextStyle(color: muted, fontStyle: FontStyle.italic),
        ),
      if (entry.error case final error?)
        field(strings.errorLabel, error.split('\n').first, colors.error),
    ];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '#${entry.id}',
                    style: TextStyle(fontSize: 8, color: muted),
                  ),
                ),
                Icon(iconFor(entry.key.type), size: 14, color: muted),
              ],
            ),
          ),
          Expanded(
            child: Card.filled(
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
              color: tint.withValues(alpha: 0.1),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.label,
                          size: 14,
                          color: colorFor(entry.key.name),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            entry.baseUrl ?? entry.key.host ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: small.copyWith(color: colors.primary),
                          ),
                        ),
                        // Up to half the row, so a long translation can't
                        // push the host out.
                        Flexible(
                          child: EverySecond(
                            builder: (context) => Text(
                              strings.ago(formatDuration(
                                  DateTime.now().difference(entry.timestamp))),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: small.copyWith(color: Colors.orange),
                            ),
                          ),
                        ),
                      ],
                    ),
                    for (final row in rows)
                      Text.rich(
                        row,
                        style: small,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
