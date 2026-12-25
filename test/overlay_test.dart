// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(
  PocketLog tool, {
  bool enabled = true,
  List<PocketLogItem> items = const [],
  Map<String, Object?> Function()? appInfo,
  Widget home = const Scaffold(body: Center(child: Text('App home'))),
}) {
  return MaterialApp(
    navigatorObservers: [tool.navigatorObserver],
    builder: (context, child) => PocketLogOverlay(
      enabled: enabled,
      tool: tool,
      items: items,
      appInfo: appInfo,
      child: child!,
    ),
    home: home,
  );
}

void main() {
  late PocketLog tool;

  setUp(() => tool = PocketLog());

  testWidgets('adds nothing when disabled', (tester) async {
    await tester.pumpWidget(_app(tool, enabled: false));
    expect(find.text('App home'), findsOneWidget);
    expect(find.byIcon(Icons.bug_report), findsNothing);
  });

  testWidgets('the button opens the sheet and the barrier closes it', (
    tester,
  ) async {
    await tester.pumpWidget(_app(tool));
    expect(find.byIcon(Icons.bug_report), findsOneWidget);

    await tester.tap(find.byIcon(Icons.bug_report));
    await tester.pumpAndSettle();
    expect(tool.isOpen.value, isTrue);
    expect(find.text('Developer Tools'), findsOneWidget);
    expect(find.text('Network'), findsOneWidget);
    expect(find.text('Console'), findsOneWidget);
    expect(find.text('Routes'), findsOneWidget);
    expect(find.text('App Info'), findsNothing, reason: 'no appInfo given');

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(tool.isOpen.value, isFalse);
    expect(find.text('Developer Tools'), findsNothing);
  });

  testWidgets('shows logged requests and opens their detail', (tester) async {
    tool.network
        .startHttp(
      method: 'GET',
      url: 'https://api.example.com/users',
      baseUrl: 'https://api.example.com',
    )
        .complete(statusCode: 200, data: {'name': 'Sam'});

    await tester.pumpWidget(_app(tool));
    tool.open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Network'));
    await tester.pumpAndSettle();

    expect(find.textContaining('/users'), findsWidgets);
    await tester.tap(find.textContaining('/users').last);
    await tester.pumpAndSettle();

    expect(find.text('Request Info'), findsOneWidget);
    expect(find.text('Response body'), findsOneWidget);
    expect(find.textContaining('"Sam"', findRichText: true), findsOneWidget);
  });

  testWidgets('filters the network list by search', (tester) async {
    tool.network
      ..startHttp(method: 'GET', url: 'https://a.com/users')
      ..startHttp(method: 'GET', url: 'https://a.com/orders');

    await tester.pumpWidget(_app(tool));
    tool.open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Network'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'orders');
    await tester.pump();
    expect(find.textContaining('/orders'), findsOneWidget);
    expect(find.textContaining('/users'), findsNothing);
  });

  testWidgets('custom items open pages or run actions', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      _app(
        tool,
        items: [
          PocketLogItem(
            icon: Icons.flag,
            title: 'Flags',
            pageBuilder: (_) => PocketLogPage.box(
              title: const Text('Feature flags'),
              child: const Text('new_checkout: on'),
            ),
          ),
          PocketLogItem(
            icon: Icons.bolt,
            title: 'Action',
            closeOnTap: true,
            onTap: (_) => tapped++,
          ),
        ],
      ),
    );
    tool.open();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Flags'));
    await tester.pumpAndSettle();
    expect(find.text('new_checkout: on'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Action'));
    await tester.pumpAndSettle();
    expect(tapped, 1);
    expect(tool.isOpen.value, isFalse);
  });

  testWidgets('app info shows what the app passed', (tester) async {
    await tester.pumpWidget(
      _app(tool, appInfo: () => {'flavor': 'dev', 'build': 42}),
    );
    tool.open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('App Info'));
    await tester.pumpAndSettle();
    expect(find.textContaining('"dev"', findRichText: true), findsOneWidget);
    expect(find.textContaining('devicePixelRatio', findRichText: true),
        findsOneWidget);
  });

  testWidgets('the routes page lists the app stack', (tester) async {
    await tester.pumpWidget(_app(tool));
    tool.open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    expect(find.text('/'), findsOneWidget);
    expect(find.textContaining('Top', findRichText: true), findsOneWidget);
  });

  testWidgets('the console page shows logged lines', (tester) async {
    tool.console
      ..log('first line')
      ..log('it broke', isError: true);
    await tester.pumpWidget(_app(tool));
    tool.open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Console'));
    await tester.pumpAndSettle();
    expect(
        find.textContaining('first line', findRichText: true), findsOneWidget);
    expect(find.textContaining('it broke', findRichText: true), findsOneWidget);
  });

  testWidgets('hiding the button removes it until shown again', (tester) async {
    await tester.pumpWidget(_app(tool));
    tool.open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide Debug Tool'));
    await tester.pumpAndSettle();
    expect(tool.isButtonVisible.value, isFalse);
    expect(find.byIcon(Icons.bug_report), findsNothing);

    tool.showButton();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bug_report), findsOneWidget);
  });

  testWidgets('the button can be dragged and still opens the tool', (
    tester,
  ) async {
    await tester.pumpWidget(_app(tool));
    await tester.drag(find.byIcon(Icons.bug_report), const Offset(-300, -100));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.bug_report));
    await tester.pumpAndSettle();
    expect(tool.isOpen.value, isTrue);
  });

  testWidgets('PocketLogTrigger opens the tool after enough taps', (
    tester,
  ) async {
    tool.hideButton();
    await tester.pumpWidget(
      _app(
        tool,
        home: Scaffold(
          body: Center(
            child: PocketLogTrigger(
              tool: tool,
              taps: 3,
              child: const Text('Version 1.0.0'),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Version 1.0.0'));
    }
    expect(tool.isOpen.value, isFalse);
    await tester.tap(find.text('Version 1.0.0'));
    await tester.pumpAndSettle();
    expect(tool.isOpen.value, isTrue);
    expect(tool.isButtonVisible.value, isTrue);
  });

  testWidgets('the floating button is labelled for screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(tool));
    expect(find.bySemanticsLabel('Open debug tool'), findsOneWidget);
    semantics.dispose();
  });
}
