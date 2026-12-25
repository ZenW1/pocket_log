import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/src/core/json.dart';
import 'package:pocket_log/src/ui/pages/network_detail_page.dart';

Finder _rich(Pattern text) => find.textContaining(text, findRichText: true);

Future<void> _openConsole(WidgetTester t, PocketLog tool) async {
  await t.pumpWidget(MaterialApp(
    builder: (_, child) => PocketLogOverlay(
      tool: tool,
      style:
          const PocketLogStyle(presentation: PocketLogPresentation.fullScreen),
      child: child!,
    ),
    home: const Scaffold(),
  ));
  tool.open(feature: PocketLogFeature.console);
  await t.pumpAndSettle();
}

Future<void> _search(WidgetTester t, String query) async {
  await t.tap(find.byTooltip('Search'));
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField), query);
  await t.testTextInput.receiveAction(TextInputAction.search);
  await t.pumpAndSettle();
}

class _MasksCards extends PocketLogSanitizer {
  const _MasksCards();
  @override
  String text(String value) =>
      super.text(value).replaceAll(RegExp(r'\d{16}'), '****');
}

void main() {
  group('redaction hides all it used to', () {
    const on = PocketLogSanitizer(redact: true);
    for (final text in [
      'Bearer SECRET',
      'Bearer "SECRET"',
      r'Bearer \"SECRET\"',
      "Authorization: Bearer 'SECRET'",
      'Bearer a,SECRET',
      'Basic a;SECRET next',
      r'password="abc SECRET\"',
      r"password='abc SECRET\'",
      r'{\"token\":\"SECRET\"}',
      r'{\"token\":\"a\\\"SECRET\",\"n\":1}',
    ]) {
      test(text, () => expect(on.text(text), isNot(contains('SECRET'))));
    }

    test('and leaves the text around a bearer token', () {
      expect(on.text('{"h":"Bearer abc","n":1}'), '{"h":"[REDACTED]","n":1}');
      expect(jsonDecode(on.text(jsonEncode({'raw': '{"token":"abc","n":1}'}))),
          {'raw': '{"token":"[REDACTED]","n":1}'});
    });
  });

  group('JSON in console lines', () {
    String shown(String text) => splitJson(text)
        .map((part) => part.json == null ? part.text : copyableJson(part.json))
        .join('|');

    test('keeps numbers, duplicate keys and escapes as written', () {
      expect(
          shown(r'{"id":12345678901234567890,"p":1.10,"a":1,"a":"\u00e9 {,"}'),
          '{\n  "id": 12345678901234567890,\n  "p": 1.10,\n  "a": 1,\n'
          r'  "a": "\u00e9 {,"'
          '\n}');
    });

    test('indents like prettyJson', () {
      final value = {
        'a': <Object>[],
        'b': <String, Object>{},
        'c': [
          1,
          [true, null],
          {'d': 'x: [y], {z}'}
        ],
      };
      expect(copyableJson(splitJson(' ${jsonEncode(value)}').single.json),
          prettyJson(value));
      expect(copyableJson(splitJson(prettyJson(value)).single.json),
          prettyJson(value));
    });

    test('finds JSON after many prefixes, and every JSON in the line', () {
      final parts =
          splitJson('[a] [b] [c] [d] [e] [f] {"id":1} then {"id":2} end');
      expect(parts.map((p) => p.text),
          ['[a] [b] [c] [d] [e] [f] ', ' then ', ' end']);
      expect(parts.map((p) => p.json?.source), ['{"id":1}', '{"id":2}', null]);
    });

    test('is quick on hostile input', () {
      final watch = Stopwatch()..start();
      splitJson('[' * 50000);
      splitJson('[a]' * 16000);
      for (final part in splitJson('${'[' * 20000}${']' * 20000}')) {
        jsonLines(part.json);
      }
      expect(watch.elapsedMilliseconds, lessThan(2000));
    });

    test('JSON nested absurdly deep is logged without throwing', () {
      final deep = '${'[' * 20000}${']' * 20000}';
      expect(const PocketLogSanitizer().snapshot(deep), isNotNull);
      expect(splitJson(deep).single.json, isNull);
    });

    testWidgets('an error that is only JSON still looks like one', (t) async {
      final tool = PocketLog();
      tool.console.log('{"id":1}', isError: true);
      await _openConsole(t, tool);
      final line = t.widget<SelectableText>(find.byType(SelectableText).first);
      final time = line.textSpan!.children!.first as TextSpan;
      expect(time.style!.color, Colors.redAccent);
    });

    testWidgets('can be searched as it looks', (t) async {
      final tool = PocketLog();
      tool.console
        ..log('{"id":42}')
        ..log('other');
      await _openConsole(t, tool);
      await _search(t, '"id": 42');
      expect(find.text('1/1'), findsOneWidget);
    });

    test('a logged map goes through a custom text() too', () {
      final tool = PocketLog(sanitizer: const _MasksCards());
      tool.console.log({'n': 4111111111111111});
      expect(tool.console.entries.items.single.message, contains('****'));
    });
  });

  group('JsonView', () {
    testWidgets('scrolls when its height is limited', (t) async {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 200,
            child: JsonView(value: [for (var i = 0; i < 100; i++) 'item $i']),
          ),
        ),
      ));
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(_rich('item 99'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(t.getRect(_rich('item 99')).bottom, lessThanOrEqualTo(200));
    });

    testWidgets('does not take the scroll of the page around it', (t) async {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ListView(children: [
            JsonView(value: [for (var i = 0; i < 100; i++) 'item $i']),
          ]),
        ),
      ));
      await t.drag(_rich('item 9"'), const Offset(0, -300));
      await t.pump();
      final page = t.state<ScrollableState>(find.byType(Scrollable).first);
      expect(page.position.pixels, greaterThan(200));
    });

    testWidgets('shows a map changed in place', (t) async {
      final map = {'n': 1};
      late StateSetter rebuild;
      await t.pumpWidget(MaterialApp(
        home: Scaffold(body: StatefulBuilder(builder: (_, setState) {
          rebuild = setState;
          return JsonView(value: map);
        })),
      ));
      map['n'] = 2;
      rebuild(() {});
      await t.pump();
      expect(_rich('"n": 2'), findsOneWidget);
    });
  });

  testWidgets('the detail page never copies only part as "Select all"',
      (t) async {
    final tool = PocketLog();
    final entry = tool.network.startHttp(method: 'GET', url: 'https://a.dev/x')
      ..complete(statusCode: 200, data: [for (var i = 0; i < 500; i++) i]);
    final copied = <String>[];
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    await t.pumpWidget(MaterialApp(
        home: PocketLogScope(
            tool: tool,
            scrollController: null,
            child: PocketLogNetworkDetailPage(entry: entry))));
    await t.pumpAndSettle();
    await t.longPressAt(
        t.getTopLeft(_rich('https://a.dev/x')) + const Offset(20, 8));
    await t.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Select all'), findsNothing);
    await t.sendKeyDownEvent(LogicalKeyboardKey.control);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.sendKeyEvent(LogicalKeyboardKey.keyC);
    await t.sendKeyUpEvent(LogicalKeyboardKey.control);
    await t.pumpAndSettle();
    expect(copied.join(), isNot(contains('Request Info')));
    expect(copied.join(), isNot(contains('[')));
  });
}
