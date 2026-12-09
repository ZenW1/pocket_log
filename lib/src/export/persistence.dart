import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../console/pocket_log_console.dart';
import '../network/network_log_entry.dart';
import '../network/pocket_log_network.dart';
import '../network/simulator.dart';
import 'store.dart';

/// Saves the network log and console to a [PocketLogStore] as they change,
/// and reads the previous session back.
///
/// Writes are batched ([debounce]), except after a failure or an error line,
/// which are written at once: those are the moments a crash is likely to
/// follow. Also writes when the app goes to the background.
class PocketLogPersistence {
  /// Saves [network] and [console] to [store]. [PocketLog.persistTo] builds
  /// one; the other arguments set the fields of the same name.
  PocketLogPersistence({
    required this.store,
    required this.network,
    required this.console,
    this.keepNetwork = 200,
    this.keepConsole = 500,
    this.debounce = const Duration(seconds: 1),
    this.maxBytes = 1024 * 1024,
    this.keepBodyChars = 8000,
    this.keepSimulation = false,
  });

  /// Where the log is saved.
  final PocketLogStore store;

  /// The network log that is saved and restored.
  final PocketLogNetwork network;

  /// The console that is saved and restored.
  final PocketLogConsole console;

  /// The most network entries one save keeps, newest first.
  final int keepNetwork;

  /// The most console lines one save keeps, newest first.
  final int keepConsole;

  /// How long changes are gathered before they are written together.
  final Duration debounce;

  /// Longer text inside a saved entry (a body, a header) is cut to this
  /// many characters and marked `…[truncated N chars]`. The log in memory
  /// keeps it whole.
  final int keepBodyChars;

  /// Whether to save the simulator's rules and restore them on the next
  /// launch. Off by default: a fault left on after a restart surprises.
  /// The global offline switch and delay are never saved.
  final bool keepSimulation;

  /// About the most characters one save writes. The newest requests and
  /// lines are kept first; older ones are dropped to fit.
  final int maxBytes;

  // Each finished entry is encoded once, not on every save; an entry that
  // changes (its answer arrives) is encoded again.
  final _encoded = Expando<String>('pocket_log.encoded');
  final _watched = Expando<bool>('pocket_log.watched');

  /// How many entries and lines were encoded so far, for tests.
  @visibleForTesting
  int encodeCount = 0;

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
    if (keepSimulation) network.simulator.rules.addListener(_onChange);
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
      final items = [
        for (final item in json['network'] as List? ?? const [])
          if (item is Map) Map<String, dynamic>.from(item),
      ];
      var id = network.reserveIds(items.length);
      final entries = <NetworkLogEntry>[
        for (final item in items)
          if (_tryEntry(item, id++) case final entry?) entry,
      ];
      final lines = <ConsoleEntry>[
        for (final item in json['console'] as List? ?? const [])
          if (item is Map)
            ConsoleEntry.fromJson(Map<String, dynamic>.from(item)),
      ];
      network.restoreEntries(entries);
      console.restoreEntries(lines);
      if (keepSimulation && json['simulation'] is List) {
        network.simulator.rules.addAll([
          for (final item in json['simulation'] as List)
            if (item is Map)
              PocketLogSimulationRule.fromJson(Map<String, dynamic>.from(item)),
        ]);
      }
    } catch (error) {
      debugPrint('pocket_log: ignoring an unreadable saved log: $error');
    }
  }

  static NetworkLogEntry? _tryEntry(Map<String, dynamic> json, int id) {
    try {
      return NetworkLogEntry.fromJson(json, id: id);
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

  String _encodeEntry(NetworkLogEntry entry) {
    final cached = _encoded[entry];
    if (cached != null) return cached;
    if (_watched[entry] != true) {
      _watched[entry] = true;
      entry.addListener(() => _encoded[entry] = null);
    }
    encodeCount++;
    final text = jsonEncode(
      _capped(entry.toJson()),
      toEncodable: (value) => '$value',
    );
    // A pending entry will change; encoding it again next time is right.
    if (!entry.isPending) _encoded[entry] = text;
    return text;
  }

  Object? _capped(Object? value) => switch (value) {
        String() when value.length > keepBodyChars =>
          '${value.substring(0, keepBodyChars)}'
              '…[truncated ${value.length - keepBodyChars} chars]',
        Map() => {
            for (final entry in value.entries)
              '${entry.key}': _capped(entry.value),
          },
        List() => [for (final item in value) _capped(item)],
        _ => value,
      };

  String _encodeLine(ConsoleEntry line) {
    final cached = _encoded[line];
    if (cached != null) return cached;
    encodeCount++;
    return _encoded[line] = jsonEncode(_capped(line.toJson()));
  }

  String _encode() {
    final entries = network.logs.items;
    final lines = console.entries.items;
    var budget = maxBytes - 200;

    // Newest first, until the share of the budget runs out.
    final networkBudget = lines.isEmpty ? budget : budget * 3 ~/ 4;
    final kept = <String>[];
    var used = 0;
    for (var i = entries.length - 1; i >= 0 && kept.length < keepNetwork; i--) {
      final text = _encodeEntry(entries[i]);
      if (used + text.length + 1 > networkBudget) break;
      used += text.length + 1;
      kept.add(text);
    }
    budget -= used;

    final keptLines = <String>[];
    for (final line in lines.take(keepConsole)) {
      final text = _encodeLine(line);
      if (text.length + 1 > budget) break;
      budget -= text.length + 1;
      keptLines.add(text);
    }

    return '{"format":"pocket_log","version":1,'
        '"savedAt":${jsonEncode(DateTime.now().toIso8601String())},'
        '"network":[${kept.reversed.join(',')}],'
        '"console":[${keptLines.join(',')}]'
        '${keepSimulation ? ',"simulation":${jsonEncode([
                for (final rule in network.simulator.rules.items)
                  _capped(rule.toJson()),
              ], toEncodable: (value) => '$value')}' : ''}}';
  }

  /// Stops saving. Writes what is pending first.
  Future<void> stop() async {
    network.changes.removeListener(_onChange);
    console.entries.removeListener(_onChange);
    network.simulator.rules.removeListener(_onChange);
    _lifecycle?.dispose();
    _lifecycle = null;
    await flush();
  }
}
