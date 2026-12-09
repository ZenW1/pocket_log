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

  /// About the most bytes one save writes, counted as UTF-8. The newest
  /// requests and lines are kept first; older ones, and any single entry
  /// too big to fit, are dropped.
  final int maxBytes;

  // Each finished entry is encoded once, not on every save; an entry that
  // changes (its answer arrives) is encoded again.
  final _encoded = Expando<String>('pocket_log.encoded');
  final _encodedBytes = Expando<int>('pocket_log.bytes');
  final _watched = Expando<bool>('pocket_log.watched');

  /// How many entries and lines were encoded so far, for tests.
  @visibleForTesting
  int encodeCount = 0;

  Timer? _timer;
  Future<void>? _running;
  bool _dirty = false;
  int _lastErrorCount = 0;
  ConsoleEntry? _lastConsoleTop;
  AppLifecycleListener? _lifecycle;

  /// Reads the previous session into [network] and [console], marked as
  /// restored, then starts saving. A missing or unreadable save is ignored.
  ///
  /// With [restore] false the store is not read: for starting again with new
  /// options, when the previous session is already shown.
  Future<void> start({bool restore = true}) async {
    if (restore) await _restore();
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
            if (_tryLine(Map<String, dynamic>.from(item)) case final line?)
              line,
      ];
      network.restoreEntries(entries);
      console.restoreEntries(lines);
      if (keepSimulation && json['simulation'] is List) {
        network.simulator.rules.addAll([
          for (final item in json['simulation'] as List)
            if (item is Map)
              if (_tryRule(Map<String, dynamic>.from(item)) case final rule?)
                rule,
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

  static ConsoleEntry? _tryLine(Map<String, dynamic> json) {
    try {
      return ConsoleEntry.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  static PocketLogSimulationRule? _tryRule(Map<String, dynamic> json) {
    try {
      return PocketLogSimulationRule.fromJson(json);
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
      _timer = null;
      // In a microtask: the entry that just failed may still be telling its
      // other listeners, one of which forgets its stale encoding.
      scheduleMicrotask(() => unawaited(flush()));
    } else {
      _timer ??= Timer(debounce, () => unawaited(flush()));
    }
  }

  /// Writes now, if anything changed since the last write. Completes once
  /// everything changed so far is written, including by a write already
  /// running.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    for (var running = _running; running != null; running = _running) {
      await running;
    }
    if (!_dirty) return;
    final done = Completer<void>();
    _running = done.future;
    try {
      while (_dirty) {
        _dirty = false;
        await store.write(_encode());
      }
    } catch (error) {
      debugPrint('pocket_log: could not save the log: $error');
    } finally {
      _running = null;
      done.complete();
    }
  }

  String _encodeEntry(NetworkLogEntry entry) {
    final cached = _encoded[entry];
    if (cached != null) return cached;
    if (_watched[entry] != true) {
      _watched[entry] = true;
      entry.addListener(() {
        _encoded[entry] = null;
        _encodedBytes[entry] = null;
      });
    }
    encodeCount++;
    final text = jsonEncode(
      _capped(entry.toJson()),
      toEncodable: (value) => '$value',
    );
    // A pending entry will change; encoding it again next time is right.
    if (!entry.isPending) {
      _encoded[entry] = text;
      _encodedBytes[entry] = _utf8Length(text);
    }
    return text;
  }

  int _bytesOf(Object key, String text) =>
      _encodedBytes[key] ?? _utf8Length(text);

  /// The length of [text] in UTF-8, without encoding it.
  static int _utf8Length(String text) {
    var bytes = 0;
    for (var i = 0; i < text.length; i++) {
      final unit = text.codeUnitAt(i);
      if (unit < 0x80) {
        bytes += 1;
      } else if (unit < 0x800) {
        bytes += 2;
      } else if (unit >= 0xD800 && unit <= 0xDBFF && i + 1 < text.length) {
        bytes += 4; // A surrogate pair: one character, four bytes.
        i++;
      } else {
        bytes += 3;
      }
    }
    return bytes;
  }

  String _cut(String value) {
    var end = keepBodyChars;
    // Don't leave half of a surrogate pair behind.
    final last = value.codeUnitAt(end - 1);
    if (last >= 0xD800 && last <= 0xDBFF) end--;
    return '${value.substring(0, end)}'
        '…[truncated ${value.length - end} chars]';
  }

  Object? _capped(Object? value) => switch (value) {
        String() when value.length > keepBodyChars && keepBodyChars > 0 =>
          _cut(value),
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
    final text = jsonEncode(_capped(line.toJson()));
    _encodedBytes[line] = _utf8Length(text);
    return _encoded[line] = text;
  }

  String _encode() {
    final entries = network.logs.items;
    final lines = console.entries.items;
    final simulation = keepSimulation
        ? ',"simulation":${jsonEncode([
                for (final rule in network.simulator.rules.items)
                  _capped(rule.toJson()),
              ], toEncodable: (value) => '$value')}'
        : '';
    var budget = maxBytes - 200 - _utf8Length(simulation);

    // Newest first, while the share of the budget lasts. An entry too big for
    // what is left is skipped, not the end: older, smaller ones still fit.
    final networkBudget = lines.isEmpty ? budget : budget * 3 ~/ 4;
    final kept = <String>[];
    var used = 0;
    for (var i = entries.length - 1; i >= 0 && kept.length < keepNetwork; i--) {
      final text = _encodeEntry(entries[i]);
      final bytes = _bytesOf(entries[i], text) + 1;
      if (used + bytes > networkBudget) continue;
      used += bytes;
      kept.add(text);
    }
    budget -= used;

    final keptLines = <String>[];
    for (final line in lines.take(keepConsole)) {
      final text = _encodeLine(line);
      final bytes = _bytesOf(line, text) + 1;
      if (bytes > budget) continue;
      budget -= bytes;
      keptLines.add(text);
    }

    return '{"format":"pocket_log","version":1,'
        '"savedAt":${jsonEncode(DateTime.now().toIso8601String())},'
        '"network":[${kept.reversed.join(',')}],'
        '"console":[${keptLines.join(',')}]'
        '$simulation}';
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
