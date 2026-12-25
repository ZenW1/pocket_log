// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/json.dart';
import 'json_view.dart';

/// The lines of one value and how far each level is indented.
class JsonRows {
  /// Splits [value] into lines. Costly for a big value: keep the result.
  factory JsonRows(Object? value) {
    final lines = jsonLines(value);
    var deepest = 0;
    for (final line in lines) {
      if (line.depth > deepest) deepest = line.depth;
    }
    // Deep values indent less, so text always keeps most of the width.
    return JsonRows._(lines, deepest <= 8 ? 12 : 96 / deepest);
  }

  const JsonRows._(this.lines, this.step);

  /// Every line, in order.
  final List<JsonLine> lines;

  /// The indentation of one level.
  final double step;

  /// How many lines there are.
  int get length => lines.length;
}

/// One line of JSON. Long text wraps under the start of the line.
class JsonRow extends StatefulWidget {
  /// Shows [line], indented by [step] a level.
  const JsonRow({
    super.key,
    required this.line,
    required this.step,
    this.fontSize = 11,
  });

  /// The line shown.
  final JsonLine line;

  /// The indentation of one level.
  final double step;

  /// The text size.
  final double fontSize;

  @override
  State<JsonRow> createState() => _JsonRowState();
}

class _JsonRowState extends State<JsonRow> {
  late final _selection = _RowSelection(widget.line);

  @override
  void didUpdateWidget(JsonRow old) {
    super.didUpdateWidget(old);
    _selection.line = widget.line;
  }

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = widget.line;
    final plain = !line.isJson || line.text.length > JsonView.highlightLimit;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: line.depth * widget.step),
      child: SelectionContainer(
        delegate: _selection,
        child: Text.rich(
          TextSpan(
            text: plain ? line.text : null,
            children:
                plain ? null : JsonView.highlight(line.text, theme.brightness),
          ),
          style: TextStyle(
            fontSize: widget.fontSize,
            height: 1.45,
            fontFamily: 'monospace',
            fontFamilyFallback: const ['Menlo', 'Courier', 'Courier New'],
            color: theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

/// Puts back the indentation and the line break when a selection runs over
/// several rows; Flutter joins separate texts with nothing in between.
class _RowSelection extends MultiSelectableSelectionContainerDelegate {
  _RowSelection(this.line);

  JsonLine line;

  // Where each edge of the selection lies: `previous` is before this row and
  // `next` after it.
  SelectionResult? _start;
  SelectionResult? _end;

  @override
  SelectedContent? getSelectedContent() {
    final content = super.getSelectedContent();
    if (content == null) return null;
    bool reaches(SelectionResult side) => _start == side || _end == side;
    final indent = reaches(SelectionResult.previous) ? '  ' * line.depth : '';
    final lineBreak = reaches(SelectionResult.next) ? '\n' : '';
    return SelectedContent(plainText: '$indent${content.plainText}$lineBreak');
  }

  /// Where [edge] lies. The result of the event can't tell: an edge exactly
  /// at the end of the text counts as `next`, though nothing more follows.
  SelectionResult _sideOf(Offset edge) {
    final y =
        MatrixUtils.transformPoint(Matrix4.inverted(getTransformTo(null)), edge)
            .dy;
    if (y < 0) return SelectionResult.previous;
    if (y >= containerSize.height) return SelectionResult.next;
    return SelectionResult.end;
  }

  @override
  SelectionResult dispatchSelectionEvent(SelectionEvent event) {
    final result = super.dispatchSelectionEvent(event);
    switch (event) {
      case SelectionEdgeUpdateEvent():
        if (event.type == SelectionEventType.startEdgeUpdate) {
          _start = _sideOf(event.globalPosition);
        } else {
          _end = _sideOf(event.globalPosition);
        }
      case GranularlyExtendSelectionEvent(:final isEnd) ||
            DirectionallyExtendSelectionEvent(:final isEnd):
        if (isEnd) {
          _end = result;
        } else {
          _start = result;
        }
      case SelectAllSelectionEvent():
        _start = SelectionResult.previous;
        _end = SelectionResult.next;
      default:
        _start = _end = null;
    }
    return result;
  }

  @override
  void ensureChildUpdated(Selectable selectable) {}
}
