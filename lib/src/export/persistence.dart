import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../console/pocket_log_console.dart';
import '../network/network_log_entry.dart';
import '../network/pocket_log_network.dart';
import 'store.dart';

/// Saves the network log and console to a [PocketLogStore] as they change,
/// and reads the previous session back.
///
/// Writes are batched ([debounce]), except after a failure or an error line,
/// which are written at once: those are the moments a crash is likely to
/// follow. Also writes when the app goes to the background.
class PocketLogPersistence {
  PocketLogPersistence({
    required this.store,
    required this.network,
    required this.console,
    this.keepNetwork = 200,
    this.keepConsole = 500,
    this.debounce = const Duration(seconds: 1),
  });

  final PocketLogStore store;
  final PocketLogNetwork network;
  final PocketLogConsole console;
  final int keepNetwork;
  final int keepConsole;
  final Duration debounce;

  Timer? _timer;
  bool _writing = false;
  bool _dirty = false;
  int _lastErrorCount = 0;
  ConsoleEntry? _lastConsoleTop;
  AppLifecycleListener? _lifecycle;

  /// Reads the previous session into [network] and [console], marked as
  /// restored, then starts saving. A missing or unreadable save is ignored.
  Future<void> start() async {
    await _restore();
    _lastErrorCount = _errorCount();
    _lastConsoleTop = console.entries.isEmpty ? null : console.entries[0];
    network.changes.addListener(_onChange);
    console.entries.addListener(_onChange);
    try {
      _lifecycle = AppLifecycleListener(onHide: flush, onPause: flush);
    } catch (_) {
      // No binding yet: saving still works, just not on backgrounding.
    }
  }

  Future<void> _restore() async {
    final String? text;
    try {
      text = await store.read();
    } catch (error) {
      debugPrint('pocket_log: could not read the saved log: $error');
      return;
    }
    if (text == null || text.isEmpty) return;
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      final entries = <NetworkLogEntry>[
        for (final item in json['network'] as List? ?? const [])
          if (item is Map)
            if (_tryEntry(Map<String, dynamic>.from(item)) case final entry?)
              entry,
      ];
      final lines = <ConsoleEntry>[
        for (final item in json['console'] as List? ?? const [])
          if (item is Map)
            ConsoleEntry.fromJson(Map<String, dynamic>.from(item)),
      ];
      network.restoreEntries(entries);
      console.restoreEntries(lines);
    } catch (error) {
      debugPrint('pocket_log: ignoring an unreadable saved log: $error');
    }
  }

  static NetworkLogEntry? _tryEntry(Map<String, dynamic> json) {
    try {
      return NetworkLogEntry.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  int _errorCount() =>
      network.logs.items.where((entry) => entry.hasError).length;

  void _onChange() {
    _dirty = true;
    final errors = _errorCount();
    final top = console.entries.isEmpty ? null : console.entries[0];
    final urgent = errors > _lastErrorCount ||
        (top != null && top != _lastConsoleTop && top.isError);
    _lastErrorCount = errors;
    _lastConsoleTop = top;
    if (urgent) {
      _timer?.cancel();
      unawaited(flush());
    } else {
      _timer ??= Timer(debounce, () => unawaited(flush()));
    }
  }

  /// Writes now, if anything changed since the last write.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (!_dirty) return;
    if (_writing) return; // The running write starts another when it ends.
    _writing = true;
    try {
      while (_dirty) {
        _dirty = false;
        await store.write(_encode());
      }
    } catch (error) {
      debugPrint('pocket_log: could not save the log: $error');
    } finally {
      _writing = false;
    }
  }

  String _encode() {
    final entries = network.logs.items;
    final lines = console.entries.items;
    return jsonEncode({
      'format': 'pocket_log',
      'version': 1,
      'savedAt': DateTime.now().toIso8601String(),
      'network': [
        for (final entry in entries.skip(
          entries.length > keepNetwork ? entries.length - keepNetwork : 0,
        ))
          entry.toJson(),
      ],
      'console': [for (final line in lines.take(keepConsole)) line.toJson()],
    }, toEncodable: (value) => '$value');
  }

  /// Stops saving. Writes what is pending first.
  Future<void> stop() async {
    network.changes.removeListener(_onChange);
    console.entries.removeListener(_onChange);
    _lifecycle?.dispose();
    _lifecycle = null;
    await flush();
  }
}
