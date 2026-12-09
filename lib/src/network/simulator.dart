import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/observable_list.dart';

/// One way to bend the network for requests whose URL matches.
@immutable
class PocketLogSimulationRule {
  /// Creates a rule; with no arguments it matches every request and does
  /// nothing to it.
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

  /// Whether the rule applies; a disabled rule is kept but ignored.
  final bool enabled;

  /// Whether the rule applies to a [method] request to [url].
  bool matches(String method, Uri url) =>
      enabled &&
      (this.method == null || this.method == method.toUpperCase()) &&
      (pattern.isEmpty || url.toString().contains(pattern));

  /// A short label, such as `503 · 2.0s`, for the list and the log.
  String get label => [
        if (offline) 'offline',
        if (statusCode != null) '$statusCode${body == null ? '' : ' + body'}',
        if (delay > Duration.zero)
          '+${(delay.inMilliseconds / 1000).toStringAsFixed(1)}s',
      ].join(' · ');

  /// A copy with the given fields replaced. A `null` argument keeps the
  /// field as it is; to drop the method, status or body, build a new rule.
  PocketLogSimulationRule copyWith({
    String? pattern,
    String? method,
    Duration? delay,
    int? statusCode,
    Object? body,
    bool? offline,
    bool? enabled,
  }) =>
      PocketLogSimulationRule(
        pattern: pattern ?? this.pattern,
        method: method ?? this.method,
        delay: delay ?? this.delay,
        statusCode: statusCode ?? this.statusCode,
        body: body ?? this.body,
        offline: offline ?? this.offline,
        enabled: enabled ?? this.enabled,
      );

  /// A plain JSON map of the rule; [PocketLogSimulationRule.fromJson] reads
  /// it back.
  Map<String, dynamic> toJson() => {
        'pattern': pattern,
        if (method != null) 'method': method,
        if (delay > Duration.zero) 'delayMs': delay.inMilliseconds,
        if (statusCode != null) 'statusCode': statusCode,
        if (body != null) 'body': body,
        if (offline) 'offline': true,
        'enabled': enabled,
      };

  /// Reads back [toJson]'s output.
  factory PocketLogSimulationRule.fromJson(Map<String, dynamic> json) =>
      PocketLogSimulationRule(
        pattern: json['pattern'] as String? ?? '',
        method: json['method'] as String?,
        delay: Duration(milliseconds: json['delayMs'] as int? ?? 0),
        statusCode: json['statusCode'] as int?,
        body: json['body'],
        offline: json['offline'] == true,
        enabled: json['enabled'] != false,
      );
}

/// What the simulator decided for one request.
@immutable
class PocketLogSimulation {
  /// Creates a decision; with no arguments the request is left alone.
  const PocketLogSimulation({
    this.delay = Duration.zero,
    this.offline = false,
    this.statusCode,
    this.body,
  });

  /// How long to wait before the request goes out, or before the fake answer.
  final Duration delay;

  /// Whether to fail as if there were no connection.
  final bool offline;

  /// The status of the fake answer; `null` sends the real request.
  final int? statusCode;

  /// The fake answer's body as given by the rule; see [responseBody].
  final Object? body;

  /// Whether the request should not be sent at all.
  bool get replacesRequest => offline || statusCode != null;

  /// The body of a fake answer.
  Object? get responseBody =>
      body ?? {'error': 'Simulated by PocketLog', 'statusCode': statusCode};

  /// A short description, such as `fake 503, delayed 2000ms`, for the log.
  String get label => [
        if (offline) 'offline',
        if (statusCode != null) 'fake $statusCode',
        if (delay > Duration.zero) 'delayed ${delay.inMilliseconds}ms',
      ].join(', ');

  /// Whether the fake answer is plain text rather than JSON.
  bool get isTextBody => responseBody is String;

  /// The fake answer as it goes over the wire: text as it is, anything else
  /// as JSON.
  String get encodedBody => switch (responseBody) {
        final String text => text,
        final other => jsonEncode(other),
      };

  /// The fake answer's content type, matching [encodedBody].
  String get contentType =>
      isTextBody ? 'text/plain; charset=utf-8' : 'application/json';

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
  /// A simulator with nothing switched on.
  PocketLogSimulator() {
    changes.addListener(() => _active.value = isActive);
  }

  final _active = ValueNotifier(false);

  /// Whether anything is switched on, as a listenable; the floating button
  /// shows a mark while it is.
  ValueListenable<bool> get active => _active;

  /// Every request fails as if there were no connection.
  final ValueNotifier<bool> offline = ValueNotifier(false);

  /// Added to every request.
  final ValueNotifier<Duration> delay = ValueNotifier(Duration.zero);

  /// Checked in order; every matching rule applies, later ones winning for
  /// the status code.
  final ObservableList<PocketLogSimulationRule> rules = ObservableList();

  /// Fires when anything above changes.
  Listenable get changes => Listenable.merge([offline, delay, rules]);

  /// Whether anything is switched on: offline, a delay or an enabled rule.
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
