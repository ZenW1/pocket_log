import 'package:flutter/foundation.dart';

import '../core/json.dart';
import '../core/sanitizer.dart';
import 'graphql.dart';

/// Identifies a *kind* of log entry, not a single one: two requests to the
/// same endpoint share a key, so hiding one hides them all.
@immutable
class PocketLogKey {
  /// Creates a key from an entry's [type], [host] and [name].
  const PocketLogKey(this.type, this.host, this.name);

  /// `http`, `socket_request` or `event`.
  final String type;

  /// The base URL, or for an event without one, its source.
  final String? host;

  /// The endpoint's path for HTTP (or the GraphQL operation), and the event
  /// name for sockets and events.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is PocketLogKey &&
      other.type == type &&
      other.host == host &&
      other.name == name;

  @override
  int get hashCode => Object.hash(type, host, name);

  @override
  String toString() => '$type ${host ?? ''} $name';
}

/// One row of the network log. Entries are [ChangeNotifier]s: an HTTP request
/// is logged when it is sent and updated in place when its answer arrives.
sealed class NetworkLogEntry extends ChangeNotifier {
  NetworkLogEntry({
    required this.id,
    required this.sanitizer,
    this.pageName,
    String? baseUrl,
    this.callSite,
  }) : baseUrl = baseUrl == null ? null : sanitizer.uri(baseUrl);

  /// Increases with every entry the logger creates.
  final int id;

  /// Cleans and copies what the entry records; see [PocketLogSanitizer].
  final PocketLogSanitizer sanitizer;

  /// The screen that was on top when the entry was created.
  final String? pageName;

  /// The server the entry talked to, sanitised; `null` when not given.
  final String? baseUrl;

  /// The app frames that led to this entry, when the logger captures them.
  final String? callSite;

  /// Whether the entry was read back from an earlier session's saved log.
  bool restored = false;

  /// A plain JSON map of everything the entry recorded, for export and for
  /// saving. [NetworkLogEntry.fromJson] reads it back.
  Map<String, dynamic> toJson();

  Map<String, dynamic> _baseJson(String type) => {
        'type': type,
        'id': id,
        if (pageName != null) 'pageName': pageName,
        if (baseUrl != null) 'baseUrl': baseUrl,
        if (callSite != null) 'callSite': callSite,
        if (error != null) 'error': error,
      };

  /// Rebuilds an entry from [toJson]'s output, marked [restored]. Throws a
  /// [FormatException] when [json] is not one.
  ///
  /// [id] replaces the saved number, as [PocketLogNetwork.reserveIds] gives
  /// it, so a restored entry never shares a number with a new one.
  static NetworkLogEntry fromJson(Map<String, dynamic> json, {int? id}) {
    const sanitizer = PocketLogSanitizer(redact: false);
    DateTime? time(String key) =>
        json[key] is String ? DateTime.tryParse(json[key] as String) : null;
    Map<String, dynamic>? map(String key) =>
        json[key] is Map ? Map<String, dynamic>.from(json[key] as Map) : null;
    id ??= json['id'] is int ? json['id'] as int : -1;
    final pageName = json['pageName'] as String?;
    final baseUrl = json['baseUrl'] as String?;
    final callSite = json['callSite'] as String?;
    final NetworkLogEntry entry = switch (json['type']) {
      'http' => HttpLogEntry(
          id: id,
          sanitizer: sanitizer,
          pageName: pageName,
          baseUrl: baseUrl,
          callSite: callSite,
          method: json['method'] as String? ?? 'GET',
          url: json['url'] as String? ?? '',
          requestHeaders: map('requestHeaders'),
          payload: json['payload'],
          sentAt: time('sentAt'),
        )
          ..statusCode = json['statusCode'] as int?
          ..responseHeaders = map('responseHeaders')
          ..response = json['response']
          ..receivedAt = time('receivedAt')
          ..simulation = json['simulation'] as String?,
      'socket_request' => SocketRequestLogEntry(
          id: id,
          sanitizer: sanitizer,
          pageName: pageName,
          baseUrl: baseUrl,
          callSite: callSite,
          namespace: json['namespace'] as String? ?? '/',
          event: json['event'] as String? ?? '',
          payload: json['payload'],
          sentAt: time('sentAt'),
        )
          ..response = json['response']
          ..receivedAt = time('receivedAt'),
      'event' => EventLogEntry(
          id: id,
          sanitizer: sanitizer,
          pageName: pageName,
          baseUrl: baseUrl,
          callSite: callSite,
          source: json['source'] as String? ?? '',
          event: json['event'] as String? ?? '',
          data: json['data'],
          receivedAt: time('receivedAt'),
        ),
      final type => throw FormatException('Unknown entry type', type),
    };
    if (json['error'] case final String error) entry._error = error;
    return entry..restored = true;
  }

  String? _error;

  /// The failure, already sanitised for display.
  String? get error => _error;

  /// The kind of entry this is; hiding a key hides every entry with it.
  PocketLogKey get key;

  /// When the entry started: sent for a request, received for an event.
  DateTime get timestamp;

  /// The one-line label the list shows.
  String get title;

  /// Whether the entry is still waiting for an answer.
  bool get isPending => false;

  /// Whether the entry failed.
  bool get hasError => _error != null;

  /// Whether the entry matches the Network page's search text [query].
  bool matches(String query) =>
      title.toLowerCase().contains(query.toLowerCase());

  /// A Markdown summary, for pasting into an issue or a chat.
  String toMarkdown();

  void _setError(Object error) {
    _error = sanitizer.text(error.toString());
  }
}

/// An HTTP request and, once it arrives, its response or error.
class HttpLogEntry extends NetworkLogEntry {
  /// Logs a request about to be sent. [url], [requestHeaders] and [payload]
  /// are sanitised and copied; [sentAt] defaults to now.
  HttpLogEntry({
    required super.id,
    required super.sanitizer,
    super.pageName,
    super.baseUrl,
    super.callSite,
    required this.method,
    required String url,
    Map<String, dynamic>? requestHeaders,
    Object? payload,
    DateTime? sentAt,
  })  : url = sanitizer.uri(url),
        requestHeaders = requestHeaders == null
            ? null
            : sanitizer.snapshot(requestHeaders) as Map<String, dynamic>,
        payload = sanitizer.snapshot(payload),
        sentAt = sentAt ?? DateTime.now();

  /// The upper-case HTTP method, such as `GET`.
  final String method;

  /// The full request URL, sanitised.
  final String url;

  /// The request headers, sanitised; `null` when not logged.
  final Map<String, dynamic>? requestHeaders;

  /// The request body, sanitised.
  final dynamic payload;

  /// When the request was sent.
  final DateTime sentAt;

  /// The response's status code; `null` until it arrives or when there is none.
  int? statusCode;

  /// The response headers, sanitised.
  Map<String, dynamic>? responseHeaders;

  /// The response body, sanitised.
  dynamic response;

  /// When the response or error arrived; `null` while pending.
  DateTime? receivedAt;

  /// Sends the request again, through the same client, as a new entry.
  /// Set by [PocketLogDioInterceptor] (when given its `dio`) and
  /// [PocketLogHttpClient]; `null` when the request can't be repeated.
  Future<void> Function()? resend;

  /// What the network simulator did to this request, such as
  /// `fake 503, delayed 2000ms`; `null` when it was left alone.
  String? simulation;

  @override
  DateTime get timestamp => sentAt;

  /// The GraphQL operation this request carries, or `null` when it isn't
  /// GraphQL. Worked out once, from the body or the URL.
  late final PocketLogGraphQLOperation? graphQL =
      PocketLogGraphQLOperation.detect(payload, url);

  @override
  String get title =>
      graphQL == null ? '[$method] $url' : 'GraphQL ${graphQL!.label}';

  @override
  bool get isPending => receivedAt == null;

  @override
  bool get hasError =>
      super.hasError || (statusCode != null && statusCode! >= 400);

  /// How long the request took; `null` while pending.
  Duration? get duration => receivedAt?.difference(sentAt);

  /// Two GraphQL operations on one endpoint are different kinds, so hiding
  /// `GetUser` keeps `Login` showing.
  @override
  PocketLogKey get key => PocketLogKey(
        'http',
        baseUrl,
        graphQL == null
            ? Uri.tryParse(url)?.path ?? url
            : 'GraphQL ${graphQL!.type} ${graphQL!.name ?? '(anonymous)'}',
      );

  /// Records a response.
  void complete({
    int? statusCode,
    Map<String, dynamic>? headers,
    Object? data,
  }) {
    this.statusCode = statusCode;
    responseHeaders = headers == null
        ? null
        : sanitizer.snapshot(headers) as Map<String, dynamic>;
    response = sanitizer.snapshot(data);
    receivedAt = DateTime.now();
    notifyListeners();
  }

  /// Records a failure, with whatever response came with it.
  void fail(
    Object error, {
    int? statusCode,
    Map<String, dynamic>? headers,
    Object? data,
  }) {
    _setError(error);
    if (statusCode != null) this.statusCode = statusCode;
    if (headers != null) {
      responseHeaders = sanitizer.snapshot(headers) as Map<String, dynamic>;
    }
    if (data != null) response = sanitizer.snapshot(data);
    receivedAt = DateTime.now();
    notifyListeners();
  }

  @override
  bool matches(String query) {
    final q = query.toLowerCase();
    return url.toLowerCase().contains(q) ||
        (graphQL?.label.toLowerCase().contains(q) ?? false) ||
        method.toLowerCase() == q ||
        statusCode?.toString() == q;
  }

  @override
  Map<String, dynamic> toJson() => {
        ..._baseJson('http'),
        'method': method,
        'url': url,
        'sentAt': sentAt.toIso8601String(),
        if (requestHeaders != null) 'requestHeaders': requestHeaders,
        if (payload != null) 'payload': payload,
        if (statusCode != null) 'statusCode': statusCode,
        if (responseHeaders != null) 'responseHeaders': responseHeaders,
        if (response != null) 'response': response,
        if (receivedAt != null) 'receivedAt': receivedAt!.toIso8601String(),
        if (simulation != null) 'simulation': simulation,
      };

  /// A cURL command that repeats the request, as far as the log can tell.
  String toCurl() {
    final buffer = StringBuffer("curl -X $method '${_shellQuote(url)}'");
    requestHeaders?.forEach((key, value) {
      buffer.write(" \\\n  -H '${_shellQuote('$key: $value')}'");
    });
    if (payload != null) {
      final body = payload is String ? payload as String : prettyJson(payload);
      buffer.write(" \\\n  --data '${_shellQuote(body)}'");
    }
    return buffer.toString();
  }

  static String _shellQuote(String value) => value.replaceAll("'", r"'\''");

  @override
  String toMarkdown() => '''
HTTP **[$method]** `$url`${statusCode == null ? '' : ' → $statusCode'}${graphQL == null ? '' : '\n\nGraphQL: **${graphQL!.label}**'}

Request Headers:
```json
${prettyJson(requestHeaders)}
```

Request Body:
```json
${prettyJson(payload)}
```

Response Headers:
```json
${prettyJson(responseHeaders)}
```

Response Data:
```json
${prettyJson(response)}
```
${error == null ? '' : '\nError:\n```\n$error\n```\n'}''';
}

/// A request over a socket (an emit with an acknowledgement).
class SocketRequestLogEntry extends NetworkLogEntry {
  /// Logs a socket request about to be sent. [namespace], [event] and
  /// [payload] are sanitised; [sentAt] defaults to now.
  SocketRequestLogEntry({
    required super.id,
    required super.sanitizer,
    super.pageName,
    super.baseUrl,
    super.callSite,
    required String namespace,
    required String event,
    Object? payload,
    DateTime? sentAt,
  })  : namespace = sanitizer.text(namespace),
        event = sanitizer.text(event),
        payload = sanitizer.snapshot(payload),
        sentAt = sentAt ?? DateTime.now();

  /// The socket namespace, such as `/`.
  final String namespace;

  /// The event name emitted.
  final String event;

  /// What was sent with the event, sanitised.
  final dynamic payload;

  /// When the request was sent.
  final DateTime sentAt;

  /// The acknowledgement's data, sanitised.
  dynamic response;

  /// When the acknowledgement or error arrived; `null` while pending.
  DateTime? receivedAt;

  @override
  DateTime get timestamp => sentAt;

  @override
  String get title => event;

  @override
  bool get isPending => receivedAt == null;

  /// How long the acknowledgement took; `null` while pending.
  Duration? get duration => receivedAt?.difference(sentAt);

  @override
  PocketLogKey get key => PocketLogKey('socket_request', baseUrl, event);

  @override
  Map<String, dynamic> toJson() => {
        ..._baseJson('socket_request'),
        'namespace': namespace,
        'event': event,
        'sentAt': sentAt.toIso8601String(),
        if (payload != null) 'payload': payload,
        if (response != null) 'response': response,
        if (receivedAt != null) 'receivedAt': receivedAt!.toIso8601String(),
      };

  /// Records the acknowledgement's [data].
  void complete(Object? data) {
    response = sanitizer.snapshot(data);
    receivedAt = DateTime.now();
    notifyListeners();
  }

  /// Records a failure instead of an acknowledgement.
  void fail(Object error) {
    _setError(error);
    receivedAt = DateTime.now();
    notifyListeners();
  }

  @override
  String toMarkdown() => '''
Socket `${baseUrl ?? ''}` $namespace

Event: **$event**

Request Body:
```json
${prettyJson(payload)}
```

Response Data:
```json
${prettyJson(response)}
```
${error == null ? '' : '\nError:\n```\n$error\n```\n'}''';
}

/// Something that arrived without being asked for: a socket event, a push
/// notification, a webhook.
class EventLogEntry extends NetworkLogEntry {
  /// Logs an event that arrived. [source], [event] and [data] are
  /// sanitised; [receivedAt] defaults to now.
  EventLogEntry({
    required super.id,
    required super.sanitizer,
    super.pageName,
    super.baseUrl,
    super.callSite,
    required String source,
    required String event,
    Object? data,
    DateTime? receivedAt,
  })  : source = sanitizer.text(source),
        event = sanitizer.text(event),
        data = sanitizer.snapshot(data),
        receivedAt = receivedAt ?? DateTime.now();

  /// Where it came from, such as `socket`, `FCM` or `onMessageOpenedApp`.
  final String source;

  /// The event's name.
  final String event;

  /// What came with the event, sanitised.
  final dynamic data;

  /// When the event arrived.
  final DateTime receivedAt;

  @override
  DateTime get timestamp => receivedAt;

  @override
  String get title => event;

  @override
  PocketLogKey get key => PocketLogKey('event', baseUrl ?? source, event);

  @override
  Map<String, dynamic> toJson() => {
        ..._baseJson('event'),
        'source': source,
        'event': event,
        'receivedAt': receivedAt.toIso8601String(),
        if (data != null) 'data': data,
      };

  @override
  bool matches(String query) {
    final q = query.toLowerCase();
    return event.toLowerCase().contains(q) ||
        source.toLowerCase().contains(q) ||
        prettyJson(data).toLowerCase().contains(q);
  }

  @override
  String toMarkdown() => '''
Event **$event** from `$source`${baseUrl == null ? '' : ' ($baseUrl)'}

Received at: ${receivedAt.toIso8601String()}

Data:
```json
${prettyJson(data)}
```
''';
}
