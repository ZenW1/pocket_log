import 'dart:js_interop';

import 'package:flutter/foundation.dart';

import 'store.dart';

@JS('localStorage')
external _Storage? get _localStorage;

extension type _Storage._(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
}

/// Saves the log in the browser's `localStorage`, for
/// [PocketLog.persistTo] on the web.
///
/// ```dart
/// import 'package:pocket_log/pocket_log_web.dart';
///
/// await PocketLog.instance.persistTo(PocketLogWebStore(), maxBytes: 1 << 20);
/// ```
///
/// Browsers allow about 5 MB per site, so keep `maxBytes` near 1 MB. When
/// storage is full, blocked (some private modes) or missing, saving is
/// skipped with one `debugPrint` and the app carries on.
class PocketLogWebStore implements PocketLogStore {
  /// A store under [key] in `localStorage`.
  PocketLogWebStore([this.key = 'pocket_log']);

  /// The `localStorage` key the log is kept under.
  final String key;

  bool _warned = false;

  void _warn(String what, Object error) {
    if (_warned) return;
    _warned = true;
    debugPrint('pocket_log: could not $what localStorage: $error');
  }

  @override
  Future<String?> read() async {
    try {
      return _localStorage?.getItem(key);
    } catch (error) {
      _warn('read', error);
      return null;
    }
  }

  @override
  Future<void> write(String data) async {
    try {
      _localStorage?.setItem(key, data);
    } catch (error) {
      // QuotaExceededError, or storage turned off.
      _warn('write to', error);
    }
  }
}
