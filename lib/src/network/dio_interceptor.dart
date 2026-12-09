import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../pocket_log_controller.dart';
import 'network_log_entry.dart';
import 'pocket_log_network.dart';
import 'simulator.dart';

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
  ///
  /// Pass the [dio] it is added to, to turn on the Resend button:
  ///
  /// ```dart
  /// final dio = Dio();
  /// dio.interceptors.add(PocketLogDioInterceptor(dio: dio));
  /// ```
  PocketLogDioInterceptor({PocketLogNetwork? logger, this.dio})
      : _logger = logger;

  final PocketLogNetwork? _logger;

  /// The client Resend sends through; no Resend when `null`.
  final Dio? dio;

  /// Where requests are logged: the logger given, or [PocketLog.instance]'s.
  PocketLogNetwork get logger => _logger ?? PocketLog.instance.network;

  static const _entryKey = 'pocket_log.entry';

  // Logging must never break the request it describes: every step is
  // guarded, and the request always goes on.

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final logger = this.logger;
    if (!logger.isEnabled) return handler.next(options);
    final simulation = logger.simulator.match(options.method, options.uri);
    _guard(() {
      final entry = logger.startHttp(
        method: options.method,
        url: options.uri.toString(),
        baseUrl: options.baseUrl,
        headers: options.headers,
        payload: _payloadOf(options.data),
      );
      entry.simulation = simulation?.label;
      if (dio case final dio?) {
        final copy = _copyOf(options);
        if (copy != null) entry.resend = () => dio.fetch<dynamic>(copy());
      }
      options.extra[_entryKey] = entry;
    });
    if (simulation == null) return handler.next(options);
    _simulate(simulation, options, handler);
  }

  static Future<void> _simulate(
    PocketLogSimulation simulation,
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    await simulation.wait();
    if (simulation.offline) {
      return handler.reject(
        DioException.connectionError(
          requestOptions: options,
          reason: 'Simulated offline by PocketLog',
        ),
        true,
      );
    }
    final statusCode = simulation.statusCode;
    if (statusCode == null) return handler.next(options);
    final response = Response<dynamic>(
      requestOptions: options,
      statusCode: statusCode,
      // In the shape the caller asked for, as a real answer would be.
      data: switch (options.responseType) {
        ResponseType.plain => simulation.encodedBody,
        ResponseType.bytes => utf8.encode(simulation.encodedBody),
        ResponseType.stream =>
          ResponseBody.fromString(simulation.encodedBody, statusCode),
        _ => simulation.responseBody,
      },
      headers: Headers.fromMap({
        Headers.contentTypeHeader: [simulation.contentType],
      }),
    );
    final valid = options.validateStatus(statusCode);
    if (valid) return handler.resolve(response, true);
    handler.reject(
      DioException.badResponse(
        statusCode: statusCode,
        requestOptions: options,
        response: response,
      ),
      true,
    );
  }

  /// A way to build the request again for Resend, or `null` when its body
  /// can't be sent twice (a stream).
  static RequestOptions Function()? _copyOf(RequestOptions options) {
    final data = options.data;
    if (data is Stream) return null;
    final extra = Map<String, dynamic>.of(options.extra)..remove(_entryKey);
    return () => options.copyWith(
          data: data is FormData ? data.clone() : data,
          extra: Map.of(extra),
          headers: Map.of(options.headers),
        );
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
