import 'package:flutter/foundation.dart';

import '../core/observable_list.dart';

/// One way to bend the network for requests whose URL matches.
@immutable
class PocketLogSimulationRule {
  const PocketLogSimulationRule({
    this.pattern = '',
    this.method,
    this.delay = Duration.zero,
    this.statusCode,
    this.body,
    this.offline = false,
    this.enabled = true,
  });

  /// A piece of the URL, such as `/login` or `api.example.com/orders`.
  /// Empty matches every request.
  final String pattern;

  /// Only this upper-case method, or any when `null`.
  final String? method;

  /// Waited before the request goes out (or before the fake answer).
  final Duration delay;

  /// Answer with this status instead of sending the request.
  final int? statusCode;

  /// The fake answer's body, with [statusCode]. A small JSON error when
  /// omitted.
  final Object? body;

  /// Fail as if there were no connection.
  final bool offline;

  final bool enabled;

  bool matches(String method, Uri url) =>
      enabled &&
      (this.method == null || this.method == method.toUpperCase()) &&
      (pattern.isEmpty || url.toString().contains(pattern));

  /// A short label, such as `503 · 2.0s`, for the list and the log.
  String get label => [
        if (offline) 'offline',
        if (statusCode != null) '$statusCode',
        if (delay > Duration.zero)
          '+${(delay.inMilliseconds / 1000).toStringAsFixed(1)}s',
      ].join(' · ');

  PocketLogSimulationRule copyWith({bool? enabled}) => PocketLogSimulationRule(
        pattern: pattern,
        method: method,
        delay: delay,
        statusCode: statusCode,
        body: body,
        offline: offline,
        enabled: enabled ?? this.enabled,
      );
}

/// What the simulator decided for one request.
@immutable
class PocketLogSimulation {
  const PocketLogSimulation({
    this.delay = Duration.zero,
    this.offline = false,
    this.statusCode,
    this.body,
  });

  final Duration delay;
  final bool offline;
  final int? statusCode;
  final Object? body;

  /// Whether the request should not be sent at all.
  bool get replacesRequest => offline || statusCode != null;

  /// The body of a fake answer.
  Object? get responseBody =>
      body ?? {'error': 'Simulated by PocketLog', 'statusCode': statusCode};

  String get label => [
        if (offline) 'offline',
        if (statusCode != null) 'fake $statusCode',
        if (delay > Duration.zero) 'delayed ${delay.inMilliseconds}ms',
      ].join(', ');

  /// Waits out [delay].
  Future<void> wait() =>
      delay > Duration.zero ? Future.delayed(delay) : Future.value();
}

/// Slows down or breaks requests on purpose, for testing loading states,
/// error screens and retry logic without touching the server.
///
/// Both [PocketLogDioInterceptor] and [PocketLogHttpClient] apply it; the
/// Simulate page in the panel edits it. From code:
///
/// ```dart
/// PocketLog.instance.network.simulator
///   ..rules.add(const PocketLogSimulationRule(pattern: '/login', statusCode: 500));
/// ```
///
/// It only acts while [PocketLog.enabled] is on.
class PocketLogSimulator {
  /// Every request fails as if there were no connection.
  final ValueNotifier<bool> offline = ValueNotifier(false);

  /// Added to every request.
  final ValueNotifier<Duration> delay = ValueNotifier(Duration.zero);

  /// Checked in order; every matching rule applies, later ones winning for
  /// the status code.
  final ObservableList<PocketLogSimulationRule> rules = ObservableList();

  /// Fires when anything above changes.
  Listenable get changes => Listenable.merge([offline, delay, rules]);

  bool get isActive =>
      offline.value ||
      delay.value > Duration.zero ||
      rules.items.any((rule) => rule.enabled);

  /// What to do with a request, or `null` to leave it alone.
  PocketLogSimulation? match(String method, Uri url) {
    if (!isActive) return null;
    var wait = delay.value;
    var isOffline = offline.value;
    int? statusCode;
    Object? body;
    for (final rule in rules.items) {
      if (!rule.matches(method, url)) continue;
      wait += rule.delay;
      isOffline = isOffline || rule.offline;
      if (rule.statusCode != null) {
        statusCode = rule.statusCode;
        body = rule.body;
      }
    }
    if (wait == Duration.zero && !isOffline && statusCode == null) return null;
    return PocketLogSimulation(
      delay: wait,
      offline: isOffline,
      statusCode: statusCode,
      body: body,
    );
  }

  /// Turns everything off.
  void reset() {
    offline.value = false;
    delay.value = Duration.zero;
    rules.clear();
  }
}
