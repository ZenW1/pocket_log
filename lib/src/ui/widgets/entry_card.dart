// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../network/network_filter.dart';
import '../../network/network_log_entry.dart';
import '../pocket_log_theme.dart';
import 'format.dart';
import 'middle_ellipsis.dart';
import 'network_log_tile.dart';
import 'pocket_log_scope.dart';

/// What an entry called and how it went, one labelled fact a line, on a card
/// coloured by the outcome.
class EntryCard extends StatelessWidget {
  /// A card for [entry]. Long values are shortened unless it is [full].
  const EntryCard({super.key, required this.entry, this.full = false});

  /// The entry shown. The card doesn't listen to it.
  final NetworkLogEntry entry;

  /// Whether every value shows whole, however long.
  final bool full;

  static const _small = TextStyle(fontSize: 10);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurfaceVariant;
    final tint = entry.hasError
        ? colors.error
        : entry.isPending
            ? Colors.blue
            : colors.primary;
    return Row(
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
              Icon(NetworkLogTile.iconFor(entry.key.type),
                  size: 14, color: muted),
            ],
          ),
        ),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [_heading(context), ..._facts(context)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _heading(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final strings = PocketLogScope.stringsOf(context);
    final host = entry.baseUrl ?? entry.key.host ?? _hostInUrl;
    final hostStyle = _small.copyWith(color: colors.primary);
    // With large text there is no room for both on one line.
    final stacked = MediaQuery.textScalerOf(context).scale(100) > 130;
    // Changes every second, which would disturb a selection.
    final ago = SelectionContainer.disabled(
      child: EverySecond(
        builder: (_) => Text(
          strings
              .ago(formatDuration(DateTime.now().difference(entry.timestamp))),
          maxLines: full || stacked ? null : 1,
          overflow: full || stacked ? null : TextOverflow.ellipsis,
          style: _small.copyWith(color: Colors.orange),
        ),
      ),
    );
    final row = Row(
      children: [
        Icon(Icons.label, size: 14, color: colorFor(entry.key.name)),
        const SizedBox(width: 4),
        Expanded(
          child: full
              ? Text(host, style: hostStyle)
              : MiddleEllipsisText(host, style: hostStyle),
        ),
        const SizedBox(width: 8),
        if (entry.isPending)
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsetsDirectional.only(end: 5),
            decoration: BoxDecoration(
              color: AppleColors.resolve(
                  AppleColors.orange, Theme.of(context).brightness),
              shape: BoxShape.circle,
            ),
          )
        else if (_failedWithoutStatus)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Icon(Icons.error_outline_rounded,
                size: 14, color: colors.error),
          ),
        // Capped, so a long translation can't push the host out.
        if (!stacked)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: ago,
          ),
      ],
    );
    if (!stacked) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [row, ago],
    );
  }

  String get _hostInUrl {
    final entry = this.entry;
    final uri = entry is HttpLogEntry ? Uri.tryParse(entry.url) : null;
    return uri == null || uri.host.isEmpty ? '' : '${uri.scheme}://${uri.host}';
  }

  bool get _failedWithoutStatus {
    final entry = this.entry;
    return entry.hasError &&
        !(entry is HttpLogEntry && entry.statusCode != null);
  }

  List<Widget> _facts(BuildContext context) {
    final entry = this.entry;
    final strings = PocketLogScope.stringsOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = TextStyle(color: colors.onSurfaceVariant);
    // Too dark to read on a dark panel as they are.
    Color readable(MaterialColor color) =>
        theme.brightness == Brightness.dark ? color.shade200 : color;

    Widget fact(String label, String? value, Color color,
        {bool isUrl = false}) {
      final prefix = TextSpan(text: label, style: muted);
      final style = _small.copyWith(color: color);
      // A URL reads left to right in every language, from the side the rest
      // of the card starts on.
      final direction = isUrl ? TextDirection.ltr : null;
      final align = isUrl && Directionality.of(context) == TextDirection.rtl
          ? TextAlign.right
          : TextAlign.start;
      if (!full) {
        return MiddleEllipsisText(
          value ?? '--',
          prefix: prefix,
          maxLines: 3,
          style: style,
          textDirection: direction,
          textAlign: align,
        );
      }
      return Text.rich(
        TextSpan(children: [prefix, TextSpan(text: value ?? '--')]),
        style: style,
        textDirection: direction,
        textAlign: align,
      );
    }

    final duration = PocketLogNetworkStats.durationOf(entry);
    final http = entry is HttpLogEntry ? entry : null;
    return [
      if (http?.graphQL case final operation?)
        fact(strings.graphQLLabel, operation.label, readable(Colors.purple)),
      switch (entry) {
        HttpLogEntry() =>
          fact('[${entry.method}] ', entry.url, Colors.blue, isUrl: true),
        SocketRequestLogEntry() =>
          fact(strings.eventLabel, entry.event, Colors.blue),
        EventLogEntry() => fact(strings.eventLabel,
            '${entry.event}  (${entry.source})', Colors.blue),
      },
      fact(strings.pageLabel, entry.pageName, Colors.orange),
      if (http?.statusCode case final status?)
        fact(strings.statusLabel, '$status',
            status >= 400 ? colors.error : Colors.green),
      if (entry is EventLogEntry)
        fact(
            strings.receivedAtLabel, formatClock(entry.receivedAt), Colors.blue)
      else
        fact(strings.sentAtLabel, formatClock(entry.timestamp), Colors.blue),
      if (duration != null)
        fact(strings.tookLabel, formatDuration(duration), Colors.pinkAccent)
      else if (entry.isPending)
        Text(strings.waitingForAnswer, style: _small.merge(muted)),
      if (http?.simulation case final simulation?)
        fact(strings.simulatedLabel, simulation, readable(Colors.deepPurple)),
      if (entry.restored)
        Text(
          strings.fromPreviousSession,
          style: _small.merge(muted).copyWith(fontStyle: FontStyle.italic),
        ),
      // In full, the error has a section of its own.
      if (entry.error case final error? when !full)
        fact(strings.errorLabel, error.split('\n').first, colors.error),
    ];
  }
}
