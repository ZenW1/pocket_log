import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers every request locally: `/fail` with a 404, `/slow/<ms>` after a
/// delay, anything else with a JSON echo of the path.
class _FakeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    if (path.startsWith('/slow/')) {
      await Future<void>.delayed(
        Duration(milliseconds: int.parse(path.split('/').last)),
      );
    }
    final status = path == '/fail' ? 404 : 200;
    return ResponseBody.fromString(
      jsonEncode({'path': path}),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('PocketLogNetwork', () {
    late PocketLog tool;

    setUp(() => tool = PocketLog());

    test('records a request and completes it in place', () {
      final entry = tool.network.startHttp(
        method: 'post',
        url: 'https://api.example.com/login',
        headers: {'Authorization': 'Bearer abc'},
        payload: {'user': 'sam'},
      );
      expect(entry.method, 'POST');
      expect(entry.isPending, isTrue);
      expect(tool.network.logs.length, 1);

      var notified = false;
      entry.addListener(() => notified = true);
      entry.complete(statusCode: 200, data: '{"ok":true}');

      expect(notified, isTrue);
      expect(entry.isPending, isFalse);
      expect(entry.response, {'ok': true});
      expect(entry.duration, isNotNull);
    });

    test('drops the oldest entries past maxEntries', () {
      tool.network.maxEntries = 3;
      for (var i = 0; i < 5; i++) {
        tool.network.logEvent(source: 'socket', event: 'e$i');
      }
      final events = tool.network.logs.items.cast<EventLogEntry>();
      expect(events.map((e) => e.event), ['e2', 'e3', 'e4']);
    });

    test('hides every entry of a kind, and shows them again', () {
      tool.network.startHttp(method: 'GET', url: 'https://a.com/users');
      tool.network.startHttp(method: 'GET', url: 'https://a.com/users');
      final other = tool.network.startHttp(
        method: 'GET',
        url: 'https://a.com/items',
      );
      tool.network.hide(tool.network.logs[0].key);
      expect(tool.network.visibleLogs, [other]);
      tool.network.unhide(tool.network.logs[0].key);
      expect(tool.network.visibleLogs.length, 3);
    });

    test('applies the tool sanitizer as it is when an entry is logged', () {
      tool.sanitizer = const PocketLogSanitizer(redact: true);
      final entry = tool.network.startHttp(
        method: 'GET',
        url: 'https://a.com/me?token=secret',
        headers: {'Authorization': 'Bearer abc'},
      );
      expect(entry.url, isNot(contains('secret')));
      expect(entry.requestHeaders!['Authorization'], '[REDACTED]');
    });

    test('names the screen on top as the page of each entry', () {
      tool = PocketLog(routeLabel: (route) => 'Label(${route.settings.name})');
      tool.navigatorObserver.didPush(_route('home'), null);
      final entry = tool.network.logEvent(source: 'FCM', event: 'message');
      expect(entry.pageName, 'Label(home)');
    });

    test('exports a request as cURL and Markdown', () {
      final entry = tool.network.startHttp(
        method: 'POST',
        url: "https://a.com/it's",
        headers: {'Accept': 'application/json'},
        payload: {'a': 1},
      )..complete(statusCode: 201, data: {'id': 1});
      final curl = entry.toCurl();
      expect(curl, startsWith("curl -X POST 'https://a.com/it'\\''s'"));
      expect(curl, contains("-H 'Accept: application/json'"));
      expect(curl, contains('--data'));
      expect(entry.toMarkdown(), contains('→ 201'));
    });

    test('matches search on url, method and status', () {
      final entry = tool.network.startHttp(
        method: 'DELETE',
        url: 'https://a.com/users/1',
      )..complete(statusCode: 500);
      expect(entry.matches('users'), isTrue);
      expect(entry.matches('delete'), isTrue);
      expect(entry.matches('500'), isTrue);
      expect(entry.matches('orders'), isFalse);
      expect(entry.hasError, isTrue);
    });
  });

  group('PocketLogDioInterceptor', () {
    late PocketLog tool;
    late Dio dio;

    setUp(() {
      tool = PocketLog();
      dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = _FakeAdapter()
        ..interceptors.add(tool.dioInterceptor());
    });

    test('logs a successful request with its response', () async {
      await dio.get<dynamic>('/users', queryParameters: {'page': 2});
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.method, 'GET');
      expect(entry.url, 'https://api.example.com/users?page=2');
      expect(entry.baseUrl, 'https://api.example.com');
      expect(entry.statusCode, 200);
      expect(entry.response, {'path': '/users'});
      expect(entry.hasError, isFalse);
    });

    test('logs a failed request with its status and body', () async {
      await expectLater(
          dio.get<dynamic>('/fail'), throwsA(isA<DioException>()));
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.statusCode, 404);
      expect(entry.error, contains('badResponse'));
      expect(entry.response, {'path': '/fail'});
      expect(entry.hasError, isTrue);
    });

    test('keeps concurrent requests apart', () async {
      await Future.wait([
        dio.get<dynamic>('/slow/30'),
        dio.get<dynamic>('/slow/1'),
      ]);
      final entries = tool.network.logs.items.cast<HttpLogEntry>();
      expect(entries.length, 2);
      for (final entry in entries) {
        expect(entry.response, {'path': Uri.parse(entry.url).path});
      }
    });

    test('previews multipart bodies by field and file name', () async {
      await dio.post<dynamic>(
        '/upload',
        data: FormData.fromMap({
          'name': 'avatar',
          'file': MultipartFile.fromBytes([1, 2, 3], filename: 'a.png'),
        }),
      );
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.payload['name'], 'avatar');
      expect(entry.payload['file'], contains('a.png'));
    });

    test('a failure to log never breaks the request', () async {
      tool.sanitizer = _ThrowingSanitizer();
      final response = await dio.get<dynamic>('/users');
      expect(response.statusCode, 200);
      await expectLater(
        dio.get<dynamic>('/fail'),
        throwsA(
          isA<DioException>()
              .having((e) => e.response?.statusCode, 'status', 404),
        ),
      );
    });

    test('falls back to PocketLog.instance without a logger', () async {
      final shared = PocketLog.instance;
      addTearDown(() => PocketLog.instance = shared);
      PocketLog.instance = PocketLog();
      final plain = Dio()
        ..httpClientAdapter = _FakeAdapter()
        ..interceptors.add(PocketLogDioInterceptor());
      await plain.get<dynamic>('https://x.com/ping');
      expect(PocketLog.instance.network.logs.length, 1);
    });
  });
}

Route<void> _route(String name) => _TestRoute(name);

class _TestRoute extends Route<void> {
  _TestRoute(String name) : super(settings: RouteSettings(name: name));
}

class _ThrowingSanitizer extends PocketLogSanitizer {
  @override
  dynamic snapshot(dynamic value) => throw StateError('sanitizer bug');

  @override
  String uri(String value) => throw StateError('sanitizer bug');
}
