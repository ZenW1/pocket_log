// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/json.dart';
import '../pages/json_page.dart';
import 'json_row.dart';
import 'partial_selection_area.dart';
import 'pocket_log_scope.dart';

/// Pretty-printed, syntax-highlighted, selectable JSON.
///
/// Every line wraps under its own start, so nothing is cut off. Past
/// [maxLines], a last row opens the whole value on its own page.
class JsonView extends StatefulWidget {
  /// Shows [value] as JSON at [fontSize].
  const JsonView({
    super.key,
    required this.value,
    this.fontSize = 11,
    this.maxLines = 300,
    this.title = 'JSON',
  });

  /// Any JSON-like value; it is pretty-printed for display.
  final Object? value;

  /// The text size.
  final double fontSize;

  /// The most lines shown in place; the rest open on their own page.
  final int maxLines;

  /// The title of the page that shows the whole value.
  final String title;

  /// Highlighting is skipped for a line above this many characters, where a
  /// regex pass would stall the frame.
  static const highlightLimit = 100000;

  static final _token = RegExp(
    r'("(?:\\.|[^"\\])*")(\s*:)?|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|\b(true|false|null)\b',
  );

  /// Splits [json] into coloured spans.
  static List<TextSpan> highlight(String json, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final keyColor = dark ? const Color(0xFF9CDCFE) : const Color(0xFF0451A5);
    final stringColor =
        dark ? const Color(0xFFCE9178) : const Color(0xFFA31515);
    final numberColor =
        dark ? const Color(0xFFB5CEA8) : const Color(0xFF098658);
    final literalColor =
        dark ? const Color(0xFF569CD6) : const Color(0xFF0000FF);

    final spans = <TextSpan>[];
    var last = 0;
    for (final match in _token.allMatches(json)) {
      if (match.start > last) {
        spans.add(TextSpan(text: json.substring(last, match.start)));
      }
      if (match[1] != null) {
        final isKey = match[2] != null;
        spans.add(
          TextSpan(
            text: match[1],
            style: TextStyle(color: isKey ? keyColor : stringColor),
          ),
        );
        if (isKey) spans.add(TextSpan(text: match[2]));
      } else if (match[3] != null) {
        spans.add(
            TextSpan(text: match[3], style: TextStyle(color: numberColor)));
      } else {
        spans.add(
          TextSpan(text: match[4], style: TextStyle(color: literalColor)),
        );
      }
      last = match.end;
    }
    if (last < json.length) spans.add(TextSpan(text: json.substring(last)));
    return spans;
  }

  @override
  State<JsonView> createState() => _JsonViewState();
}

class _JsonViewState extends State<JsonView> {
  late JsonRows _rows = JsonRows(widget.value);

  @override
  void didUpdateWidget(JsonView old) {
    super.didUpdateWidget(old);
    final value = widget.value;
    // The app may have changed the same map in place; text can't change.
    final unchanged =
        identical(old.value, value) && (value is String || value is RawJson);
    if (!unchanged) _rows = JsonRows(value);
  }

  void _openAll() => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => JsonPage(value: widget.value, title: widget.title),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hidden = _rows.length - widget.maxLines;
    final rows = Directionality(
      // JSON reads left to right in every language.
      textDirection: TextDirection.ltr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in _rows.lines.take(widget.maxLines))
            JsonRow(line: line, step: _rows.step, fontSize: widget.fontSize),
        ],
      ),
    );
    // Scrolls only where the height is limited, such as in a dialog.
    final content = SingleChildScrollView(
      primary: false,
      child: hidden <= 0
          ? rows
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [rows, _more(context, hidden)],
            ),
    );
    if (SelectionContainer.maybeOf(context) != null) return content;
    return hidden <= 0
        ? SelectionArea(child: content)
        : PartialSelectionArea(child: content);
  }

  Widget _more(BuildContext context, int hidden) => SelectionContainer.disabled(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: _openAll,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  PocketLogScope.stringsOf(context).moreLines(hidden),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// All of [value] as JSON in a scroll view, building only the lines on
/// screen. Put a [PartialSelectionArea] around the page to make it selectable.
class JsonSliver extends StatefulWidget {
  /// Shows [value] as JSON.
  const JsonSliver({super.key, required this.value});

  /// Any JSON-like value.
  final Object? value;

  @override
  State<JsonSliver> createState() => _JsonSliverState();
}

class _JsonSliverState extends State<JsonSliver> {
  late JsonRows _rows = JsonRows(widget.value);

  @override
  void didUpdateWidget(JsonSliver old) {
    super.didUpdateWidget(old);
    if (!identical(old.value, widget.value)) _rows = JsonRows(widget.value);
  }

  @override
  Widget build(BuildContext context) => Directionality(
        // JSON reads left to right in every language.
        textDirection: TextDirection.ltr,
        child: SliverList.builder(
          itemCount: _rows.length,
          itemBuilder: (_, index) =>
              JsonRow(line: _rows.lines[index], step: _rows.step),
        ),
      );
}
