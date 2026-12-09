import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';

class _Server implements HttpClientAdapter {
  _Server({this.failAfter});

  /// Calls after this many fail with a connection error.
  final int? failAfter;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (failAfter != null && calls > failAfter!) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'server went away',
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'n': calls}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _openDetail(
  WidgetTester tester,
  PocketLog tool,
  String text,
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
  tool.open(feature: PocketLogFeature.network);
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(text).first);
  await tester.pumpAndSettle();
}

void main() {
  late PocketLog tool;

  setUp(() => tool = PocketLog());

  Dio dioFor(_Server server, {bool resend = true}) {
    final dio = Dio()..httpClientAdapter = server;
    dio.interceptors.add(tool.dioInterceptor(dio: resend ? dio : null));
    return dio;
  }

  testWidgets('Resend sends again, adds an entry and says so', (tester) async {
    final server = _Server();
    await tester.runAsync(
      () => dioFor(server).get<dynamic>('https://api.example.com/orders'),
    );
    await _openDetail(tester, tool, '/orders');

    expect(find.byTooltip('Resend'), findsOneWidget);
    await tester.tap(find.byTooltip('Resend'));
    await tester.runAsync(() => Future<void>.delayed(
          const Duration(milliseconds: 50),
        ));
    await tester.pumpAndSettle();

    expect(server.calls, 2);
    expect(tool.network.logs.length, 2);
    expect(find.textContaining('Sent again'), findsOneWidget);
  });

  testWidgets('a failing resend stays inside the log', (tester) async {
    final server = _Server(failAfter: 1);
    await tester.runAsync(
      () => dioFor(server).get<dynamic>('https://api.example.com/orders'),
    );
    await _openDetail(tester, tool, '/orders');

    await tester.tap(find.byTooltip('Resend'));
    await tester.runAsync(() => Future<void>.delayed(
          const Duration(milliseconds: 50),
        ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final second = tool.network.logs.items.last;
    expect(second.error, contains('server went away'));
  });

  testWidgets('no Resend without the dio', (tester) async {
    await tester.runAsync(
      () => dioFor(_Server(), resend: false)
          .get<dynamic>('https://api.example.com/orders'),
    );
    await _openDetail(tester, tool, '/orders');
    expect(find.byTooltip('Resend'), findsNothing);
  });

  testWidgets('no Resend on events', (tester) async {
    tool.network.logEvent(source: 'FCM', event: 'shipped');
    await _openDetail(tester, tool, 'shipped');
    expect(find.byTooltip('Resend'), findsNothing);
  });

  testWidgets('no Resend on an entry from the previous session', (
    tester,
  ) async {
    final restored = NetworkLogEntry.fromJson({
      'type': 'http',
      'method': 'GET',
      'url': 'https://api.example.com/restored',
      'statusCode': 200,
    });
    tool.network.restoreEntries([restored]);
    await _openDetail(tester, tool, '/restored');
    expect(find.byTooltip('Resend'), findsNothing);
    expect(find.textContaining('previous session'), findsWidgets);
  });
}
