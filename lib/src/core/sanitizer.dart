import 'dart:convert';

/// Makes detached, display-only copies of what the debug tool logs, and
/// optionally redacts secrets from them.
///
/// Every value the tool stores goes through [snapshot], so a later mutation of
/// the original map or list never changes what the log shows. With [redact]
/// off (the default) nothing else changes. Turn it on for builds that testers
/// or QA hold, so a screenshot of the network log never leaks a token:
///
/// ```dart
/// PocketLog.instance.sanitizer = const PocketLogSanitizer(redact: true);
/// ```
///
/// Subclass it to add your own rules; override [isSensitiveKey] for field
/// names, or [text] for free text.
class PocketLogSanitizer {
  const PocketLogSanitizer({
    this.redact = false,
    this.sensitiveKeys = defaultSensitiveKeys,
    this.sensitiveKeyFragments = defaultSensitiveKeyFragments,
    this.redactedText = '[REDACTED]',
    this.maxDepth = 12,
  });

  /// Whether to replace sensitive values with [redactedText].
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
  dynamic snapshot(dynamic value) => _snapshot(value, 0);

  dynamic _snapshot(dynamic value, int depth) {
    if (depth > maxDepth) return redact ? redactedText : value.toString();
    if (value == null || value is num || value is bool) return value;
    if (value is Map) {
      return <String, dynamic>{
        for (final entry in value.entries)
          entry.key.toString(): redact && isSensitiveKey(entry.key.toString())
              ? redactedText
              : _snapshot(entry.value, depth + 1),
      };
    }
    if (value is List<int> && value.length > 64) {
      return '<${value.length} bytes>';
    }
    if (value is Iterable) {
      return [for (final item in value) _snapshot(item, depth + 1)];
    }
    if (value is String) {
      final trimmed = value.trimLeft();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          return _snapshot(jsonDecode(value), depth + 1);
        } on FormatException {
          // Not JSON after all; fall through to plain text.
        }
      }
      return text(value);
    }
    try {
      final json = (value as dynamic).toJson();
      return _snapshot(json, depth + 1);
    } catch (_) {
      return text(value.toString());
    }
  }

  /// [value] with bearer tokens, JWTs and `key=value` secrets removed.
  String text(String value) {
    if (!redact) return value;
    return value
        .replaceAll(
          RegExp(r'\b(?:Bearer|Basic)\s+\S+', caseSensitive: false),
          redactedText,
        )
        .replaceAll(
          RegExp(r'\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'),
          redactedText,
        )
        .replaceAllMapped(
          RegExp(
            r'''(?<![a-zA-Z0-9_.-])([a-zA-Z][a-zA-Z0-9_.-]*)(["']?\s*[:=]\s*)("[^"\r\n]*"|'[^'\r\n]*'|[^\s,;&}]+)''',
          ),
          (match) => isSensitiveKey(match[1]!)
              ? '${match[1]}${match[2]}$redactedText'
              : match[0]!,
        );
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
