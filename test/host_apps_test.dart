// Runs the tool inside every kind of host app it should survive: GetX,
// go_router, CupertinoApp, and placed above the app with no context at all.

// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';

/// Opens the sheet, walks into Network and a detail page, back out, and
/// closes it again — every step that needs a context.
Future<void> _exercise(WidgetTester tester, PocketLog tool) async {
  tool.network
      .startHttp(method: 'GET', url: 'https://a.com/users')
      .complete(statusCode: 200, data: {'ok': true});

  await tester.tap(find.byIcon(Icons.bug_report));
  await tester.pumpAndSettle();
  expect(find.text('Developer Tools'), findsOneWidget);

  await tester.tap(find.text('Network'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'users');
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('[GET]').first);
  await tester.pumpAndSettle();
  expect(find.text('Request Info'), findsOneWidget);

  // The copy menu needs an Overlay and MaterialLocalizations.
  await tester.tap(find.byIcon(Icons.copy_rounded));
  await tester.pumpAndSettle();
  expect(find.text('Copy as cURL'), findsOneWidget);
  // Escape steps back one page inside the panel: here, the menu.
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
  expect(find.text('Copy as cURL'), findsNothing);
  expect(find.text('Request Info'), findsOneWidget);

  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
  expect(find.text('Developer Tools'), findsOneWidget);

  tool.close();
  await tester.pumpAndSettle();
  expect(find.text('Developer Tools'), findsNothing);
  expect(tester.takeException(), isNull);
}

class _Home extends StatelessWidget {
  const _Home({this.onNext});

  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: TextButton(onPressed: onNext, child: const Text('Next')),
        ),
      );
}

class _Second extends StatelessWidget {
  const _Second();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('Second')));
}

void main() {
  late PocketLog tool;

  setUp(() => tool = PocketLog());
  tearDown(Get.reset);

  testWidgets('GetMaterialApp builder, with Get.to navigation', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [tool.navigatorObserver],
        builder: (context, child) =>
            PocketLogOverlay(enabled: true, tool: tool, child: child!),
        home: _Home(onNext: () => Get.to<void>(() => const _Second())),
      ),
    );
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsOneWidget);
    expect(tool.navigatorObserver.currentPageLabel, contains('Second'));

    await _exercise(tester, tool);

    // Get's own context still drives the app after the tool was used.
    expect(Get.context, isNotNull);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('a GetX snackbar and dialog still work around the tool', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        builder: (context, child) =>
            PocketLogOverlay(enabled: true, tool: tool, child: child!),
        home: const _Home(),
      ),
    );
    tool.open();
    await tester.pumpAndSettle();
    tool.close();
    await tester.pumpAndSettle();

    Get.dialog<void>(const AlertDialog(content: Text('Get dialog')));
    await tester.pumpAndSettle();
    expect(find.text('Get dialog'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('Get dialog'), findsNothing);
  });

  testWidgets('MaterialApp.router with go_router', (tester) async {
    final router = GoRouter(
      observers: [tool.navigatorObserver],
      routes: [
        GoRoute(
          path: '/',
          name: 'home',
          builder: (context, _) => _Home(onNext: () => context.go('/second')),
          routes: [
            GoRoute(
              path: 'second',
              name: 'second',
              builder: (_, __) => const _Second(),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) =>
            PocketLogOverlay(enabled: true, tool: tool, child: child!),
      ),
    );
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsOneWidget);
    await _exercise(tester, tool);
  });

  testWidgets('CupertinoApp, which has no Material localizations', (
    tester,
  ) async {
    await tester.pumpWidget(
      CupertinoApp(
        builder: (context, child) =>
            PocketLogOverlay(enabled: true, tool: tool, child: child!),
        home: const CupertinoPageScaffold(child: Center(child: Text('iOS'))),
      ),
    );
    await _exercise(tester, tool);
  });

  testWidgets('wrapped around the whole app, above MaterialApp', (
    tester,
  ) async {
    await tester.pumpWidget(
      PocketLogOverlay(
        enabled: true,
        tool: tool,
        child: MaterialApp(
          navigatorObservers: [tool.navigatorObserver],
          home: const _Home(),
        ),
      ),
    );
    await _exercise(tester, tool);
  });

  testWidgets('only one overlay shows when two are mounted for a tool', (
    tester,
  ) async {
    await tester.pumpWidget(
      PocketLogOverlay(
        enabled: true,
        tool: tool,
        child: MaterialApp(
          builder: (context, child) =>
              PocketLogOverlay(enabled: true, tool: tool, child: child!),
          home: const _Home(),
        ),
      ),
    );
    expect(find.byIcon(Icons.bug_report), findsOneWidget);
    await _exercise(tester, tool);
  });

  testWidgets('the second overlay takes over when the first goes away', (
    tester,
  ) async {
    final showOuter = ValueNotifier(true);
    await tester.pumpWidget(
      ValueListenableBuilder<bool>(
        valueListenable: showOuter,
        builder: (context, outer, _) {
          final app = MaterialApp(
            builder: (context, child) =>
                PocketLogOverlay(enabled: true, tool: tool, child: child!),
            home: const _Home(),
          );
          return outer
              ? PocketLogOverlay(enabled: true, tool: tool, child: app)
              : app;
        },
      ),
    );
    expect(find.byIcon(Icons.bug_report), findsOneWidget);
    showOuter.value = false;
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bug_report), findsOneWidget);
  });

  testWidgets('the host rebuilding its builder keeps the sheet where it was', (
    tester,
  ) async {
    final color = ValueNotifier(Colors.indigo);
    await tester.pumpWidget(
      ValueListenableBuilder<MaterialColor>(
        valueListenable: color,
        builder: (context, seed, _) => MaterialApp(
          theme: ThemeData(colorSchemeSeed: seed),
          builder: (context, child) =>
              PocketLogOverlay(enabled: true, tool: tool, child: child!),
          home: const _Home(),
        ),
      ),
    );
    tool.open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();

    color.value = Colors.teal;
    await tester.pumpAndSettle();
    expect(find.text('Routes'), findsWidgets, reason: 'still on Routes');
    expect(find.text('Developer Tools'), findsNothing);
  });
}
