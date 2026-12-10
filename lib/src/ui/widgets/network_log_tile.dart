// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../network/network_filter.dart';
import '../../network/network_log_entry.dart';
import '../pocket_log_theme.dart';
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
    final theme = Theme.of(context);
    final tones = PocketLogTones.of(context);
    final textTheme = theme.textTheme;
    final http = entry is HttpLogEntry ? entry : null;
    final duration = PocketLogNetworkStats.durationOf(entry);
    final host = entry.key.host ?? entry.baseUrl ?? '';

    // The first line names the call: the path, the GraphQL operation or the
    // event. The host and the screen go underneath.
    final String headline;
    final String where;
    switch (entry) {
      case HttpLogEntry():
        final uri = Uri.tryParse(entry.url);
        final path = uri == null || uri.host.isEmpty
            ? entry.url
            : '${uri.path.isEmpty ? '/' : uri.path}'
                '${uri.hasQuery ? '?${uri.query}' : ''}';
        if (entry.graphQL case final operation?) {
          headline = operation.label;
          where = uri == null || uri.host.isEmpty ? host : '${uri.host}$path';
        } else {
          headline = path;
          where = uri == null || uri.host.isEmpty ? host : uri.host;
        }
      case SocketRequestLogEntry():
        headline = entry.event;
        where = host;
      case EventLogEntry():
        headline = entry.event;
        where = entry.source;
    }

    final meta = TextStyle(
      fontSize: 11.5,
      height: 1.35,
      color: tones.muted,
      fontFeatures: tabularFigures,
    );
    final status = http?.statusCode;
    final failed = entry.hasError;

    final Widget trailing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (status != null)
          Text(
            '$status',
            style: textTheme.labelMedium?.copyWith(
              color: tones.forStatus(status),
              fontWeight: FontWeight.w600,
              fontFeatures: tabularFigures,
            ),
          )
        else if (entry.isPending)
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: tones.warning,
              shape: BoxShape.circle,
            ),
          )
        else if (failed)
          Icon(Icons.error_outline_rounded, size: 15, color: tones.error),
        if (duration != null) ...[
          const SizedBox(width: 10),
          Text(
            formatDuration(duration),
            style: meta.copyWith(fontSize: 12),
          ),
        ],
      ],
    );

    final semantics = [
      if (http != null) '${http.method} ${http.url}' else headline,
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

    return Semantics(
      container: true,
      button: onTap != null,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: failed
            ? tones.error.withValues(
                alpha: theme.brightness == Brightness.dark ? 0.10 : 0.055)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: _methodWidth,
                      child: http == null
                          ? Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Icon(iconFor(entry.key.type),
                                  size: 15, color: tones.muted),
                            )
                          : Text(
                              http.method,
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: textTheme.labelSmall?.copyWith(
                                color: tones.muted,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                              ),
                            ),
                    ),
                    Expanded(
                      child: Text(
                        headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          color: tones.ink,
                          fontWeight: FontWeight.w500,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    trailing,
                  ],
                ),
                const SizedBox(height: 3),
                Padding(
                  padding:
                      const EdgeInsetsDirectional.only(start: _methodWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              [
                                if (where.isNotEmpty) where,
                                if (entry.pageName case final page?)
                                  '${strings.pageLabel}$page',
                              ].join('  ·  '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: meta,
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Its own width, capped so a long translation
                          // can't push the host out.
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 120),
                            child: EverySecond(
                              builder: (context) => Text(
                                strings.ago(formatDuration(DateTime.now()
                                    .difference(entry.timestamp))),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: meta,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (http?.simulation case final simulation?)
                        Text(
                          '${strings.simulatedLabel}$simulation',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: meta.copyWith(color: tones.warning),
                        ),
                      if (entry.restored)
                        Text(
                          strings.fromPreviousSession,
                          style: meta.copyWith(fontStyle: FontStyle.italic),
                        ),
                      if (entry.error case final error?)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            error.split('\n').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: meta.copyWith(color: tones.error),
                          ),
                        ),
                    ],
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

/// Room for the method, so paths line up down the list.
const double _methodWidth = 52;
