import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/src/core/json.dart';
import 'package:pocket_log/src/ui/pages/json_page.dart';
import 'package:pocket_log/src/ui/pages/network_detail_page.dart';
import 'package:pocket_log/src/ui/widgets/network_log_tile.dart';

import 'qa/long_strings.dart';

const _base = 'https://api-gateway.staging.internal.example-company.com';
const _url = '$_base/v2/organisations/7f3c1a52-90be-4d1e-a0c4-5b1f0f7f2f11/'
    'warehouses/phnom-penh-central/inventory/adjustments/pending-approval'
    '?page=1&sort=createdAt%3Adesc&filter=LAST-PART-OF-URL';
const _event = 'inventory.adjustment.approval.requested.by.regional.manager';
const _source = 'firebase-cloud-messaging-background-isolate';

void _size(WidgetTester t, Size size, {double scale = 1}) {
  t.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Widget _app(Widget home, {TextDirection dir = TextDirection.ltr}) =>
    MaterialApp(
      builder: (_, child) => Directionality(textDirection: dir, child: child!),
      home: home,
    );

/// [child] in a card with 12px padding at the top left of a page.
Widget _card(Widget child, {TextDirection dir = TextDirection.ltr}) => _app(
      Scaffold(
        body: SingleChildScrollView(
          child: Padding(padding: const EdgeInsets.all(12), child: child),
        ),
      ),
      dir: dir,
    );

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

Finder _rich(String text) => find.text(text, findRichText: true);
Finder _richWith(Pattern text) => find.textContaining(text, findRichText: true);

RenderParagraph _paragraph(WidgetTester t, Finder finder) =>
    t.renderObject<RenderParagraph>(finder);

/// Records what is copied while the test runs.
List<String> _clipboard(WidgetTester t) {
  final copied = <String>[];
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(() => t.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));
  return copied;
}

Finder get _scrollView => find
    .byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
    .first;

Future<void> _flingToEnd(WidgetTester t) async {
  final position = t.state<ScrollableState>(_scrollView).position;
  for (var i = 0; i < 400 && position.extentAfter > 0; i++) {
    await t.drag(_scrollView, const Offset(0, -500));
    await t.pump();
  }
  await t.pumpAndSettle();
}

HttpLogEntry _get([String url = _url]) => PocketLog(enabled: true)
    .network
    .startHttp(method: 'GET', url: url, baseUrl: _base);

HttpLogEntry _big() => _get('https://a.dev/big')
  ..complete(
    statusCode: 200,
    data: jsonEncode({
      'rows': [
        for (var i = 0; i < 900; i++)
          {'id': i, 'name': 'Row number $i', 'note': 'some text here $i'},
      ],
    }),
  );

void main() {
  group('splitJson', () {
    test('finds objects and structured lists', () {
      final found = splitJson('[api] Response: {"a": "}"} done');
      expect(found.map((p) => p.text), ['[api] Response: ', ' done']);
      expect(found.first.json!.source, '{"a": "}"}');
      for (final source in ['[{"a": 1}]', '{"a": 1}', r'{"a": "\"}"}']) {
        expect(splitJson('[1, 2] $source').single.json!.source, source);
      }
    });

    test('leaves everything else alone', () {
      for (final text in [
        'hello',
        '[api] hello',
        'list [1, 2]',
        '{}',
        '{id: 42}',
        '{"a": 1',
        '{"a": ]}',
      ]) {
        expect(splitJson(text).single, (text: text, json: null));
      }
    });
  });

  group('JsonView', () {
    testWidgets('a wrapped line keeps its indentation', (t) async {
      _size(t, const Size(360, 640));
      await t.pumpWidget(_card(JsonView(value: {
        'a': {'note': 'word ' * 40},
      })));
      final note = _richWith('"note"');
      expect(t.getSize(note).height, greaterThan(30));
      expect(t.getTopLeft(note).dx, 12 + 2 * 12);
      expect(t.getSize(_rich('{')).height, lessThan(20));
    });

    testWidgets('deep nesting indents by at most 96px', (t) async {
      _size(t, const Size(360, 640));
      Object value = 'leaf';
      for (var i = 0; i < 20; i++) {
        value = {'k$i': value};
      }
      await t.pumpWidget(_card(JsonView(value: value)));
      expect(t.getTopLeft(_richWith('leaf')).dx, moreOrLessEquals(12.0 + 96));
      expect(t.getTopLeft(_richWith('"k18"')).dx,
          greaterThan(t.getTopLeft(_richWith('"k19"')).dx));
    });

    testWidgets('stays left to right in an RTL app', (t) async {
      await t.pumpWidget(_card(
        const JsonView(value: {
          'a': {'b': 1},
        }),
        dir: TextDirection.rtl,
      ));
      expect(t.getTopLeft(_richWith('"b"')).dx,
          greaterThan(t.getTopLeft(_richWith('"a"')).dx));
    });

    testWidgets('a long value opens in full on its own page', (t) async {
      final copied = _clipboard(t);
      final value = [for (var i = 0; i < 1000; i++) 'item $i'];
      await t.pumpWidget(_card(JsonView(value: value)));
      expect(_richWith('"item 298"'), findsOneWidget);
      expect(_richWith('"item 299"'), findsNothing);
      final more = find.text('702 more lines');
      expect(
          t
              .getSize(find.ancestor(of: more, matching: find.byType(InkWell)))
              .height,
          greaterThanOrEqualTo(44));
      await t.ensureVisible(more);
      await t.tap(more);
      await t.pumpAndSettle();
      expect(find.byType(JsonPage), findsOneWidget);
      await _flingToEnd(t);
      expect(_richWith('"item 999"').hitTestable(), findsOneWidget);

      await t.tap(find.byTooltip('Copy'));
      await t.pumpAndSettle();
      expect(copied.single, prettyJson(value));
      expect(find.text('Copied JSON'), findsOneWidget);
    });

    testWidgets('maxLines and title are the caller\'s', (t) async {
      await t.pumpWidget(_card(
          const JsonView(value: [1, 2, 3], maxLines: 4, title: 'Numbers')));
      await t.tap(find.text('1 more line'));
      await t.pumpAndSettle();
      expect(find.text('Numbers'), findsOneWidget);
      expect(_rich('3'), findsOneWidget);
    });

    testWidgets('plain text stays one paragraph', (t) async {
      await t.pumpWidget(_card(const JsonView(value: 'one\n  two\nthree')));
      expect(_rich('one\n  two\nthree'), findsOneWidget);
    });

    testWidgets('shows a new value', (t) async {
      await t.pumpWidget(_card(const JsonView(value: {'a': 1})));
      await t.pumpWidget(_card(const JsonView(value: {'b': 1})));
      expect(_rich('"b": 1'), findsOneWidget);
      expect(_rich('"a": 1'), findsNothing);
    });

    testWidgets('works inside a dialog', (t) async {
      await t.pumpWidget(_app(const AlertDialog(
          content: SingleChildScrollView(child: JsonView(value: {'a': 1})))));
      expect(t.takeException(), isNull);
      expect(_rich('"a": 1'), findsOneWidget);
    });

    testWidgets('uses the selection area around it, or its own', (t) async {
      await t.pumpWidget(_card(const JsonView(value: {'a': 1})));
      Finder areas() => find.ancestor(
          of: _rich('"a": 1'), matching: find.byType(SelectionArea));
      expect(areas(), findsOneWidget);
      await t.pumpWidget(
          _card(const SelectionArea(child: JsonView(value: {'a': 1}))));
      expect(areas(), findsOneWidget);
    });

    for (final dragUp in [false, true]) {
      testWidgets(
          'a selection over several rows copies formatted JSON, '
          'dragged ${dragUp ? 'up' : 'down'}', (t) async {
        String? selected;
        await t.pumpWidget(_card(SelectionArea(
          onSelectionChanged: (content) => selected = content?.plainText,
          child: const JsonView(value: {
            'first': {'second': 1},
            'third': 2,
          }),
        )));
        await t.pumpAndSettle();
        final top = t.getTopLeft(_richWith('"first"')) + const Offset(2, 8);
        final bottom =
            t.getBottomRight(_richWith('"third"')) - const Offset(1, 8);
        final gesture = await t.startGesture(dragUp ? bottom : top);
        await t.pump(const Duration(milliseconds: 600));
        await gesture.moveTo(Offset(100, (top.dy + bottom.dy) / 2));
        await t.pump();
        await gesture.moveTo(dragUp ? top : bottom);
        await t.pump();
        await gesture.up();
        await t.pumpAndSettle();
        expect(
          selected,
          startsWith('"first": {\n    "second": 1\n  },\n  "third'),
        );
      });
    }

    testWidgets('a selection to the end of a row adds no line break',
        (t) async {
      String? selected;
      await t.pumpWidget(_card(SelectionArea(
        onSelectionChanged: (content) => selected = content?.plainText,
        child: const JsonView(value: {'a': 1, 'b': 2}),
      )));
      await t.pumpAndSettle();
      final row = t.getRect(_rich('"a": 1,'));
      final gesture = await t.startGesture(row.centerLeft + const Offset(2, 0));
      await t.pump(const Duration(milliseconds: 600));
      await gesture.moveTo(row.centerRight - const Offset(20, 0));
      await t.pump();
      await gesture.moveTo(row.centerRight + const Offset(20, 0));
      await t.pump();
      await gesture.up();
      await t.pumpAndSettle();
      expect(selected, '"a": 1,');
    });

    testWidgets('select all copies exactly the formatted JSON', (t) async {
      String? selected;
      const value = {
        'a': [
          1,
          {'b': null}
        ],
      };
      await t.pumpWidget(_card(SelectionArea(
        onSelectionChanged: (content) => selected = content?.plainText,
        child: const JsonView(value: value),
      )));
      await t.pumpAndSettle();
      t
          .state<SelectionAreaState>(find.byType(SelectionArea))
          .selectableRegion
          .selectAll(SelectionChangedCause.toolbar);
      await t.pumpAndSettle();
      expect(selected!.trimRight(), prettyJson(value));
    });
  });

  group('detail header', () {
    testWidgets('shows the whole URL, page and simulation', (t) async {
      _size(t, const Size(360, 1200));
      final entry = _get()..simulation = 'fake 503';
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      final url = _paragraph(t, _rich('[GET] $_url'));
      expect(url.didExceedMaxLines, isFalse);
      expect(url.maxLines, isNull);
      expect(find.byType(NetworkLogTile), findsNothing);
      expect(_rich('Simulated: fake 503'), findsOneWidget);
      expect(_rich(_base), findsOneWidget);
      entry.complete(statusCode: 204);
      await t.pumpAndSettle();
      expect(_rich('Status: 204'), findsOneWidget);
    });

    testWidgets('shows the whole event name and source', (t) async {
      _size(t, const Size(320, 1200), scale: 2);
      final entry = PocketLog(enabled: true)
          .network
          .logEvent(source: _source, event: _event, data: {'id': 1});
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      final event = _rich('Event: $_event  ($_source)');
      expect(event, findsOneWidget);
      expect(_paragraph(t, event).didExceedMaxLines, isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('names a GraphQL operation above its URL', (t) async {
      final entry = PocketLog(enabled: true).network.startHttp(
          method: 'POST',
          url: 'https://a.dev/graphql',
          payload: {'query': 'query GetUser { a }'});
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      expect(t.getTopLeft(_richWith(entry.graphQL!.label).first).dy,
          lessThan(t.getTopLeft(_rich('[POST] https://a.dev/graphql')).dy));
    });

    testWidgets('a URL reads left to right in RTL, on the start side',
        (t) async {
      final entry = _get('/users');
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry),
          dir: TextDirection.rtl));
      final url = _paragraph(t, _rich('[GET] /users'));
      expect(url.textDirection, TextDirection.ltr);
      expect(url.textAlign, TextAlign.right);
    });
  });

  group('detail sections', () {
    testWidgets('a big body is formatted, lazily, to its last row', (t) async {
      final entry = _big();
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      expect(_rich('"id": 0,'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) =>
            w is RichText &&
            w.text.toPlainText().startsWith(RegExp('"(id|name|note)":'))),
        findsAtLeastNWidgets(5),
      );
      expect(t.widgetList(find.byType(RichText)).length, lessThan(200));
      await _flingToEnd(t);
      expect(_rich('"id": 899,').hitTestable(), findsOneWidget);
    });

    testWidgets('each section copies its own content', (t) async {
      final copied = _clipboard(t);
      final entry = _big();
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      expect(find.byTooltip('Copy'), findsOneWidget);
      await t.tap(find.byTooltip('Copy: Response body'));
      await t.pumpAndSettle();
      expect(copied.single, prettyJson(entry.response));
      expect(find.text('Copied Response body'), findsOneWidget);
    });

    testWidgets('the error shows once, in full, and copies as text', (t) async {
      _size(t, const Size(360, 1200));
      final copied = _clipboard(t);
      final error = '${'A long failure message. ' * 20}END-OF-ERROR\nline 2';
      final entry = _get()..fail(error, statusCode: 503);
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      expect(_richWith('END-OF-ERROR'), findsOneWidget);
      await t.tap(find.byTooltip('Copy: Error'));
      await t.pumpAndSettle();
      expect(copied.single, error);
    });

    testWidgets('the call site comes before the bodies', (t) async {
      _size(t, const Size(360, 1200));
      final entry = HttpLogEntry(
        id: 1,
        sanitizer: const PocketLogSanitizer(redact: false),
        method: 'GET',
        url: 'https://a.dev/x',
        callSite: 'main.dart:12',
      )..complete(statusCode: 200, data: {'a': 1});
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      expect(t.getTopLeft(find.text('Call site')).dy,
          lessThan(t.getTopLeft(find.text('Response body')).dy));
      expect(_rich('main.dart:12'), findsNothing);
      await t.tap(find.text('Call site'));
      await t.pumpAndSettle();
      expect(_rich('main.dart:12'), findsOneWidget);
    });

    testWidgets('an answer keeps the opened section open', (t) async {
      _size(t, const Size(360, 1200));
      final entry = PocketLog(enabled: true).network.startHttp(
          method: 'GET', url: 'https://a.dev/x', headers: {'X-Trace': 'abc'});
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      expect(find.byTooltip('Copy: Response body'), findsNothing);
      expect(_richWith('X-Trace'), findsNothing);
      await t.tap(find.text('Request headers'));
      await t.pumpAndSettle();
      expect(_richWith('X-Trace'), findsOneWidget);
      entry.fail('boom', statusCode: 500, data: {'a': 1});
      await t.pumpAndSettle();
      expect(_richWith('X-Trace'), findsOneWidget);
      expect(_rich('boom'), findsOneWidget);
      expect(find.byTooltip('Copy: Response body'), findsOneWidget);
    });

    testWidgets('one selection area covers every JSON row', (t) async {
      _size(t, const Size(360, 1200));
      final entry = _get()..complete(statusCode: 200, data: {'a': 1});
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      expect(find.byType(SelectionArea), findsOneWidget);
      expect(
          find.ancestor(
              of: _rich('"a": 1'), matching: find.byType(SelectionArea)),
          findsOneWidget);
    });

    testWidgets('an empty body is one word beside its heading', (t) async {
      _size(t, const Size(360, 1200));
      final entry = _get()
        ..complete(statusCode: 200, headers: {}, data: {'meta': null});
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      // Request headers, request body and response headers.
      expect(find.text('Empty'), findsNWidgets(3));
      expect(
          t.getCenter(find.text('Empty').at(1)).dy,
          moreOrLessEquals(t.getCenter(find.text('Request body')).dy,
              epsilon: 2));
      expect(_rich('null'), findsNothing);
      expect(_rich('"meta": null'), findsOneWidget);
      expect(find.byTooltip('Copy: Request body'), findsNothing);
    });

    testWidgets('an empty object is data, an empty string is not', (t) async {
      _size(t, const Size(360, 1200));
      final entry = PocketLog(enabled: true)
          .network
          .startHttp(method: 'POST', url: _url, payload: <String, Object>{})
        ..complete(statusCode: 200, headers: {'a': 'b'}, data: '');
      await t.pumpWidget(_app(PocketLogNetworkDetailPage(entry: entry)));
      expect(_rich('{}'), findsOneWidget);
      expect(find.byTooltip('Copy: Request body'), findsOneWidget);
      expect(find.byTooltip('Copy: Response body'), findsNothing);
    });

    for (final strings in [const PocketLogStrings(), longStrings]) {
      for (final dir in TextDirection.values) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('320px, ${strings.copy.length}-char Copy, $dir, $scale x',
              (t) async {
            _size(t, const Size(320, 640), scale: scale);
            final tool = PocketLog(enabled: true);
            final entry = tool.network.startHttp(
                method: 'OPTIONS',
                url: _url,
                headers: {'X-Trace': 'a' * 90},
                payload: {'note': 'x' * 300})
              ..fail('Failure ' * 40, statusCode: 503, data: {
                'deep': {'url': _url * 3}
              });
            tool.network.logEvent(source: _source, event: _event);
            await t.pumpWidget(MaterialApp(
              builder: (_, child) => Directionality(
                textDirection: dir,
                child: PocketLogOverlay(
                  tool: tool,
                  strings: strings,
                  style: const PocketLogStyle(
                      presentation: PocketLogPresentation.fullScreen),
                  child: child!,
                ),
              ),
              home: const Scaffold(),
            ));
            tool.open();
            await t.pumpAndSettle();
            // Home and the list are not under test here.
            while (t.takeException() != null) {}
            for (final page in <Widget>[
              for (final e in [entry, tool.network.logs.items.first])
                PocketLogNetworkDetailPage(entry: e),
              JsonPage(value: entry.response, title: strings.responseBody),
            ]) {
              tool.panelNavigatorKey.currentState!
                  .push(MaterialPageRoute<void>(builder: (_) => page));
              await t.pumpAndSettle();
              await _flingToEnd(t);
              expect(t.takeException(), isNull);
            }
          });
        }
      }
    }
  });

  group('console', () {
    testWidgets('JSON in a line shows formatted below its text', (t) async {
      final tool = PocketLog(enabled: true);
      tool.console.log(
          'Response: ${jsonEncode({
                'user': {'id': 42, 'name': 'Sam'},
                'ok': true,
              })}\n#0 main',
          tag: 'api');
      await _openConsole(t, tool);
      expect(t.getTopLeft(_rich('"id": 42,')).dy,
          greaterThan(t.getTopLeft(_richWith('Response:')).dy));
      expect(_richWith(RegExp(r'\[api\] Response:$')), findsOneWidget);
      expect(_rich('#0 main'), findsOneWidget);
    });

    testWidgets('lines without structure stay one text', (t) async {
      final tool = PocketLog(enabled: true);
      tool.console
        ..log('[api] hello')
        ..log('list [1, 2]');
      await _openConsole(t, tool);
      expect(_richWith('[api] hello'), findsOneWidget);
      expect(_richWith('list [1, 2]'), findsOneWidget);
      expect(find.byType(JsonView), findsNothing);
    });

    testWidgets('long JSON shows 20 rows and opens in full', (t) async {
      _size(t, const Size(400, 800));
      final tool = PocketLog(enabled: true);
      tool.console.log(jsonEncode({for (var i = 0; i < 98; i++) 'k$i': i}));
      await _openConsole(t, tool);
      expect(_rich('"k18": 18,'), findsOneWidget);
      expect(_rich('"k19": 19,'), findsNothing);
      await t.tap(find.text('80 more lines'));
      await t.pumpAndSettle();
      await _flingToEnd(t);
      expect(_rich('"k97": 97').hitTestable(), findsOneWidget);
    });

    testWidgets('searching shows and highlights the raw line', (t) async {
      final tool = PocketLog(enabled: true);
      tool.console
        ..log('Response: {"id":42,"ok":true}')
        ..log('Other: {"id":7}');
      await _openConsole(t, tool);
      await t.tap(find.byTooltip('Search'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), '"id":42');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(find.text('1/1'), findsOneWidget);
      expect(_richWith('Response: {"id":42,"ok":true}'), findsOneWidget);
      expect(_rich('"id": 7'), findsOneWidget);
    });

    testWidgets('search has its own row at 320px and 2x', (t) async {
      _size(t, const Size(320, 640), scale: 2);
      final tool = PocketLog(enabled: true);
      for (var i = 0; i < 7; i++) {
        tool.console.log('line $i');
      }
      await _openConsole(t, tool);
      await t.tap(find.byTooltip('Search'));
      await t.pumpAndSettle();
      expect(find.text('Console'), findsOneWidget);
      expect(t.getSize(find.byType(TextField)).width, 288);
      await t.enterText(find.byType(TextField), 'line');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(find.text('1/7').hitTestable(), findsOneWidget);
      await t.tap(find.byTooltip('Next match'));
      await t.pumpAndSettle();
      expect(find.text('2/7'), findsOneWidget);
      await t.tap(find.byTooltip('Previous match'));
      await t.pumpAndSettle();
      expect(find.text('1/7'), findsOneWidget);
      await t.tap(find.byTooltip('Close search'));
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('opening search keeps the scroll position', (t) async {
      final tool = PocketLog(enabled: true);
      for (var i = 0; i < 200; i++) {
        tool.console.log('line $i');
      }
      await _openConsole(t, tool);
      await t.drag(_richWith('line 190'), const Offset(0, -1500));
      await t.pumpAndSettle();
      expect(_richWith('line 199'), findsNothing);
      await t.tap(find.byTooltip('Search'));
      await t.pumpAndSettle();
      expect(_richWith('line 199'), findsNothing);
    });

    testWidgets('a logged map is JSON', (t) async {
      final tool = PocketLog(enabled: true)
        ..sanitizer = const PocketLogSanitizer(redact: true);
      tool.console.log({'id': 42, 'token': 'hunter2'}, error: 'token=hunter3');
      await _openConsole(t, tool);
      expect(_rich('"id": 42,'), findsOneWidget);
      expect(_rich('"token": "[REDACTED]"'), findsOneWidget);
      expect(tool.console.entries.items.single.message,
          '{"id":42,"token":"[REDACTED]"}\ntoken=[REDACTED]');
    });

    test('a map that can\'t be encoded falls back to its text', () {
      final tool = PocketLog(enabled: true);
      tool.console
        ..log({'n': double.nan})
        ..log({'id': 42}.toString())
        ..log([1, 2]);
      expect([for (final e in tool.console.entries.items) e.message],
          ['[1,2]', '{id: 42}', '{n: NaN}']);
    });
  });
}
