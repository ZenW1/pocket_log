import 'package:flutter/foundation.dart';

import 'store.dart';

/// Saves the log in the browser's `localStorage`, for
/// [PocketLog.persistTo] on the web.
///
/// This is the stand-in used off the web: it keeps nothing, so code shared
/// between platforms still compiles. Use `PocketLogFileStore` there.
class PocketLogWebStore implements PocketLogStore {
  /// A store under [key]; off the web it keeps nothing.
  PocketLogWebStore([this.key = 'pocket_log']);

  /// The `localStorage` key the log would be kept under.
  final String key;

  bool _warned = false;

  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String data) async {
    if (_warned) return;
    _warned = true;
    debugPrint('pocket_log: PocketLogWebStore keeps nothing off the web; '
        'use PocketLogFileStore from pocket_log_io.dart.');
  }
}
