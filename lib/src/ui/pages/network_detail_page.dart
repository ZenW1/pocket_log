// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/json.dart';
import '../../network/network_log_entry.dart';
import '../pocket_log_strings.dart';
import '../pocket_log_theme.dart';
import '../widgets/card_sliver.dart';
import '../widgets/copy_text.dart';
import '../widgets/entry_card.dart';
import '../widgets/json_view.dart';
import '../widgets/partial_selection_area.dart';
import '../widgets/pocket_log_page.dart';
import '../widgets/pocket_log_scope.dart';

/// Everything one entry recorded: headers, bodies, error and call site.
class PocketLogNetworkDetailPage extends StatelessWidget {
  /// Creates the page for [entry].
  const PocketLogNetworkDetailPage({super.key, required this.entry});

  /// The entry shown; the page updates as it changes.
  final NetworkLogEntry entry;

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
    return PartialSelectionArea(
        child: PocketLogPage(
      title: SelectionContainer.disabled(child: Text(strings.requestInfo)),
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
            'curl' when entry is HttpLogEntry => copyText(
                context,
                entry.toCurl(),
                'cURL',
              ),
            _ => copyText(context, entry.toMarkdown(), 'Markdown'),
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
        ListenableBuilder(
          listenable: entry,
          builder: (context, _) => SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 10, 4),
                  // The list may shorten these; here they are whole.
                  child: EntryCard(entry: entry, full: true),
                ),
              ),
              ..._sections(context),
            ],
          ),
        ),
      ],
    ));
  }

  /// The body comes last: it alone has no length limit.
  List<Widget> _sections(BuildContext context) {
    final entry = this.entry;
    final strings = PocketLogScope.stringsOf(context);
    return [
      if (entry.error case final error?)
        _Section(
          key: const ValueKey('error'),
          title: strings.error,
          value: error,
          tint: Theme.of(context).colorScheme.error,
          child: Text(
            error,
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ),
      if (entry.callSite case final callSite?)
        _Section(
          key: const ValueKey('callSite'),
          title: strings.callSite,
          value: callSite,
          collapsed: true,
          child: _LtrText(
            TextSpan(text: callSite),
            style: const TextStyle(
              fontSize: 10,
              fontFamily: 'monospace',
              fontFamilyFallback: ['Menlo', 'Courier', 'Courier New'],
            ),
          ),
        ),
      ...switch (entry) {
        HttpLogEntry() => [
            _headers(
                'requestHeaders', strings.requestHeaders, entry.requestHeaders),
            _body('requestBody', strings.requestBody, entry.payload),
            if (entry.responseHeaders case final headers?)
              _headers('responseHeaders', strings.responseHeaders, headers),
            _response(strings, entry.response),
          ],
        SocketRequestLogEntry() => [
            _Section(
              key: const ValueKey('namespace'),
              title: strings.namespace,
              value: entry.namespace,
              child: _LtrText(TextSpan(text: entry.namespace)),
            ),
            _body('requestBody', strings.requestBody, entry.payload),
            _response(strings, entry.response),
          ],
        EventLogEntry() => [
            _body('receivedData', strings.receivedData, entry.data),
          ],
      },
    ];
  }

  Widget _headers(String key, String title, Map<String, dynamic>? headers) =>
      _Section(
        key: ValueKey(key),
        title: title,
        value: headers == null || headers.isEmpty ? null : headers,
        collapsed: true,
      );

  Widget _body(String key, String title, Object? value) =>
      _Section(key: ValueKey(key), title: title, value: value);

  Widget _response(PocketLogStrings strings, Object? response) => _Section(
        key: const ValueKey('responseBody'),
        title: strings.responseBody,
        value: response,
        child: entry.isPending ? Text(strings.waitingForAnswerLong) : null,
      );
}

/// Text that reads left to right in every language, such as a URL, but
/// starts on the side the rest of the page does.
class _LtrText extends StatelessWidget {
  const _LtrText(this.span, {this.style});

  final TextSpan span;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text.rich(
        span,
        style: style,
        textDirection: TextDirection.ltr,
        textAlign: Directionality.of(context) == TextDirection.rtl
            ? TextAlign.right
            : TextAlign.left,
      );
}

/// A heading over a card, which it shows and hides. The content is [child],
/// or [value] as JSON; with neither, the heading says it is empty.
class _Section extends StatefulWidget {
  const _Section({
    super.key,
    required this.title,
    required this.value,
    this.child,
    this.collapsed = false,
    this.tint,
  });

  final String title;

  /// What the copy button copies; no button while `null` or empty.
  final Object? value;
  final Widget? child;
  final bool collapsed;
  final Color? tint;

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  late bool _expanded = !widget.collapsed;

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final child = widget.child;
    final hasValue = value != null && value != '';
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: SelectionContainer.disabled(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 10, end: 0),
              child: hasValue || child != null
                  ? _heading(context, hasValue)
                  : _emptyHeading(context),
            ),
          ),
        ),
        if (_expanded && (hasValue || child != null))
          CardSliver(
            tint: widget.tint,
            sliver: child == null
                ? JsonSliver(value: value)
                : SliverToBoxAdapter(child: child),
          ),
      ],
    );
  }

  Widget _title(BuildContext context) => Flexible(
        child: Text(
          widget.title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Widget _heading(BuildContext context, bool canCopy) {
    final strings = PocketLogScope.stringsOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            button: true,
            expanded: _expanded,
            child: InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    _title(context),
                    const SizedBox(width: 2),
                    Icon(
                      _expanded ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                      size: 24,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (canCopy)
          IconButton(
            tooltip: '${strings.copy}: ${widget.title}',
            icon: const Icon(Icons.copy_rounded),
            iconSize: 18,
            color: iconBlue(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () =>
                copyText(context, copyableJson(widget.value), widget.title),
          ),
      ],
    );
  }

  Widget _emptyHeading(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            _title(context),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                PocketLogScope.stringsOf(context).emptyBody,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
}
