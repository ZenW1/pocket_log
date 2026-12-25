import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Makes detached, display-only copies of what the debug tool logs, and
/// optionally redacts secrets from them.
///
/// Every value the tool stores goes through [snapshot], so a later mutation of
/// the original map or list never changes what the log shows.
///
/// [redact] is on by default outside debug builds, so the build a tester or
/// QA holds never shows a token in a screenshot. Set it either way:
///
/// ```dart
/// PocketLog.instance.sanitizer = const PocketLogSanitizer(redact: true);
/// ```
///
/// Copies are also capped ([maxTextLength], [maxJsonLength], [maxItems],
/// [maxNodes]), so a multi-megabyte response costs a bounded amount of work on
/// the UI thread and of memory.
///
/// Subclass it to add your own rules; override [isSensitiveKey] for field
/// names, or [text] for free text.
class PocketLogSanitizer {
  /// Creates a sanitizer. Every argument is optional; each sets the field of
  /// the same name.
  const PocketLogSanitizer({
    this.redact = !kDebugMode,
    this.sensitiveKeys = defaultSensitiveKeys,
    this.sensitiveKeyFragments = defaultSensitiveKeyFragments,
    this.redactedText = '[REDACTED]',
    this.maxDepth = 32,
    this.maxTextLength = 50000,
    this.maxJsonLength = 1024 * 1024,
    this.maxItems = 1000,
    this.maxNodes = 20000,
  });

  /// Whether to replace sensitive values with [redactedText]. Defaults to on
  /// in profile and release builds, off in debug builds.
  final bool redact;

  /// Field names (normalised: lower case, letters and digits only) whose
  /// value is always redacted.
  final Set<String> sensitiveKeys;

  /// Fragments that redact any field name containing them, so `accessToken`,
  /// `refresh_token` and `X-Api-Token` are all caught by `token`.
  final Set<String> sensitiveKeyFragments;

  /// What a redacted value is replaced with.
  final String redactedText;

  /// How deep [snapshot] descends before giving up on a nested value.
  final int maxDepth;

  /// Longer text is cut to this many characters.
  final int maxTextLength;

  /// A JSON string up to this many characters is decoded and shown as a tree,
  /// which [maxItems] and [maxNodes] then cap. A longer one is kept as text,
  /// cut to [maxTextLength].
  final int maxJsonLength;

  /// The most entries copied from one map or list; the rest are summarised.
  final int maxItems;

  /// The most values copied by one [snapshot] across the whole tree; past it,
  /// values are replaced with `…`.
  final int maxNodes;

  /// The [sensitiveKeys] used when none are given, already normalised.
  static const defaultSensitiveKeys = <String>{
    'pin',
    'otp',
    'jwt',
    'auth',
    'pass',
    'pwd',
    'passphrase',
    'signature',
    'sessionid',
    'privatekey',
    'cvv',
    'cvc',
    'cardnumber',
  };

  /// The [sensitiveKeyFragments] used when none are given.
  static const defaultSensitiveKeyFragments = <String>{
    'token',
    'password',
    'secret',
    'credential',
    'authorization',
    'cookie',
    'apikey',
    'passcode',
    'pincode',
    'otpcode',
  };

  static String _normalise(String key) =>
      key.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  /// Whether the value stored under [key] should be hidden.
  bool isSensitiveKey(String key) {
    final name = _normalise(key);
    if (sensitiveKeys.contains(name)) return true;
    for (final fragment in sensitiveKeyFragments) {
      if (name.contains(fragment)) return true;
    }
    return false;
  }

  /// A deep, JSON-friendly copy of [value] with sensitive fields redacted.
  ///
  /// Strings that hold JSON are decoded, so a raw response body displays as
  /// a tree. Objects with a `toJson()` are converted through it; anything
  /// else becomes its `toString()`.
  dynamic snapshot(dynamic value) => _snapshot(value, 0, _Budget(maxNodes));

  dynamic _snapshot(dynamic value, int depth, _Budget budget) {
    if (budget.left-- <= 0) return '…';
    if (depth > maxDepth) {
      return redact ? redactedText : _cap(value.toString());
    }
    if (value == null || value is num || value is bool) return value;
    if (value is Map) {
      final copy = <String, dynamic>{};
      var count = 0;
      for (final entry in value.entries) {
        if (count == maxItems || budget.left <= 0) {
          copy['…'] = '${value.length - count} more entries';
          break;
        }
        count++;
        final key = entry.key.toString();
        copy[key] = redact && isSensitiveKey(key)
            ? redactedText
            : _snapshot(entry.value, depth + 1, budget);
      }
      return copy;
    }
    if (value is List<int> && value.length > 64) {
      return '<${value.length} bytes>';
    }
    if (value is Iterable) {
      final copy = <dynamic>[];
      for (final item in value) {
        if (copy.length == maxItems || budget.left <= 0) {
          copy.add('… ${value.length - copy.length} more items');
          break;
        }
        copy.add(_snapshot(item, depth + 1, budget));
      }
      return copy;
    }
    if (value is String) {
      final trimmed = value.trimLeft();
      if (value.length <= maxJsonLength &&
          (trimmed.startsWith('{') || trimmed.startsWith('['))) {
        try {
          return _snapshot(jsonDecode(value), depth + 1, budget);
        } catch (_) {
          // Not JSON after all, or nested so deep that decoding it overflows
          // the stack on the web; fall through to plain text.
        }
      }
      return text(value);
    }
    try {
      final json = (value as dynamic).toJson();
      return _snapshot(json, depth + 1, budget);
    } catch (_) {
      return text(value.toString());
    }
  }

  String _cap(String value) => value.length <= maxTextLength
      ? value
      : '${value.substring(0, maxTextLength)}'
          '… (${value.length - maxTextLength} more characters)';

  /// [value] with bearer tokens, JWTs and `key=value` secrets removed.
  ///
  /// Text longer than [maxTextLength] is cut first.
  String text(String value) {
    value = _cap(value);
    if (!redact) return value;
    return _redactPairs(
      value
          .replaceAll(
            // Up to a space, or a quote that ends the string around it.
            RegExp(
                r'''\b(?:Bearer|Basic)\s+\S+?(?=\\{0,8}["'](?:[\s,;:}\]]|$)|\s|$)''',
                caseSensitive: false),
            redactedText,
          )
          .replaceAll(
            RegExp(r'\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'),
            redactedText,
          ),
    );
  }

  static final _key = RegExp(
      r'''(?<![a-zA-Z0-9_.-])([a-zA-Z][a-zA-Z0-9_.-]*)(\\{0,8}["']|)\s*[:=]\s*''');

  /// A quoted string (whose last backslash may be part of the text, or whose
  /// quotes are escaped in JSON within JSON), or everything up to a separator.
  /// The closing quote of a string the pair itself sits in is left alone.
  static final _pairValue = RegExp(
    r'''"(?:\\.|[^"\\\r\n])*"|"[^"\r\n]*"'''
    r'''|'(?:\\.|[^'\\\r\n])*'|'[^'\r\n]*[']'''
    r'''|(\\{1,8}["'])[^\r\n]*?(?<!\\)\1(?=[\s,;}\]]|$)'''
    r'''|[^\s,;&}]*[^\s,;&}"'\\]''',
  );
  static final _quote = RegExp(r'''\\*["']''');

  /// Hides the value of every `key=value` or `"key": "value"` whose key is
  /// sensitive. Other keys are stepped over without their value, which may
  /// hold pairs of its own: `Response: {"token": "abc"}`.
  String _redactPairs(String value) {
    final out = StringBuffer();
    var done = 0;
    for (final key in _key.allMatches(value)) {
      if (key.start < done || !isSensitiveKey(key[1]!)) continue;
      final secret = _pairValue.matchAsPrefix(value, key.end)?[0];
      if (secret == null) continue;
      // Quoted like the value, or like its key, so JSON stays JSON.
      final quote = _quote.matchAsPrefix(secret)?[0] ?? key[2]!;
      out
        ..write(value.substring(done, key.end))
        ..write('$quote$redactedText$quote');
      done = key.end + secret.length;
    }
    return '$out${value.substring(done)}';
  }

  /// [value] as a URL, with user info and sensitive query values removed.
  String uri(String value) {
    if (!redact) return value;
    final Uri parsed;
    try {
      parsed = Uri.parse(value);
    } on FormatException {
      return text(value);
    }
    if (!parsed.hasQuery && parsed.userInfo.isEmpty) return value;
    return parsed
        .replace(
          userInfo: '',
          queryParameters: parsed.hasQuery
              ? {
                  for (final entry in parsed.queryParametersAll.entries)
                    entry.key: isSensitiveKey(entry.key)
                        ? [redactedText]
                        : entry.value,
                }
              : null,
        )
        .toString();
  }
}

/// Values [PocketLogSanitizer.snapshot] may still copy.
class _Budget {
  _Budget(this.left);
  int left;
}

/// Copies nothing: used while the tool is disabled, so an entry handed back
/// to the caller costs no work and holds no data.
class PocketLogInertSanitizer extends PocketLogSanitizer {
  /// Creates the sanitizer the tool uses while it is disabled.
  const PocketLogInertSanitizer() : super(redact: true);

  @override
  dynamic snapshot(dynamic value) => switch (value) {
        Map() => const <String, dynamic>{},
        Iterable() => const <dynamic>[],
        _ => null,
      };

  @override
  String text(String value) => '';

  @override
  String uri(String value) => '';
}
