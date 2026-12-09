import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../pocket_log_controller.dart';
import 'network_log_entry.dart';
import 'pocket_log_network.dart';

/// Logs every request a [Dio] makes to the debug tool's Network page.
///
/// ```dart
/// final dio = Dio()..interceptors.add(PocketLogDioInterceptor());
/// ```
///
/// Safe to share between concurrent requests: each request carries its own
/// log entry in [RequestOptions.extra].
class PocketLogDioInterceptor extends Interceptor {
  /// Logs to [logger], or to [PocketLog.instance]'s logger when omitted.
  PocketLogDioInterceptor({PocketLogNetwork? logger}) : _logger = logger;

  final PocketLogNetwork? _logger;

  PocketLogNetwork get logger => _logger ?? PocketLog.instance.network;

  static const _entryKey = 'pocket_log.entry';

  // Logging must never break the request it describes: every step is
  // guarded, and the request always goes on.

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!logger.isEnabled) return handler.next(options);
    _guard(() {
      options.extra[_entryKey] = logger.startHttp(
        method: options.method,
        url: options.uri.toString(),
        baseUrl: options.baseUrl,
        headers: options.headers,
        payload: _payloadOf(options.data),
      );
    });
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _guard(() {
      _entryOf(response.requestOptions)?.complete(
        statusCode: response.statusCode,
        headers: response.headers.map,
        data: response.data,
      );
    });
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _guard(() {
      final response = err.response;
      _entryOf(err.requestOptions)?.fail(
        _describe(err),
        statusCode: response?.statusCode,
        headers: response?.headers.map,
        data: response?.data,
      );
    });
    handler.next(err);
  }

  static void _guard(void Function() log) {
    try {
      log();
    } catch (error, stack) {
      debugPrint('pocket_log: could not log a request: $error');
      assert(() {
        debugPrintStack(stackTrace: stack, maxFrames: 5);
        return true;
      }());
    }
  }

  HttpLogEntry? _entryOf(RequestOptions options) {
    final entry = options.extra[_entryKey];
    return entry is HttpLogEntry ? entry : null;
  }

  static String _describe(DioException err) {
    final message = err.message ?? err.error?.toString();
    return message == null ? err.type.name : '${err.type.name}: $message';
  }

  static Object? _payloadOf(Object? data) {
    if (data is! FormData) return data;
    final preview = <String, dynamic>{};
    void put(String key, Object? value) {
      var unique = key;
      for (var i = 1; preview.containsKey(unique); i++) {
        unique = '$key[$i]';
      }
      preview[unique] = value;
    }

    for (final field in data.fields) {
      put(field.key, field.value);
    }
    for (final file in data.files) {
      put(file.key,
          '<file ${file.value.filename ?? ''} ${file.value.length}B>');
    }
    return preview;
  }
}
