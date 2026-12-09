import 'dart:typed_data';

import 'package:dio/dio.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_log/pocket_log.dart';

class _Server implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString('{"real":true}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _pumpPanel(WidgetTester tester, PocketLog tool) async {
  tester.view.physicalSize = const Size(800, 1600);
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
}

void main() {
  late PocketLog tool;

  setUp(() => tool = PocketLog());

  test('rules round-trip through JSON, every field', () {
    const rule = PocketLogSimulationRule(
      pattern: '/x',
      method: 'POST',
      delay: Duration(milliseconds: 1500),
      statusCode: 422,
      body: {
        'errors': ['bad']
      },
      offline: true,
      enabled: false,
    );
    final back = PocketLogSimulationRule.fromJson(rule.toJson());
    expect(back.toJson(), rule.toJson());
    expect(rule.copyWith(pattern: '/y', enabled: true).toJson(), {
      ...rule.toJson(),
      'pattern': '/y',
      'enabled': true,
    });
  });

  test('a custom body reaches Dio and http, JSON or text', () async {
    final server = _Server();
    final dio = Dio()..httpClientAdapter = server;
    dio.interceptors.add(tool.dioInterceptor());
    final client = tool.httpClient(
      inner: MockClient((_) async => http.Response('real', 200)),
    );
    tool.network.simulator.rules.addAll(const [
      PocketLogSimulationRule(
        pattern: '/json',
        statusCode: 200,
        body: {'items': <Object>[]},
      ),
      PocketLogSimulationRule(pattern: '/text', statusCode: 200, body: 'hi'),
    ]);

    final viaDio = await dio.get<dynamic>('https://a.example.com/json');
    expect(viaDio.data, {'items': <Object>[]});
    expect(server.calls, 0);

    final viaHttp = await client.get(Uri.parse('https://a.example.com/text'));
    expect(viaHttp.body, 'hi');
    expect(viaHttp.headers['content-type'], startsWith('text/plain'));
    expect((tool.network.logs.items.last as HttpLogEntry).response, 'hi');
  });

  test('saving rules is opt-in, and never saves offline or delay', () async {
    final store = PocketLogMemoryStore();
    tool.network.simulator
      ..offline.value = true
      ..delay.value = const Duration(seconds: 1)
      ..rules
          .add(const PocketLogSimulationRule(pattern: '/a', statusCode: 500));

    await tool.persistTo(store);
    tool.console.log('x');
    await tool.flushLogs();
    await tool.stopPersisting();
    final off = PocketLog();
    await off.persistTo(store);
    expect(off.network.simulator.rules.isEmpty, isTrue);
    await off.stopPersisting();

    await tool.persistTo(store, keepSimulation: true);
    tool.console.log('y');
    await tool.flushLogs();
    await tool.stopPersisting();
    final on = PocketLog();
    await on.persistTo(store, keepSimulation: true);
    final simulator = on.network.simulator;
    expect(simulator.rules.items.single.statusCode, 500);
    expect(simulator.offline.value, isFalse);
    expect(simulator.delay.value, Duration.zero);
    expect(simulator.active.value, isTrue);
    await on.stopPersisting();
  });

  test('changing a rule triggers a save when rules are kept', () async {
    final store = PocketLogMemoryStore();
    await tool.persistTo(store, keepSimulation: true);
    tool.network.simulator.rules
        .add(const PocketLogSimulationRule(pattern: '/b', statusCode: 404));
    await tool.flushLogs();
    expect(store.data, contains('"/b"'));
    await tool.stopPersisting();
  });

  test('restored rules do nothing while the tool is disabled', () async {
    final disabled = PocketLog(enabled: false);
    disabled.network.simulator.rules
        .add(const PocketLogSimulationRule(statusCode: 500));
    final server = _Server();
    final dio = Dio()..httpClientAdapter = server;
    dio.interceptors.add(disabled.dioInterceptor());
    final response = await dio.get<dynamic>('https://a.example.com/x');
    expect(response.data, {'real': true});
    expect(server.calls, 1);
  });

  testWidgets('the button shows a mark while simulating', (tester) async {
    await _pumpPanel(tester, tool);
    expect(find.byIcon(Icons.network_check_rounded), findsNothing);
    tool.network.simulator.offline.value = true;
    await tester.pump();
    expect(find.byIcon(Icons.network_check_rounded), findsOneWidget);
    tool.network.simulator.reset();
    await tester.pump();
    expect(find.byIcon(Icons.network_check_rounded), findsNothing);
  });

  testWidgets('the editor saves a JSON body, defaulting status to 200', (
    tester,
  ) async {
    await _pumpPanel(tester, tool);
    tool.open(feature: PocketLogFeature.simulate);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add rule'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '/cart');
    final bodyField =
        find.widgetWithText(TextField, 'Answer with body (optional)');
    await tester.enterText(bodyField, 'not json');
    await tester.pump();
    expect(find.text('Not valid JSON: sent as text'), findsOneWidget);
    await tester.enterText(bodyField, '{"items": []}');
    await tester.pump();
    expect(find.text('Not valid JSON: sent as text'), findsNothing);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    final rule = tool.network.simulator.rules.items.single;
    expect(rule.body, {'items': <Object>[]});
    expect(rule.statusCode, 200);
    expect(find.text('200 + body'), findsOneWidget);
  });
}
