import 'package:flutter/foundation.dart';

import 'network_log_entry.dart';

/// Which entries the Network page lists, beyond the search text.
///
/// Empty sets mean "any": a filter with no [methods] lets every method
/// through.
@immutable
class PocketLogNetworkFilter {
  /// Creates a filter; with no arguments it lets everything through.
  const PocketLogNetworkFilter({
    this.errorsOnly = false,
    this.pendingOnly = false,
    this.methods = const {},
    this.hosts = const {},
  });

  /// Only failed requests: an error, or a status of 400 or more.
  final bool errorsOnly;

  /// Only requests still waiting for an answer.
  final bool pendingOnly;

  /// Upper-case HTTP methods, such as `GET`. Leaves out sockets and events
  /// when not empty.
  final Set<String> methods;

  /// Hosts as [hostOf] gives them.
  final Set<String> hosts;

  /// Whether the filter lets every entry through.
  bool get isEmpty =>
      !errorsOnly && !pendingOnly && methods.isEmpty && hosts.isEmpty;

  /// Whether [entry] passes every part of the filter.
  bool accepts(NetworkLogEntry entry) {
    if (errorsOnly && !entry.hasError) return false;
    if (pendingOnly && !entry.isPending) return false;
    if (methods.isNotEmpty &&
        !(entry is HttpLogEntry && methods.contains(entry.method))) {
      return false;
    }
    if (hosts.isNotEmpty && !hosts.contains(hostOf(entry))) return false;
    return true;
  }

  /// The host an entry is grouped under: the URL's host for HTTP, the base
  /// URL's for sockets, the source for events.
  static String hostOf(NetworkLogEntry entry) {
    final url = switch (entry) {
      HttpLogEntry() => entry.url,
      _ => entry.baseUrl,
    };
    final host = url == null ? null : Uri.tryParse(url)?.host;
    if (host != null && host.isNotEmpty) return host;
    return switch (entry) {
      EventLogEntry() => entry.source,
      _ => entry.baseUrl ?? '',
    };
  }

  /// A copy with the given fields replaced.
  PocketLogNetworkFilter copyWith({
    bool? errorsOnly,
    bool? pendingOnly,
    Set<String>? methods,
    Set<String>? hosts,
  }) =>
      PocketLogNetworkFilter(
        errorsOnly: errorsOnly ?? this.errorsOnly,
        pendingOnly: pendingOnly ?? this.pendingOnly,
        methods: methods ?? this.methods,
        hosts: hosts ?? this.hosts,
      );

  /// [set] with [value] added, or removed when it was there.
  static Set<String> toggled(Set<String> set, String value) =>
      set.contains(value) ? ({...set}..remove(value)) : {...set, value};

  @override
  bool operator ==(Object other) =>
      other is PocketLogNetworkFilter &&
      other.errorsOnly == errorsOnly &&
      other.pendingOnly == pendingOnly &&
      setEquals(other.methods, methods) &&
      setEquals(other.hosts, hosts);

  @override
  int get hashCode => Object.hash(
        errorsOnly,
        pendingOnly,
        Object.hashAllUnordered(methods),
        Object.hashAllUnordered(hosts),
      );
}

/// Counts and timings over a set of entries, for the Network page's summary.
@immutable
class PocketLogNetworkStats {
  /// Creates stats from counts and timings already worked out.
  const PocketLogNetworkStats({
    required this.count,
    required this.failed,
    required this.pending,
    this.average,
    this.median,
    this.slowest,
  });

  /// Counts and times [entries].
  factory PocketLogNetworkStats.of(Iterable<NetworkLogEntry> entries) {
    var count = 0, failed = 0, pending = 0;
    final durations = <Duration>[];
    NetworkLogEntry? slowest;
    Duration? slowestTime;
    for (final entry in entries) {
      count++;
      if (entry.hasError) failed++;
      if (entry.isPending) pending++;
      final duration = durationOf(entry);
      if (duration == null) continue;
      durations.add(duration);
      if (slowestTime == null || duration > slowestTime) {
        slowestTime = duration;
        slowest = entry;
      }
    }
    durations.sort();
    return PocketLogNetworkStats(
      count: count,
      failed: failed,
      pending: pending,
      average: durations.isEmpty
          ? null
          : durations.reduce((a, b) => a + b) ~/ durations.length,
      median: durations.isEmpty ? null : durations[durations.length ~/ 2],
      slowest: slowest,
    );
  }

  /// How many entries there are.
  final int count;

  /// How many entries failed.
  final int failed;

  /// How many entries are still waiting for an answer.
  final int pending;

  /// Over the entries that have finished; `null` when none has.
  final Duration? average;

  /// The middle duration of the finished entries; `null` when none has.
  final Duration? median;

  /// The finished entry that took longest.
  final NetworkLogEntry? slowest;

  /// How long [entry] took, or `null` while pending and for events.
  static Duration? durationOf(NetworkLogEntry entry) => switch (entry) {
        HttpLogEntry() => entry.duration,
        SocketRequestLogEntry() => entry.duration,
        EventLogEntry() => null,
      };
}
