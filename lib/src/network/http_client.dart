import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../pocket_log_controller.dart';
import 'network_log_entry.dart';
import 'pocket_log_network.dart';

/// An `http` [http.Client] that logs every request to the Network page.
///
/// ```dart
/// final client = PocketLogHttpClient();            // wraps a new Client
/// final client = PocketLogHttpClient(IOClient());  // or your own
/// ```
///
/// Responses still stream: the body is passed through as it arrives and
/// copied for the log on the side, up to [maxLoggedBytes].
class PocketLogHttpClient extends http.BaseClient {
  /// Wraps [inner], or a new [http.Client] when omitted. Logs to [logger],
  /// or to [PocketLog.instance]'s logger.
  PocketLogHttpClient({
    http.Client? inner,
    PocketLogNetwork? logger,
    this.maxLoggedBytes = 1024 * 1024,
  })  : _inner = inner ?? http.Client(),
        _logger = logger;

  final http.Client _inner;
  final PocketLogNetwork? _logger;

  /// Response bodies larger than this are logged as their size only.
  final int maxLoggedBytes;

  /// Where requests are logged: the logger given, or [PocketLog.instance]'s.
  PocketLogNetwork get logger => _logger ?? PocketLog.instance.network;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final logger = this.logger;
    if (!logger.isEnabled) return _inner.send(request);

    HttpLogEntry? entry;
    _guard(() {
      entry = logger.startHttp(
        method: request.method,
        url: request.url.toString(),
        baseUrl: request.url.hasAuthority ? request.url.origin : null,
        headers: request.headers,
        payload: _payloadOf(request),
      );
      final copy = _copyOf(request);
      if (copy != null) entry!.resend = () => send(copy()).then(_drain);
    });

    final simulation = logger.simulator.match(request.method, request.url);
    try {
      if (simulation != null) {
        _guard(() => entry?.simulation = simulation.label);
        await simulation.wait();
        if (simulation.offline) {
          throw http.ClientException(
            'Simulated offline by PocketLog',
            request.url,
          );
        }
        if (simulation.statusCode case final statusCode?) {
          final response = http.StreamedResponse(
            http.ByteStream.fromBytes(utf8.encode(simulation.encodedBody)),
            statusCode,
            request: request,
            headers: {'content-type': simulation.contentType},
          );
          return _logged(response, entry);
        }
      }
      return _logged(await _inner.send(request), entry);
    } catch (error) {
      _guard(() => entry?.fail(error));
      rethrow;
    }
  }

  http.StreamedResponse _logged(
    http.StreamedResponse response,
    HttpLogEntry? entry,
  ) {
    if (entry == null) return response;
    final chunks = <int>[];
    var size = 0;
    var tooBig = false;
    void finish() => _guard(() {
          entry.complete(
            statusCode: response.statusCode,
            headers: response.headers,
            data: tooBig
                ? '<$size bytes, not logged>'
                : _bodyOf(chunks, response.headers['content-type']),
          );
        });

    final body = response.stream.transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (chunk, sink) {
          size += chunk.length;
          if (!tooBig) {
            if (size > maxLoggedBytes) {
              tooBig = true;
              chunks.clear();
            } else {
              chunks.addAll(chunk);
            }
          }
          sink.add(chunk);
        },
        handleError: (error, stack, sink) {
          _guard(() => entry.fail(error, statusCode: response.statusCode));
          sink.addError(error, stack);
        },
        handleDone: (sink) {
          if (entry.isPending) finish();
          sink.close();
        },
      ),
    );

    return http.StreamedResponse(
      http.ByteStream(body),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();

  static Future<void> _drain(http.StreamedResponse response) =>
      response.stream.drain<void>();

  static Object? _bodyOf(List<int> bytes, String? contentType) {
    if (bytes.isEmpty) return null;
    final type = contentType?.toLowerCase() ?? '';
    final isText = type.isEmpty ||
        type.contains('json') ||
        type.contains('text') ||
        type.contains('xml') ||
        type.contains('javascript') ||
        type.contains('form-urlencoded');
    return isText ? utf8.decode(bytes, allowMalformed: true) : bytes;
  }

  static Object? _payloadOf(http.BaseRequest request) => switch (request) {
        http.Request() =>
          request.bodyBytes.isEmpty ? null : _bodyOf(request.bodyBytes, null),
        http.MultipartRequest() => {
            ...request.fields,
            for (final file in request.files)
              file.field: '<file ${file.filename ?? ''} ${file.length}B>',
          },
        _ => '<streamed body>',
      };

  /// A way to build [request] again, for Resend; `null` when its body
  /// can't be read twice.
  static http.BaseRequest Function()? _copyOf(http.BaseRequest request) {
    if (request is! http.Request) return null;
    final method = request.method;
    final url = request.url;
    final headers = Map.of(request.headers);
    final body = request.bodyBytes;
    return () => http.Request(method, url)
      ..headers.addAll(headers)
      ..bodyBytes = body;
  }

  static void _guard(void Function() log) {
    try {
      log();
    } catch (error) {
      debugPrint('pocket_log: could not log a request: $error');
    }
  }
}
