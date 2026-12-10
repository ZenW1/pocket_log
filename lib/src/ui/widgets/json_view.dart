// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/json.dart';

/// Pretty-printed, syntax-highlighted, selectable JSON.
class JsonView extends StatelessWidget {
  /// Shows [value] as JSON at [fontSize].
  const JsonView({super.key, required this.value, this.fontSize = 11});

  /// Any JSON-like value; it is pretty-printed for display.
  final Object? value;

  /// The text size.
  final double fontSize;

  /// Highlighting is skipped above this many characters, where a regex pass
  /// would stall the frame.
  static const highlightLimit = 100000;

  static final _token = RegExp(
    r'("(?:\\.|[^"\\])*")(\s*:)?|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|\b(true|false|null)\b',
  );

  /// Splits [json] into coloured spans.
  static List<TextSpan> highlight(String json, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    // Keys recede, values read as the content; numbers and literals share
    // one quiet accent.
    final keyColor = dark ? const Color(0xFF9EA4AF) : const Color(0xFF5A606C);
    final stringColor =
        dark ? const Color(0xFFE8E9EC) : const Color(0xFF16181D);
    final numberColor =
        dark ? const Color(0xFF93B4EE) : const Color(0xFF2F5BB5);
    final literalColor = numberColor;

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
  Widget build(BuildContext context) {
    final text = value is String ? value as String : prettyJson(value);
    final style = TextStyle(
      fontSize: fontSize,
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Menlo', 'Courier', 'Courier New'],
      color: Theme.of(context).colorScheme.onSurface,
    );
    if (value is String || text.length > highlightLimit) {
      return SelectableText(text, style: style);
    }
    return SelectableText.rich(
      TextSpan(children: highlight(text, Theme.of(context).brightness)),
      style: style,
    );
  }
}
