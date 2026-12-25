/// Where [PocketLog.persistTo] keeps the log between launches.
///
/// Implement it over whatever storage the app already uses, or use
/// `PocketLogFileStore` from `package:pocket_log/pocket_log_io.dart`.
abstract class PocketLogStore {
  /// Lets a store extend this class instead of implementing it.
  const PocketLogStore();

  /// The last saved text, or `null` when nothing was saved.
  Future<String?> read();

  /// Replaces the saved text with [data].
  Future<void> write(String data);
}

/// Keeps the log in memory only; for tests, and for platforms with no file
/// system.
class PocketLogMemoryStore implements PocketLogStore {
  /// Creates a store, holding [data] as if it had been saved before.
  PocketLogMemoryStore([this.data]);

  /// The saved text, or `null` when nothing was saved.
  String? data;

  /// How many times [write] ran.
  int writes = 0;

  @override
  Future<String?> read() async => data;

  @override
  Future<void> write(String data) async {
    writes++;
    this.data = data;
  }
}
