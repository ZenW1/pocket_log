import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_log/pocket_log.dart';

/// Answers `/fail` with a 404 and anything else with a JSON echo.
final _server = MockClient((request) async {
  final status = request.url.path == '/fail' ? 404 : 200;
  return http.Response(
    jsonEncode({'path': request.url.path, 'body': request.body}),
    status,
    headers: {'content-type': 'application/json'},
  );
});

class _DioServer implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      jsonEncode({'path': options.uri.path}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late PocketLog tool;

  setUp(() => tool = PocketLog());

  group('PocketLogHttpClient', () {
    test('logs a request and its response', () async {
      final client = tool.httpClient(inner: _server);
      final response = await client.post(
        Uri.parse('https://api.example.com/login'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'user': 'sam'}),
      );
      expect(jsonDecode(response.body)['path'], '/login');

      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.method, 'POST');
      expect(entry.url, 'https://api.example.com/login');
      expect(entry.baseUrl, 'https://api.example.com');
      expect(entry.payload, {'user': 'sam'});
      expect(entry.statusCode, 200);
      expect(entry.response, containsPair('path', '/login'));
    });

    test('a 404 is logged as an error but still returned', () async {
      final response = await tool
          .httpClient(inner: _server)
          .get(Uri.parse('https://api.example.com/fail'));
      expect(response.statusCode, 404);
      expect(tool.network.logs.items.single.hasError, isTrue);
    });

    test('a thrown error is logged and rethrown', () async {
      final client = tool.httpClient(
        inner: MockClient((_) => throw http.ClientException('no route')),
      );
      await expectLater(
        client.get(Uri.parse('https://api.example.com/x')),
        throwsA(isA<http.ClientException>()),
      );
      expect(tool.network.logs.items.single.error, contains('no route'));
    });

    test('a body past maxLoggedBytes is passed on whole, logged as size',
        () async {
      final big = 'x' * 5000;
      final client = PocketLogHttpClient(
        inner: MockClient((_) async => http.Response(big, 200)),
        logger: tool.network,
        maxLoggedBytes: 1000,
      );
      final response = await client.get(Uri.parse('https://a.example.com/'));
      expect(response.body.length, 5000);
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.response, '<5000 bytes, not logged>');
    });

    test('multipart fields and files are previewed', () async {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://a.example.com/upload'),
      )
        ..fields['name'] = 'avatar'
        ..files.add(
            http.MultipartFile.fromBytes('file', [1, 2, 3], filename: 'a.png'));
      await tool.httpClient(inner: _server).send(request);
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.payload, {'name': 'avatar', 'file': '<file a.png 3B>'});
      expect(entry.resend, isNull);
    });

    test('resend sends the same request again as a new entry', () async {
      await tool.httpClient(inner: _server).put(
            Uri.parse('https://a.example.com/item'),
            body: 'hello',
          );
      final first = tool.network.logs.items.single as HttpLogEntry;
      await first.resend!();
      final second = tool.network.logs.items.last as HttpLogEntry;
      expect(tool.network.logs.length, 2);
      expect(second.method, 'PUT');
      expect(second.payload, 'hello');
      expect(second.statusCode, 200);
    });

    test('while disabled, passes through and logs nothing', () async {
      tool.enabled = false;
      final response = await tool
          .httpClient(inner: _server)
          .get(Uri.parse('https://a.example.com/'));
      expect(response.statusCode, 200);
      expect(tool.network.logs.length, 0);
    });
  });

  group('Dio resend', () {
    test('needs the dio, then repeats the request', () async {
      final server = _DioServer();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = server;
      dio.interceptors.add(tool.dioInterceptor(dio: dio));

      await dio.post<dynamic>('/orders', data: {'id': 1});
      final first = tool.network.logs.items.single as HttpLogEntry;
      await first.resend!();

      expect(server.calls, 2);
      final second = tool.network.logs.items.last as HttpLogEntry;
      expect(second, isNot(same(first)));
      expect(second.payload, {'id': 1});
      expect(second.statusCode, 200);
    });

    test('without the dio there is no resend', () async {
      final dio = Dio()..httpClientAdapter = _DioServer();
      dio.interceptors.add(tool.dioInterceptor());
      await dio.get<dynamic>('https://api.example.com/x');
      expect((tool.network.logs.items.single as HttpLogEntry).resend, isNull);
    });
  });

  group('PocketLogSimulator', () {
    test('matches nothing until something is on', () {
      final simulator = tool.network.simulator;
      expect(simulator.isActive, isFalse);
      expect(simulator.match('GET', Uri.parse('https://a/x')), isNull);
    });

    test('rules match by URL piece and method; delays add up', () {
      final simulator = tool.network.simulator
        ..delay.value = const Duration(milliseconds: 100)
        ..rules.add(const PocketLogSimulationRule(
          pattern: '/login',
          method: 'POST',
          statusCode: 500,
          delay: Duration(milliseconds: 50),
        ));
      final login = simulator.match('post', Uri.parse('https://a/login'))!;
      expect(login.statusCode, 500);
      expect(login.delay, const Duration(milliseconds: 150));
      expect(login.replacesRequest, isTrue);

      final other = simulator.match('GET', Uri.parse('https://a/login'))!;
      expect(other.statusCode, isNull);
      expect(other.delay, const Duration(milliseconds: 100));
    });

    test('a disabled rule is skipped; reset clears everything', () {
      final simulator = tool.network.simulator
        ..rules.add(const PocketLogSimulationRule(
          statusCode: 503,
          enabled: false,
        ));
      expect(simulator.isActive, isFalse);
      simulator
        ..offline.value = true
        ..reset();
      expect(simulator.isActive, isFalse);
      expect(simulator.rules.isEmpty, isTrue);
    });

    test('Dio: a fake status fails without reaching the server', () async {
      final server = _DioServer();
      final dio = Dio()..httpClientAdapter = server;
      dio.interceptors.add(tool.dioInterceptor());
      tool.network.simulator.rules
          .add(const PocketLogSimulationRule(pattern: '/pay', statusCode: 503));

      final error = await dio
          .get<dynamic>('https://api.example.com/pay')
          .then<Object?>((_) => null, onError: (Object e) => e);
      expect(error, isA<DioException>());
      expect((error! as DioException).response?.statusCode, 503);
      expect(server.calls, 0);

      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.statusCode, 503);
      expect(entry.simulation, 'fake 503');
    });

    test('Dio: a fake 2xx resolves with the fake body', () async {
      final dio = Dio()..httpClientAdapter = _DioServer();
      dio.interceptors.add(tool.dioInterceptor());
      tool.network.simulator.rules.add(const PocketLogSimulationRule(
        statusCode: 200,
        body: {'fake': true},
      ));
      final response = await dio.get<dynamic>('https://a.example.com/x');
      expect(response.data, {'fake': true});
    });

    test('Dio: offline fails with a connection error', () async {
      final dio = Dio()..httpClientAdapter = _DioServer();
      dio.interceptors.add(tool.dioInterceptor());
      tool.network.simulator.offline.value = true;
      final error = await dio
          .get<dynamic>('https://a.example.com/x')
          .then<Object?>((_) => null, onError: (Object e) => e);
      expect((error! as DioException).type, DioExceptionType.connectionError);
      expect(tool.network.logs.items.single.error, contains('offline'));
    });

    test('Dio: a delay holds the request back', () async {
      final dio = Dio()..httpClientAdapter = _DioServer();
      dio.interceptors.add(tool.dioInterceptor());
      tool.network.simulator.delay.value = const Duration(milliseconds: 200);
      final watch = Stopwatch()..start();
      await dio.get<dynamic>('https://a.example.com/x');
      expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(190));
    });

    test('http: offline and fake status', () async {
      final client = tool.httpClient(inner: _server);
      tool.network.simulator.offline.value = true;
      await expectLater(
        client.get(Uri.parse('https://a.example.com/x')),
        throwsA(isA<http.ClientException>()),
      );

      tool.network.simulator
        ..offline.value = false
        ..rules.add(const PocketLogSimulationRule(statusCode: 429));
      final response = await client.get(Uri.parse('https://a.example.com/x'));
      expect(response.statusCode, 429);
      expect(jsonDecode(response.body)['statusCode'], 429);
      expect(tool.network.logs.length, 2);
    });
  });

  testWidgets('the Simulate page adds a rule and toggles offline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => PocketLogOverlay(
          tool: tool,
          style: const PocketLogStyle(
            presentation: PocketLogPresentation.fullScreen,
          ),
          child: child!,
        ),
        home: const Scaffold(body: Text('App home')),
      ),
    );
    tool.open(feature: PocketLogFeature.simulate);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(SwitchListTile, 'Offline'));
    await tester.pumpAndSettle();
    expect(tool.network.simulator.offline.value, isTrue);

    await tester.tap(find.byTooltip('Add rule'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '/login');
    await tester.tap(find.widgetWithText(ActionChip, '500'));
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    final rule = tool.network.simulator.rules.items.single;
    expect(rule.pattern, '/login');
    expect(rule.statusCode, 500);
    expect(find.text('ANY  /login'), findsOneWidget);

    await tester.tap(find.byTooltip('Turn everything off'));
    await tester.pumpAndSettle();
    expect(tool.network.simulator.isActive, isFalse);
  });
}
