import 'dart:io';

import 'store.dart';

/// Saves the log to one file. Not available on the web.
///
/// ```dart
/// final dir = await getApplicationSupportDirectory(); // path_provider
/// await PocketLog.instance.persistTo(
///   PocketLogFileStore('${dir.path}/pocket_log.json'),
/// );
/// ```
class PocketLogFileStore implements PocketLogStore {
  /// Saves to the file at [path], creating its folder when needed.
  PocketLogFileStore(String path) : file = File(path);

  /// The file the log is read from and written to.
  final File file;

  @override
  Future<String?> read() async {
    try {
      return await file.readAsString();
    } on FileSystemException {
      return null;
    }
  }

  /// Writes to a temporary file first and renames it, so a crash mid-write
  /// never leaves a half-written log behind.
  @override
  Future<void> write(String data) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(data, flush: true);
    await temp.rename(file.path);
  }
}
