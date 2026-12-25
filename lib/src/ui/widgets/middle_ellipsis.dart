import 'package:flutter/widgets.dart';

/// Text that, when it doesn't fit in [maxLines], loses its middle instead of
/// its end: two URLs often differ only in their last part.
class MiddleEllipsisText extends StatelessWidget {
  /// Shows [text], shortened in the middle when needed.
  const MiddleEllipsisText(
    this.text, {
    super.key,
    this.prefix,
    this.style,
    this.maxLines = 1,
    this.textDirection,
    this.textAlign = TextAlign.start,
  });

  /// Comes first and is never shortened, such as a label.
  final TextSpan? prefix;

  /// The whole text.
  final String text;

  /// Merged with the ambient [DefaultTextStyle].
  final TextStyle? style;

  /// The most lines used.
  final int maxLines;

  /// The direction of [text]; the ambient one when omitted.
  final TextDirection? textDirection;

  /// How the lines are aligned, in [textDirection].
  final TextAlign textAlign;

  /// Text longer than this is cut to its first 400 and last 600 code units
  /// before anything is measured.
  static const _measured = 1000;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(this.style);
    final direction = textDirection ?? Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    // Text draws bold when the platform asks for it; measure the same.
    final measuredStyle = MediaQuery.boldTextOf(context)
        ? style.merge(const TextStyle(fontWeight: FontWeight.bold))
        : style;

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          textDirection: direction,
          textScaler: scaler,
          maxLines: maxLines,
          locale: locale,
        );
        bool fits(String candidate) {
          painter
            ..text = TextSpan(style: measuredStyle, children: [
              if (prefix case final prefix?) prefix,
              TextSpan(text: candidate),
            ])
            ..layout(maxWidth: constraints.maxWidth);
          return !painter.didExceedMaxLines;
        }

        final shown = _shorten(fits);
        painter.dispose();
        return Text.rich(
          TextSpan(children: [
            if (prefix case final prefix?) prefix,
            TextSpan(text: shown),
          ]),
          style: this.style,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          textDirection: textDirection,
          textAlign: textAlign,
        );
      },
    );
  }

  String _shorten(bool Function(String) fits) {
    final long = text.length > _measured;
    if (!long && fits(text)) return text;

    final head = (long ? text.substring(0, 400) : text).characters.toList();
    final tail =
        (long ? text.substring(text.length - 600) : text).characters.toList();
    // How many characters are kept: 40% from the start, 60% from the end.
    String keeping(int count) {
      final start = count * 2 ~/ 5;
      return '${head.take(start).join()}…'
          '${tail.skip(tail.length - (count - start)).join()}';
    }

    var low = 0;
    var high = long ? _measured : tail.length - 1;
    // Cutting by code units above can leave fewer characters than that.
    while (high > 0 &&
        (high * 2 ~/ 5 > head.length || high - high * 2 ~/ 5 > tail.length)) {
      high--;
    }
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (fits(keeping(middle))) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return keeping(low);
  }
}
