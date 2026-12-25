import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/src/ui/pages/network_detail_page.dart';
import 'package:pocket_log/src/ui/widgets/network_log_tile.dart';

import 'long_strings.dart';

class _Server implements HttpClientAdapter {
  int calls = 0;
  @override
  Future<ResponseBody> fetch(
      RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    calls++;
    return ResponseBody.fromString(jsonEncode({'n': calls}), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void _fill(PocketLog tool) {
  tool.network.startHttp(
      method: 'POST',
      url: 'https://api.example.com/graphql',
      baseUrl: 'https://api.example.com',
      payload: {
        'query': 'query GetAVeryLongOperationNameForTesting { a }'
      }).complete(statusCode: 200, data: {'ok': true});
  tool.network
      .startHttp(method: 'GET', url: 'https://api.example.com/x')
      .fail('boom', statusCode: 503);
  tool.network.startHttp(method: 'GET', url: 'https://api.example.com/pending');
  tool.network.logEvent(source: 'FCM', event: 'push', data: {'id': 1});
  tool.network.startHttp(
    method: 'OPTIONS',
    url: 'https://a-very-long-host-name.staging.internal.example.com/'
        '${'segment/' * 20}?filter=${'x' * 200}',
    headers: {'x-long': 'y' * 200},
    payload: {
      'deep': [
        {'nested': 'word ' * 60}
      ]
    },
  )
    ..simulation = 'fake 503 after a long delay of many seconds'
    ..fail('A long error ${'that goes on ' * 20}', statusCode: 503);
  tool.network.simulator.rules.add(const PocketLogSimulationRule(
      pattern: '/x', method: 'POST', statusCode: 503, body: 'down'));
  tool.console
    ..log('debug line', level: PocketLogLevel.debug, tag: 'net')
    ..log('info line', tag: 'auth')
    ..log('warn line', level: PocketLogLevel.warning)
    ..log('error line', isError: true)
    ..log(
        'Response: ${jsonEncode({
              'items': [
                for (var i = 0; i < 30; i++) {'id': i, 'name': 'name ' * 20}
              ]
            })}',
        tag: 'a-very-long-logger-name-from-some-package');
}

Widget _app(PocketLog tool,
        {PocketLogStrings strings = const PocketLogStrings(),
        TextDirection dir = TextDirection.ltr}) =>
    MaterialApp(
      builder: (context, child) => Directionality(
        textDirection: dir,
        child: PocketLogOverlay(
          tool: tool,
          strings: strings,
          style: const PocketLogStyle(
              presentation: PocketLogPresentation.fullScreen),
          child: child!,
        ),
      ),
      home: const Scaffold(body: Text('App home')),
    );

Future<List<String>> _visitAll(WidgetTester tester, PocketLog tool) async {
  final problems = <String>[];
  void collect(String where) {
    Object? e;
    while ((e = tester.takeException()) != null) {
      problems.add('$where: ${e.toString().split('\n').first}');
      debugPrint('QA-PROBLEM $where: $e');
    }
  }

  tool.open();
  await tester.pumpAndSettle();
  collect('home');
  for (final f in PocketLogFeature.values) {
    tool.open(feature: f);
    await tester.pumpAndSettle();
    collect(f.name);
    final list = find
        .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
        .first;
    if (f == PocketLogFeature.network) {
      for (final method in ['OPTIONS', 'GET']) {
        // Long translations make the tiles tall: scroll the entry into view.
        final entry = find.byWidgetPredicate((w) =>
            w is NetworkLogTile &&
            switch (w.entry) {
              HttpLogEntry(method: final m, :final url) =>
                m == method && !url.endsWith('/pending'),
              _ => false,
            });
        await tester.scrollUntilVisible(entry, 100, scrollable: list);
        await tester.ensureVisible(entry);
        await tester.pumpAndSettle();
        collect('network, scrolled');
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(find.byType(PocketLogNetworkDetailPage), findsOneWidget);
        collect('$method detail');
        for (var i = 0; i < 8; i++) {
          await tester.drag(
              find.byType(CustomScrollView).last, const Offset(0, -400));
          await tester.pump();
        }
        collect('$method detail, scrolled');
        tester.state<NavigatorState>(find.byType(Navigator).last).pop();
        await tester.pumpAndSettle();
      }
    }
    tool.close();
    await tester.pumpAndSettle();
  }
  return problems;
}

void main() {
  for (final (label, strings) in [
    ('English', const PocketLogStrings()),
    ('70-char', longStrings)
  ]) {
    for (final dir in TextDirection.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
            '320px wide, ${scale}x, $label translations, $dir: no overflow',
            (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final tool = PocketLog(enabled: true);
          _fill(tool);
          await tester.pumpWidget(_app(tool, strings: strings, dir: dir));
          final problems = await _visitAll(tester, tool);
          expect(problems, isEmpty);
        });
      }
    }
  }

  testWidgets('no default English left when every string is overridden',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tool = PocketLog(enabled: true);
    _fill(tool);
    await tester.pumpWidget(_app(tool, strings: longStrings));
    final english = RegExp(r'\b(the|Network|Console|Simulate|Search|Copy|'
        r'Clear|Error|Errors|Pending|requests?|Resend|Rules?|Offline|Delay|'
        r'Open debug tool|simulation)\b');
    final seen = <String>{};
    Future<void> scan(String where) async {
      for (final w in tester.widgetList<Text>(find.byType(Text))) {
        final t = w.data ?? w.textSpan?.toPlainText() ?? '';
        if (t.contains('Übersetzung')) continue;
        if (english.hasMatch(t)) seen.add('$where: "$t"');
      }
      final sem = tester.getSemantics(find.byType(MaterialApp));
      sem.visitChildren((_) => true);
    }

    tool.open();
    await tester.pumpAndSettle();
    await scan('home');
    for (final f in PocketLogFeature.values) {
      tool.open(feature: f);
      await tester.pumpAndSettle();
      await scan(f.name);
    }
    tool.close();
    await tester.pumpAndSettle();
    expect(seen, isEmpty, reason: seen.join('\n'));
  });

  testWidgets('simulation mark semantics label is translatable',
      (tester) async {
    final handle = tester.ensureSemantics();
    final tool = PocketLog(enabled: true);
    tool.network.simulator.offline.value = true;
    await tester.pumpWidget(_app(tool, strings: longStrings));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Network simulation on')), findsNothing,
        reason: 'hard-coded English Semantics label on the floating button');
    handle.dispose();
  });

  testWidgets('console: level changed from code while searching, then next',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tool = PocketLog(enabled: true);
    for (var i = 0; i < 6; i++) {
      tool.console.log('line $i', level: PocketLogLevel.debug);
    }
    tool.console.log('line error', isError: true);
    await tester.pumpWidget(_app(tool));
    tool.open(feature: PocketLogFeature.console);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'line');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('1/7'), findsOneWidget);
    tool.console.minLevel.value = PocketLogLevel.error;
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('Next match'));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    // The count must reflect what is visible (1 line), not the stale 7.
    expect(find.textContaining('/7'), findsNothing);
  });

  testWidgets('console level menu filters, and search respects the filter',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tool = PocketLog(enabled: true);
    _fill(tool);
    await tester.pumpWidget(_app(tool));
    tool.open(feature: PocketLogFeature.console);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Minimum level'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('warning and above').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('debug line', findRichText: true), findsNothing);
    expect(
        find.textContaining('warn line', findRichText: true), findsOneWidget);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'line');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
  });

  testWidgets('resend twice creates two new entries with unique ids',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tool = PocketLog(enabled: true);
    final server = _Server();
    final dio = Dio()..httpClientAdapter = server;
    dio.interceptors
        .add(PocketLogDioInterceptor(logger: tool.network, dio: dio));
    await tester.runAsync(
        () => dio.post<dynamic>('https://a.example.com/r', data: {'a': 1}));
    await tester.pumpWidget(_app(tool));
    tool.open(feature: PocketLogFeature.network);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('/r').last);
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Resend'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(server.calls, 3);
    final ids = [for (final e in tool.network.logs.items) e.id];
    expect(ids.toSet().length, 3);
    final last = tool.network.logs.items.last as HttpLogEntry;
    expect(last.payload, {'a': 1});
    expect(last.resend, isNotNull, reason: 'a resent entry can be resent');
  });
}
