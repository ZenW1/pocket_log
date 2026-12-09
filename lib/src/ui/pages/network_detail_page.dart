// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../network/network_log_entry.dart';
import '../widgets/pocket_log_page.dart';
import '../widgets/json_view.dart';
import '../widgets/network_log_tile.dart';

/// Everything one entry recorded: headers, bodies, error and call site.
class PocketLogNetworkDetailPage extends StatelessWidget {
  const PocketLogNetworkDetailPage({super.key, required this.entry});

  final NetworkLogEntry entry;

  Future<void> _copy(BuildContext context, String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Copied $what')));
  }

  Future<void> _resend(BuildContext context, HttpLogEntry entry) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    void say(String text) => messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    say('Sent again; the new entry is at the top of the list');
    try {
      await entry.resend!();
    } catch (_) {
      // The failure is logged on the new entry; nothing more to show here.
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = this.entry;
    return PocketLogPage(
      title: const Text('Request Info'),
      actions: [
        if (entry is HttpLogEntry && entry.resend != null)
          IconButton(
            tooltip: 'Resend',
            icon: const Icon(Icons.replay_rounded),
            onPressed: () => _resend(context, entry),
          ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.copy_rounded),
          tooltip: 'Copy',
          onSelected: (value) => switch (value) {
            'curl' when entry is HttpLogEntry => _copy(
                context,
                entry.toCurl(),
                'as cURL',
              ),
            _ => _copy(context, entry.toMarkdown(), 'as Markdown'),
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
                value: 'markdown', child: Text('Copy as Markdown')),
            if (entry is HttpLogEntry)
              const PopupMenuItem(value: 'curl', child: Text('Copy as cURL')),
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
    return [
      if (error != null)
        _Section(
          title: 'Error',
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
              title: 'Request headers',
              collapsed: true,
              child: JsonView(value: entry.requestHeaders),
            ),
            _Section(
                title: 'Request body', child: JsonView(value: entry.payload)),
            if (entry.responseHeaders != null)
              _Section(
                title: 'Response headers',
                collapsed: true,
                child: JsonView(value: entry.responseHeaders),
              ),
            _Section(
              title: 'Response body',
              child: entry.isPending
                  ? const Text('Waiting for the answer…')
                  : JsonView(value: entry.response),
            ),
          ],
        SocketRequestLogEntry() => [
            _Section(
                title: 'Namespace', child: SelectableText(entry.namespace)),
            _Section(
                title: 'Request body', child: JsonView(value: entry.payload)),
            _Section(
              title: 'Response body',
              child: entry.isPending
                  ? const Text('Waiting for the answer…')
                  : JsonView(value: entry.response),
            ),
          ],
        EventLogEntry() => [
            _Section(
                title: 'Received data', child: JsonView(value: entry.data)),
          ],
      },
      if (entry.callSite case final callSite?)
        _Section(
          title: 'Call site',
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
    final tint = widget.tint ?? Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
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
                borderRadius: BorderRadius.circular(6),
              ),
              color: tint.withValues(alpha: 0.08),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: widget.child,
              ),
            ),
        ],
      ),
    );
  }
}
