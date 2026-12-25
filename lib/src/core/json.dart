import 'dart:convert';

const _encoder = JsonEncoder.withIndent('  ', _toEncodable);

Object? _toEncodable(Object? value) {
  try {
    // Most models expose toJson(); use it when present.
    return (value as dynamic).toJson();
  } catch (_) {
    return value.toString();
  }
}

/// Encodes [value] as indented JSON, falling back to `toString()` for any
/// object the encoder does not understand. Never throws.
String prettyJson(Object? value) {
  try {
    return _encoder.convert(value);
  } catch (error) {
    return 'Failed to encode as JSON: $error\n$value';
  }
}

/// JSON kept as it was written. Decoding it could change what it says: long
/// numbers lose digits, `1.10` becomes `1.1` and repeated keys disappear.
class RawJson {
  /// Wraps [source], which must be valid JSON.
  const RawJson(this.source);

  /// The JSON text.
  final String source;
}

/// One line of a value as the panel shows it.
class JsonLine {
  /// A line of [text] nested [depth] levels deep.
  const JsonLine(this.text, {this.depth = 0, this.isJson = true});

  /// The line, without its indentation.
  final String text;

  /// How many levels deep it is.
  final int depth;

  /// `false` for plain text, which gets no syntax colours.
  final bool isJson;
}

/// [value] as pretty-printed lines. A string is one line, breaks and all:
/// it is text to read, not JSON to indent.
List<JsonLine> jsonLines(Object? value) {
  if (value is String) return [JsonLine(value, isJson: false)];
  if (value is RawJson) return _indented(value.source);
  return [
    // An encoded string never holds a raw line break, so every line is
    // complete.
    for (final line in prettyJson(value).split('\n'))
      () {
        final text = line.trimLeft();
        return JsonLine(text, depth: (line.length - text.length) ~/ 2);
      }(),
  ];
}

/// The lines of [source], valid JSON, with only its spacing changed.
List<JsonLine> _indented(String source) {
  final lines = <JsonLine>[];
  final line = StringBuffer();
  var depth = 0;
  void endLine() {
    lines.add(JsonLine('$line', depth: depth));
    line.clear();
  }

  var i = 0;
  void skipSpace() {
    while (i < source.length && source.codeUnitAt(i) <= 0x20) {
      i++;
    }
  }

  for (skipSpace(); i < source.length; skipSpace()) {
    final start = i;
    final char = source[i++];
    switch (char) {
      case '"':
        while (source[i] != '"') {
          i += source[i] == r'\' ? 2 : 1;
        }
        line.write(source.substring(start, ++i));
      case '{' || '[':
        line.write(char);
        skipSpace();
        if (source[i] == '}' || source[i] == ']') {
          line.write(source[i++]);
        } else {
          endLine();
          depth++;
        }
      case '}' || ']':
        endLine();
        depth--;
        line.write(char);
      case ',':
        line.write(char);
        endLine();
      case ':':
        line.write(': ');
      default:
        line.write(char);
    }
  }
  endLine();
  return lines;
}

/// The text to copy for [value]: itself when it is text, otherwise JSON.
String copyableJson(Object? value) => switch (value) {
      String() => value,
      RawJson() => [
          for (final line in jsonLines(value))
            '${'  ' * line.depth}${line.text}',
        ].join('\n'),
      _ => prettyJson(value),
    };

/// Some text, and the JSON that follows it, if any.
typedef JsonPart = ({String text, RawJson? json});

/// [text] split around every JSON in it worth showing on its own lines: a map
/// with entries, or a list holding a map or a list.
List<JsonPart> splitJson(String text) {
  final parts = <JsonPart>[];
  var shown = 0;
  var from = 0;
  // Prefixes such as `[tag]` have brackets too, so many places are tried,
  // until the work adds up to reading the text a few times over.
  var budget = text.length * 5;
  while (budget > 0) {
    final start = text.indexOf(_open, from);
    if (start == -1) break;
    from = start + 1;
    final end = _closing(text, start);
    budget -= (end == -1 ? text.length : end) - start;
    if (end == -1) continue;
    final source = text.substring(start, end);
    final Object? value;
    try {
      value = jsonDecode(source);
    } on FormatException {
      continue;
    }
    from = end;
    if (value is Map && value.isNotEmpty ||
        value is List && value.any((item) => item is Map || item is List)) {
      parts.add((text: text.substring(shown, start), json: RawJson(source)));
      shown = end;
    }
  }
  if (shown < text.length || parts.isEmpty) {
    parts.add((text: text.substring(shown), json: null));
  }
  return parts;
}

final _open = RegExp(r'[{\[]');

/// Deeper JSON stays text: decoding it can overflow the stack on the web.
const _maxDepth = 500;

/// The index after the bracket that closes the one at [start], or -1.
int _closing(String text, int start) {
  final expected = <int>[];
  var inString = false;
  for (var i = start; i < text.length; i++) {
    if (expected.length > _maxDepth) return -1;
    final char = text.codeUnitAt(i);
    if (inString) {
      if (char == 0x5C) {
        i++; // A backslash: skip what it escapes.
      } else if (char == 0x22) {
        inString = false;
      }
      continue;
    }
    switch (char) {
      case 0x22: // "
        inString = true;
      case 0x7B: // {
        expected.add(0x7D);
      case 0x5B: // [
        expected.add(0x5D);
      case 0x7D || 0x5D:
        if (expected.removeLast() != char) return -1;
        if (expected.isEmpty) return i + 1;
    }
  }
  return -1;
}
