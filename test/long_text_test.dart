// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/src/ui/widgets/middle_ellipsis.dart';
import 'package:pocket_log/src/ui/widgets/network_log_tile.dart';

import 'qa/long_strings.dart';

Future<void> _open(
  WidgetTester tester,
  PocketLog tool,
  PocketLogFeature? feature, {
  double width = 360,
  double scale = 1,
  TextDirection dir = TextDirection.ltr,
  PocketLogStrings strings = const PocketLogStrings(),
  List<PocketLogItem> items = const [],
}) async {
  tester.view
    ..physicalSize = Size(width, 780)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(MaterialApp(
    navigatorObservers: [tool.navigatorObserver],
    builder: (_, child) => Directionality(
      textDirection: dir,
      child: PocketLogOverlay(
        tool: tool,
        strings: strings,
        items: items,
        style: const PocketLogStyle(
            presentation: PocketLogPresentation.fullScreen),
        child: child!,
      ),
    ),
    home: const Scaffold(),
  ));
  tool.open(feature: feature);
  await tester.pumpAndSettle();
}

Iterable<String> _texts(WidgetTester tester, Finder within) => tester
    .widgetList<RichText>(
        find.descendant(of: within, matching: find.byType(RichText)))
    .map((t) => t.text.toPlainText());

RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)));

void main() {
  const network = PocketLogFeature.network;

  group('network rows', () {
    testWidgets('requests that differ only at the end look different',
        (tester) async {
      final tool = PocketLog();
      final path = '/v2/${'organisations/' * 14}';
      tool.network
        ..startHttp(method: 'GET', url: 'https://a.dev${path}item-0001')
        ..startHttp(method: 'GET', url: 'https://a.dev${path}item-0002');
      await _open(tester, tool, network);
      for (final (i, end) in ['item-0002', 'item-0001'].indexed) {
        final shown = _texts(tester, find.byType(NetworkLogTile).at(i));
        expect(shown.where((t) => t.endsWith(end) && t.contains('…')),
            hasLength(1));
      }
    });

    testWidgets('a request without a base URL still names its host',
        (tester) async {
      final tool = PocketLog();
      tool.network.startHttp(method: 'GET', url: 'https://a.dev/users');
      await _open(tester, tool, network);
      expect(find.text('https://a.dev'), findsOneWidget);
    });

    testWidgets('a long query keeps its end', (tester) async {
      final tool = PocketLog();
      tool.network.startHttp(
          method: 'GET',
          url: 'https://a.dev/users?${'filter=abc&' * 40}page=LAST');
      await _open(tester, tool, network);
      expect(
          _texts(tester, find.byType(NetworkLogTile)).where((t) =>
              t.startsWith('[GET] https://a.dev/users?') &&
              t.contains('…') &&
              t.endsWith('page=LAST')),
          hasLength(1));
    });

    for (final dir in TextDirection.values) {
      testWidgets('320px at 2x, $dir: every fact is there', (tester) async {
        final tool = PocketLog();
        tool.network
            .startHttp(
                method: 'OPTIONS', url: 'https://a.dev/${'segment/' * 20}end')
            .fail('failed ${'very ' * 40}badly', statusCode: 503);
        await _open(tester, tool, network, width: 320, scale: 2, dir: dir);
        expect(tester.takeException(), isNull);
        final shown = _texts(tester, find.byType(NetworkLogTile)).toList();
        for (final fact in [
          // Only so many of the test font's wide letters fit.
          allOf(startsWith('[OPTIONS] http'), endsWith('/end')),
          'Status: 503',
          startsWith('Sent at: '),
          startsWith('Took: '),
          endsWith('badly'),
          endsWith('ago'),
        ]) {
          expect(shown, contains(fact));
        }
      });
    }
  });

  group('MiddleEllipsisText', () {
    Future<String> shown(WidgetTester tester, String text,
        {int maxLines = 1, double width = 120}) async {
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox(
              width: width,
              child: MiddleEllipsisText(text,
                  maxLines: maxLines, style: const TextStyle(fontSize: 10))),
        ),
      ));
      expect(tester.takeException(), isNull);
      final paragraph = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.byType(MiddleEllipsisText),
          matching: find.byType(RichText)));
      expect(paragraph.didExceedMaxLines, isFalse);
      return paragraph.text.toPlainText();
    }

    testWidgets('leaves text that fits alone', (tester) async {
      expect(await shown(tester, '/users'), '/users');
      expect(await shown(tester, ''), '');
    });

    testWidgets('never splits an emoji', (tester) async {
      final out = await shown(tester, '👨‍👩‍👧' * 60);
      expect(out.replaceAll('👨‍👩‍👧', ''), '…');
    });

    testWidgets('copes with a megabyte, and with no room', (tester) async {
      final watch = Stopwatch()..start();
      final out = await shown(tester, 'a' * 1000000 + 'END', maxLines: 2);
      expect(out, endsWith('END'));
      expect(watch.elapsedMilliseconds, lessThan(2000));
      await tester.pumpWidget(const MaterialApp(
          home: Center(
              child: SizedBox(width: 1, child: MiddleEllipsisText('abcdef')))));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the network search is in the app bar at normal sizes',
      (tester) async {
    final tool = PocketLog();
    tool.network.startHttp(method: 'GET', url: 'https://a.dev/users');
    await _open(tester, tool, network, width: 390);
    expect(
        find.descendant(
            of: find.byType(AppBar), matching: find.byType(TextField)),
        findsOneWidget);
    expect(_paragraph(tester, 'Search').didExceedMaxLines, isFalse);
  });

  testWidgets('with large text the network search has a row of its own',
      (tester) async {
    final tool = PocketLog();
    tool.network
      ..startHttp(method: 'GET', url: 'https://a.dev/users')
      ..startHttp(method: 'GET', url: 'https://a.dev/orders');
    await _open(tester, tool, network, scale: 1.6);
    expect(tester.getSize(find.byType(TextField)).width, 328);
    expect(_paragraph(tester, 'Search').didExceedMaxLines, isFalse);
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'orders');
    await tester.pumpAndSettle();
    expect(find.textContaining('/users'), findsNothing);
    expect(find.textContaining('/orders'), findsWidgets);
    expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue);
  });

  group('home tiles', () {
    for (final (width, scale, strings) in [
      (360.0, 1.0, const PocketLogStrings()),
      (360.0, 1.6, const PocketLogStrings()),
      (360.0, 2.0, const PocketLogStrings()),
      (320.0, 1.0, longStrings),
      (320.0, 2.0, longStrings),
    ]) {
      testWidgets(
          'show whole titles at ${width}px, ${scale}x, ${strings.network}',
          (tester) async {
        const title = 'Switch environment and feature flags';
        await _open(tester, PocketLog(), null,
            width: width,
            scale: scale,
            strings: strings,
            items: [
              PocketLogItem(icon: Icons.flag, title: title, onTap: (_) {})
            ]);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(find.text(title), 100,
            scrollable: find.byType(Scrollable).first);
        final paragraph = _paragraph(tester, title);
        expect(paragraph.didExceedMaxLines, isFalse);
        final tile = tester.getRect(find
            .ancestor(of: find.text(title), matching: find.byType(InkWell))
            .first);
        expect(tile.contains(tester.getRect(find.text(title)).topLeft), isTrue);
        expect(tile.bottom,
            greaterThanOrEqualTo(tester.getRect(find.text(title)).bottom));
        // The paragraph got all the height it asked for.
        expect(paragraph.size.height,
            paragraph.getMaxIntrinsicHeight(paragraph.size.width));
      });
    }

    for (final scale in [1.0, 1.6, 2.0]) {
      testWidgets('stay three in a row at 360px, ${scale}x, words whole',
          (tester) async {
        await _open(tester, PocketLog(), null, scale: scale, items: [
          PocketLogItem(icon: Icons.flag, title: 'Feature flags', onTap: (_) {})
        ]);
        double top(String title) => tester
            .getRect(find
                .ancestor(of: find.text(title), matching: find.byType(InkWell))
                .first)
            .top;
        expect(top('Simulate'), top('Network'));
        expect(top('Console'), top('Network'));
        expect(top('Routes'), greaterThan(top('Network')));
        final title = _paragraph(tester, 'Feature flags');
        expect(title.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(title.constraints.maxWidth));
      });
    }

    testWidgets('stay square with short titles', (tester) async {
      await _open(tester, PocketLog(), null);
      final tile = tester.getSize(find
          .ancestor(of: find.text('Network'), matching: find.byType(InkWell))
          .first);
      expect(tile.width, closeTo(tile.height, 0.01));
      expect(tile.width, closeTo((328 - 20) / 3, 0.01));
    });
  });

  testWidgets('"Top" does not squeeze the route name', (tester) async {
    final tool = PocketLog();
    await _open(tester, tool, null, width: 320, strings: longStrings);
    final navigator =
        tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/second'),
        builder: (_) => const Scaffold()));
    tool.open(feature: PocketLogFeature.navigation);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
        tester.widgetList<ListTile>(find.byType(ListTile)),
        everyElement(
            isA<ListTile>().having((t) => t.trailing, 'trailing', null)));
    expect(find.textContaining(longStrings.top, findRichText: true),
        findsOneWidget);
  });

  testWidgets('the rule editor helper text is whole', (tester) async {
    final tool = PocketLog();
    await _open(tester, tool, PocketLogFeature.simulate, width: 320, scale: 2);
    await tester.tap(find.byTooltip(const PocketLogStrings().addRule));
    await tester.pumpAndSettle();
    final hint = const PocketLogStrings().bodyHint;
    await tester.scrollUntilVisible(find.text(hint), 100,
        scrollable: find
            .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
            .last);
    expect(_paragraph(tester, hint).didExceedMaxLines, isFalse);
  });

  test('JSON 20 levels deep is kept, and a cycle still ends', () {
    dynamic value = 'leaf';
    for (var i = 0; i < 20; i++) {
      value = {'k': value};
    }
    const sanitizer = PocketLogSanitizer(redact: true);
    dynamic copy = sanitizer.snapshot(value);
    for (var i = 0; i < 20; i++) {
      copy = (copy as Map)['k'];
    }
    expect(copy, 'leaf');
    final cycle = <String, dynamic>{};
    cycle['self'] = cycle;
    cycle['again'] = [cycle, cycle];
    expect(sanitizer.snapshot(cycle), isA<Map<String, dynamic>>());
  });
}
