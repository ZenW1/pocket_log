// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';

Widget _app(PocketLog tool, PocketLogStrings strings) => MaterialApp(
      builder: (context, child) => PocketLogOverlay(
        tool: tool,
        strings: strings,
        child: child!,
      ),
      home: const Scaffold(body: Text('App home')),
    );

void main() {
  late PocketLog tool;

  setUp(() => tool = PocketLog());

  testWidgets('overridden strings are shown', (tester) async {
    tool.network
        .startHttp(method: 'GET', url: 'https://a.example.com/x')
        .complete(statusCode: 500);
    await tester.pumpWidget(_app(
      tool,
      PocketLogStrings(
        title: 'Outils',
        network: 'Réseau',
        errorsFilter: 'Erreurs',
        entryCount: (n) => '$n requêtes',
      ),
    ));
    tool.open();
    await tester.pumpAndSettle();
    expect(find.text('Outils'), findsOneWidget);
    expect(find.text('Réseau'), findsOneWidget);

    await tester.tap(find.text('Réseau'));
    await tester.pumpAndSettle();
    expect(find.text('Erreurs'), findsOneWidget);
    expect(find.text('1 requêtes'), findsOneWidget);
  });

  testWidgets('the overlay title still wins over strings.title', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => PocketLogOverlay(
        tool: tool,
        title: 'QA build',
        strings: const PocketLogStrings(title: 'ignored'),
        child: child!,
      ),
      home: const SizedBox(),
    ));
    tool.open();
    await tester.pumpAndSettle();
    expect(find.text('QA build'), findsOneWidget);
  });

  testWidgets('long translations do not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const long = 'Ein sehr langer übersetzter Titel für dieses Werkzeug';
    tool.network
        .startHttp(method: 'GET', url: 'https://a.example.com/x')
        .complete(statusCode: 200);
    await tester.pumpWidget(_app(
      tool,
      PocketLogStrings(
        network: long,
        simulate: long,
        console: long,
        routes: long,
        hideTool: long,
        errorsFilter: long,
        entryCount: (n) => '$n $long',
        pageLabel: '$long: ',
      ),
    ));
    tool.open();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(long).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('defaults read naturally for one and many', () {
    const strings = PocketLogStrings();
    expect(strings.entryCount(1), '1 entry');
    expect(strings.entryCount(3), '3 entries');
    expect(strings.levelAndAbove('warning'), 'warning and above');
  });
}
