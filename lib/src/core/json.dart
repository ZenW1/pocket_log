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
