// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../network/network_log_entry.dart';
import '../widgets/pocket_log_page.dart';
import '../widgets/json_view.dart';
import '../widgets/network_log_tile.dart';
import '../widgets/pocket_log_scope.dart';

/// Everything one entry recorded: headers, bodies, error and call site.
class PocketLogNetworkDetailPage extends StatelessWidget {
  /// Creates the page for [entry].
  const PocketLogNetworkDetailPage({super.key, required this.entry});

  /// The entry shown; the page updates as it changes.
  final NetworkLogEntry entry;

  Future<void> _copy(BuildContext context, String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(PocketLogScope.stringsOf(context).copied(what))));
  }

  Future<void> _resend(BuildContext context, HttpLogEntry entry) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    void say(String text) => messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    say(PocketLogScope.stringsOf(context).sentAgain);
    try {
      await entry.resend!();
    } catch (_) {
      // The failure is logged on the new entry; nothing more to show here.
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = this.entry;
    final strings = PocketLogScope.stringsOf(context);
    return PocketLogPage(
      title: Text(strings.requestInfo),
      actions: [
        if (entry is HttpLogEntry && entry.resend != null)
          IconButton(
            tooltip: strings.resend,
            icon: const Icon(Icons.replay_rounded),
            onPressed: () => _resend(context, entry),
          ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.copy_rounded),
          tooltip: strings.copy,
          onSelected: (value) => switch (value) {
            'curl' when entry is HttpLogEntry => _copy(
                context,
                entry.toCurl(),
                'cURL',
              ),
            _ => _copy(context, entry.toMarkdown(), 'Markdown'),
          },
          itemBuilder: (_) => [
            PopupMenuItem(
                value: 'markdown', child: Text(strings.copyAsMarkdown)),
            if (entry is HttpLogEntry)
              PopupMenuItem(value: 'curl', child: Text(strings.copyAsCurl)),
          ],
        ),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: ListenableBuilder(
            listenable: entry,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 10, 4),
                  child: NetworkLogTile(entry: entry),
                ),
                ..._sections(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _sections(BuildContext context) {
    final entry = this.entry;
    final error = entry.error;
    final strings = PocketLogScope.stringsOf(context);
    return [
      if (error != null)
        _Section(
          title: strings.error,
          tint: Theme.of(context).colorScheme.error,
          child: SelectableText(
            error,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ),
      ...switch (entry) {
        HttpLogEntry() => [
            _Section(
              title: strings.requestHeaders,
              collapsed: true,
              child: JsonView(value: entry.requestHeaders),
            ),
            _Section(
                title: strings.requestBody,
                child: JsonView(value: entry.payload)),
            if (entry.responseHeaders != null)
              _Section(
                title: strings.responseHeaders,
                collapsed: true,
                child: JsonView(value: entry.responseHeaders),
              ),
            _Section(
              title: strings.responseBody,
              child: entry.isPending
                  ? Text(strings.waitingForAnswerLong)
                  : JsonView(value: entry.response),
            ),
          ],
        SocketRequestLogEntry() => [
            _Section(
                title: strings.namespace,
                child: SelectableText(entry.namespace)),
            _Section(
                title: strings.requestBody,
                child: JsonView(value: entry.payload)),
            _Section(
              title: strings.responseBody,
              child: entry.isPending
                  ? Text(strings.waitingForAnswerLong)
                  : JsonView(value: entry.response),
            ),
          ],
        EventLogEntry() => [
            _Section(
                title: strings.receivedData,
                child: JsonView(value: entry.data)),
          ],
      },
      if (entry.callSite case final callSite?)
        _Section(
          title: strings.callSite,
          collapsed: true,
          child: SelectableText(
            callSite,
            style: const TextStyle(fontSize: 10, fontFamily: 'monospace'),
          ),
        ),
    ];
  }
}

class _Section extends StatefulWidget {
  const _Section({
    required this.title,
    required this.child,
    this.collapsed = false,
    this.tint,
  });

  final String title;
  final Widget child;
  final bool collapsed;
  final Color? tint;

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  late bool _expanded = !widget.collapsed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tint = widget.tint;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Card.filled(
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              color: tint == null
                  ? colors.surfaceContainerLowest
                  : Color.alphaBlend(tint.withValues(alpha: 0.08),
                      colors.surfaceContainerLowest),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: widget.child,
              ),
            ),
        ],
      ),
    );
  }
}
