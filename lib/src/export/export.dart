import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../console/pocket_log_console.dart';
import '../core/json.dart';
import '../network/network_log_entry.dart';

/// A log turned into a file, ready to copy, save or share.
@immutable
class PocketLogExportFile {
  /// Creates a file named [name], holding [content] of type [mimeType].
  const PocketLogExportFile({
    required this.name,
    required this.mimeType,
    required this.content,
  });

  /// A file name with its extension, such as `pocket_log_20260101_1204.har`.
  final String name;

  /// The file's MIME type, such as `application/json`.
  final String mimeType;

  /// The file's text.
  final String content;
}

/// Builds the files behind the Network page's Export menu.
abstract final class PocketLogExport {
  /// The HTTP entries as a HAR 1.2 file, which Chrome DevTools, Firefox and
  /// Charles open directly. Sockets and events are left out; they have no
  /// place in HAR.
  static PocketLogExportFile har(Iterable<NetworkLogEntry> entries) {
    final log = {
      'log': {
        'version': '1.2',
        'creator': {'name': 'pocket_log', 'version': '1'},
        'entries': [
          for (final entry in entries)
            if (entry is HttpLogEntry) _harEntry(entry),
        ],
      },
    };
    return PocketLogExportFile(
      name: 'pocket_log_${_stamp()}.har',
      mimeType: 'application/json',
      content: const JsonEncoder.withIndent('  ').convert(log),
    );
  }

  /// Everything logged, network and console, as PocketLog's own JSON.
  static PocketLogExportFile json({
    required Iterable<NetworkLogEntry> network,
    Iterable<ConsoleEntry> console = const [],
    Map<String, Object?>? appInfo,
  }) {
    final data = {
      'format': 'pocket_log',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      if (appInfo != null) 'appInfo': appInfo,
      'network': [for (final entry in network) entry.toJson()],
      'console': [for (final line in console) line.toJson()],
    };
    return PocketLogExportFile(
      name: 'pocket_log_${_stamp()}.json',
      mimeType: 'application/json',
      content: const JsonEncoder.withIndent('  ').convert(_jsonSafe(data)),
    );
  }

  static Map<String, dynamic> _harEntry(HttpLogEntry entry) {
    final uri = Uri.tryParse(entry.url);
    final duration = entry.duration?.inMilliseconds ?? -1;
    final requestType = _contentType(entry.requestHeaders);
    final responseType = _contentType(entry.responseHeaders);
    final responseText = _text(entry.response);
    return {
      'startedDateTime': entry.sentAt.toUtc().toIso8601String(),
      'time': duration < 0 ? 0 : duration,
      'request': {
        'method': entry.method,
        'url': entry.url,
        'httpVersion': 'HTTP/1.1',
        'cookies': <Object>[],
        'headers': _headers(entry.requestHeaders),
        'queryString': [
          if (uri != null)
            for (final param in uri.queryParametersAll.entries)
              for (final value in param.value)
                {'name': param.key, 'value': value},
        ],
        if (entry.payload != null)
          'postData': {
            'mimeType': requestType ?? 'application/json',
            'text': _text(entry.payload),
          },
        'headersSize': -1,
        'bodySize': -1,
      },
      'response': {
        'status': entry.statusCode ?? 0,
        'statusText': entry.error ?? '',
        'httpVersion': 'HTTP/1.1',
        'cookies': <Object>[],
        'headers': _headers(entry.responseHeaders),
        'content': {
          'size': responseText.length,
          'mimeType': responseType ?? 'application/json',
          'text': responseText,
        },
        'redirectURL': '',
        'headersSize': -1,
        'bodySize': -1,
      },
      'cache': <String, Object>{},
      'timings': {
        'send': 0,
        'wait': duration < 0 ? -1 : duration,
        'receive': 0,
      },
      if (entry.pageName != null) '_page': entry.pageName,
      if (entry.simulation != null) '_simulation': entry.simulation,
      if (entry.error != null) '_error': entry.error,
    };
  }

  static List<Map<String, String>> _headers(Map<String, dynamic>? headers) => [
        if (headers != null)
          for (final header in headers.entries)
            for (final value
                in header.value is List ? header.value as List : [header.value])
              {'name': header.key, 'value': '$value'},
      ];

  static String? _contentType(Map<String, dynamic>? headers) {
    if (headers == null) return null;
    for (final header in headers.entries) {
      if (header.key.toLowerCase() != 'content-type') continue;
      final value = header.value;
      return '${value is List && value.isNotEmpty ? value.first : value}';
    }
    return null;
  }

  static String _text(Object? value) => switch (value) {
        null => '',
        String() => value,
        _ => prettyJson(value),
      };

  /// [value] with anything `jsonEncode` can't take turned into text.
  static Object? _jsonSafe(Object? value) => switch (value) {
        null || bool() || num() || String() => value,
        Map() => {
            for (final entry in value.entries)
              '${entry.key}': _jsonSafe(entry.value),
          },
        Iterable() => [for (final item in value) _jsonSafe(item)],
        _ => '$value',
      };

  static String _stamp() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }
}
