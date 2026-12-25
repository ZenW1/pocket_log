// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(
  PocketLog tool, {
  PocketLogStyle style = const PocketLogStyle(),
  bool enabled = true,
  List<PocketLogItem> items = const [],
  List<ShortcutActivator> shortcuts = PocketLogOverlay.defaultShortcuts,
  Widget? home,
}) {
  return MaterialApp(
    navigatorObservers: [tool.navigatorObserver],
    routes: {'/settings': (_) => const Scaffold(body: Text('Settings page'))},
    builder: (context, child) => PocketLogOverlay(
      enabled: enabled,
      tool: tool,
      style: style,
      items: items,
      shortcuts: shortcuts,
      child: child!,
    ),
    home: home ?? const Scaffold(body: Center(child: Text('App home'))),
  );
}

Future<void> _setScreen(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  late PocketLog tool;

  setUp(() => tool = PocketLog());

  group('presentation', () {
    testWidgets('bottom sheet is draggable', (tester) async {
      await tester.pumpWidget(_app(tool));
      tool.open();
      await tester.pumpAndSettle();
      expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    });

    testWidgets('rebuilding the panel does not re-snap the sheet',
        (tester) async {
      // The sheet compares snapSizes by identity: a new list on every build
      // makes each rebuild schedule a snap on every scroll position, which
      // throws for one not laid out yet.
      const style = PocketLogStyle(snapSheetSizes: [0.45]);
      await tester.pumpWidget(_app(tool, style: style));
      tool.open();
      await tester.pumpAndSettle();
      List<double>? snaps() => tester
          .widget<DraggableScrollableSheet>(
              find.byType(DraggableScrollableSheet))
          .snapSizes;
      final before = snaps();

      await tester.pumpWidget(_app(tool, style: style));
      await tester.pump();

      expect(before, [0.45]);
      expect(identical(snaps(), before), isTrue);

      // A real change still reaches the sheet.
      await tester.pumpWidget(
          _app(tool, style: const PocketLogStyle(snapSheetSizes: [0.6])));
      await tester.pump();
      expect(snaps(), [0.6]);
    });

    testWidgets('full screen covers the screen', (tester) async {
      await _setScreen(tester, const Size(400, 800));
      await tester.pumpWidget(
        _app(
          tool,
          style: const PocketLogStyle(
            presentation: PocketLogPresentation.fullScreen,
          ),
        ),
      );
      tool.open();
      await tester.pumpAndSettle();
      expect(find.byType(DraggableScrollableSheet), findsNothing);
      final home = tester.getRect(find.text('Developer Tools'));
      expect(home.top, lessThan(100));
    });

    testWidgets('side panel hugs the right edge at its width', (tester) async {
      await _setScreen(tester, const Size(1200, 800));
      await tester.pumpWidget(
        _app(
          tool,
          style: const PocketLogStyle(
            presentation: PocketLogPresentation.sidePanel,
            sidePanelWidth: 380,
          ),
        ),
      );
      tool.open();
      await tester.pumpAndSettle();
      final scaffold = tester.getRect(
        find.ancestor(
          of: find.text('Developer Tools'),
          matching: find.byType(Scaffold),
        ),
      );
      expect(scaffold.width, 380);
      expect(scaffold.right, 1200);
    });

    testWidgets('adaptive picks by screen width', (tester) async {
      const style =
          PocketLogStyle(presentation: PocketLogPresentation.adaptive);
      expect(style.resolvePresentation(400), PocketLogPresentation.bottomSheet);
      expect(style.resolvePresentation(1024), PocketLogPresentation.sidePanel);

      await _setScreen(tester, const Size(1024, 768));
      await tester.pumpWidget(_app(tool, style: style));
      tool.open();
      await tester.pumpAndSettle();
      expect(find.byType(DraggableScrollableSheet), findsNothing);
    });

    testWidgets('the panel slides out before it leaves the tree', (
      tester,
    ) async {
      await tester.pumpWidget(_app(tool));
      tool.open();
      await tester.pumpAndSettle();
      tool.close();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Developer Tools'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Developer Tools'), findsNothing);
    });

    testWidgets('a non-dismissible barrier keeps the panel open', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(tool, style: const PocketLogStyle(barrierDismissible: false)),
      );
      tool.open();
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(tool.isOpen.value, isTrue);
    });
  });

  group('look', () {
    testWidgets('dark theme mode darkens the panel only', (tester) async {
      await tester.pumpWidget(
        _app(tool,
            style: const PocketLogStyle(themeMode: PocketLogThemeMode.dark)),
      );
      tool.open();
      await tester.pumpAndSettle();
      final panel = tester.element(find.text('Developer Tools'));
      expect(Theme.of(panel).brightness, Brightness.dark);
      final app = tester.element(find.text('App home'));
      expect(Theme.of(app).brightness, Brightness.light);
    });

    testWidgets('auto gives the panel its own theme in the app brightness',
        (tester) async {
      Future<ThemeData> panelThemeIn(ThemeData appTheme) async {
        await tester.pumpWidget(MaterialApp(
          theme: appTheme,
          builder: (context, child) => PocketLogOverlay(
            enabled: true,
            tool: tool,
            style: const PocketLogStyle(themeMode: PocketLogThemeMode.auto),
            child: child!,
          ),
          home: const Scaffold(body: Text('App home')),
        ));
        tool.open();
        await tester.pumpAndSettle();
        return Theme.of(tester.element(find.text('Developer Tools')));
      }

      final pink = ThemeData(colorSchemeSeed: Colors.pink);
      final light = await panelThemeIn(pink);
      expect(light.brightness, Brightness.light);
      expect(light.colorScheme.primary, isNot(pink.colorScheme.primary));

      final darkApp =
          ThemeData(colorSchemeSeed: Colors.pink, brightness: Brightness.dark);
      final dark = await panelThemeIn(darkApp);
      expect(dark.brightness, Brightness.dark);
      expect(dark.colorScheme.primary, isNot(darkApp.colorScheme.primary));
    });

    testWidgets('by default the panel uses the app theme', (tester) async {
      final pink = ThemeData(colorSchemeSeed: Colors.pink);
      await tester.pumpWidget(MaterialApp(
        theme: pink,
        builder: (context, child) => PocketLogOverlay(
          enabled: true,
          tool: tool,
          child: child!,
        ),
        home: const Scaffold(body: Text('App home')),
      ));
      tool.open();
      await tester.pumpAndSettle();
      final panel = tester.element(find.text('Developer Tools'));
      expect(Theme.of(panel).colorScheme.primary, pink.colorScheme.primary);
    });

    testWidgets('buttons are blue, unless the app colours its app bars',
        (tester) async {
      Future<Color?> backArrowIn(ThemeData theme) async {
        await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          theme: theme,
          builder: (context, child) =>
              PocketLogOverlay(enabled: true, tool: tool, child: child!),
          home: const Scaffold(),
        ));
        tool.open(feature: PocketLogFeature.network);
        await tester.pumpAndSettle();
        return IconTheme.of(
                tester.element(find.byIcon(Icons.delete_outline_rounded)))
            .color;
      }

      expect(await backArrowIn(ThemeData()), const Color(0xFF0088FF));
      expect(
          await backArrowIn(ThemeData(
              appBarTheme: const AppBarTheme(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white))),
          Colors.white);
    });

    testWidgets('a custom theme is used as given', (tester) async {
      final theme = ThemeData(primaryColor: Colors.pink);
      await tester.pumpWidget(_app(tool, style: PocketLogStyle(theme: theme)));
      tool.open();
      await tester.pumpAndSettle();
      final panel = tester.element(find.text('Developer Tools'));
      expect(Theme.of(panel).primaryColor, Colors.pink);
    });

    testWidgets('list layout and hidden title', (tester) async {
      await tester.pumpWidget(
        _app(
          tool,
          style: const PocketLogStyle(
            homeLayout: PocketLogHomeLayout.list,
            showTitle: false,
          ),
        ),
      );
      tool.open();
      await tester.pumpAndSettle();
      expect(find.text('Developer Tools'), findsNothing);
      expect(
        find.ancestor(
            of: find.text('Network'), matching: find.byType(ListTile)),
        findsOneWidget,
      );
    });
  });

  group('button', () {
    testWidgets('takes a custom icon, colour and size', (tester) async {
      await tester.pumpWidget(
        _app(
          tool,
          style: const PocketLogStyle(
            button: PocketLogButtonStyle(
              icon: Icons.build,
              size: 64,
              backgroundColor: Colors.green,
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.bug_report), findsNothing);
      expect(tester.getSize(find.byIcon(Icons.build).hitTestable()).width, 32);
    });

    testWidgets('stays where dropped when snapping is off', (tester) async {
      await _setScreen(tester, const Size(400, 800));
      await tester.pumpWidget(
        _app(
          tool,
          style: const PocketLogStyle(
            button: PocketLogButtonStyle(snapToEdge: false),
          ),
        ),
      );
      final start = tester.getCenter(find.byIcon(Icons.bug_report));
      await tester.drag(find.byIcon(Icons.bug_report), const Offset(-150, 0));
      await tester.pumpAndSettle();
      final end = tester.getCenter(find.byIcon(Icons.bug_report));
      expect(end.dx, closeTo(start.dx - 150, 1));
    });

    testWidgets('snaps to the nearer edge by default', (tester) async {
      await _setScreen(tester, const Size(400, 800));
      await tester.pumpWidget(_app(tool));
      await tester.drag(find.byIcon(Icons.bug_report), const Offset(-300, 0));
      await tester.pumpAndSettle();
      final end = tester.getCenter(find.byIcon(Icons.bug_report));
      expect(end.dx, lessThan(60));
    });

    testWidgets('fades when idle and wakes on touch', (tester) async {
      await tester.pumpWidget(
        _app(
          tool,
          style: const PocketLogStyle(
            button: PocketLogButtonStyle(
              idleOpacity: 0.3,
              idleDelay: Duration(seconds: 2),
            ),
          ),
        ),
      );
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find.ancestor(
              of: find.byIcon(Icons.bug_report),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity;
      expect(opacity(), 1);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(opacity(), 0.3);
      await tester.drag(find.byIcon(Icons.bug_report), const Offset(0, -20));
      await tester.pump();
      expect(opacity(), 1);
    });

    testWidgets('counts failures until the panel is opened', (tester) async {
      await tester.pumpWidget(_app(tool));
      tool.network.startHttp(method: 'GET', url: 'https://a.com/1').fail(
            'timeout',
          );
      tool.network
          .startHttp(method: 'GET', url: 'https://a.com/2')
          .complete(statusCode: 500);
      tool.network
          .startHttp(method: 'GET', url: 'https://a.com/3')
          .complete(statusCode: 200);
      await tester.pump();
      expect(tool.unseenErrorCount.value, 2);
      expect(find.text('2'), findsOneWidget);
      // Without a Material ancestor it would paint in the debug error style.
      expect(
        find.ancestor(of: find.text('2'), matching: find.byType(Material)),
        findsWidgets,
      );

      tool.open();
      await tester.pumpAndSettle();
      tool.close();
      await tester.pumpAndSettle();
      expect(find.text('2'), findsNothing);
    });

    testWidgets('the badge can be turned off', (tester) async {
      await tester.pumpWidget(
        _app(
          tool,
          style: const PocketLogStyle(
            button: PocketLogButtonStyle(showErrorBadge: false),
          ),
        ),
      );
      tool.network.startHttp(method: 'GET', url: 'https://a.com').fail('x');
      await tester.pump();
      expect(find.text('1'), findsNothing);
    });
  });

  group('opening without a context', () {
    testWidgets('straight onto a feature', (tester) async {
      await tester.pumpWidget(_app(tool));
      tool.open(feature: PocketLogFeature.network);
      await tester.pumpAndSettle();
      expect(find.text('No requests yet'), findsOneWidget);

      // Escape steps back to the home page, then closes.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Developer Tools'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tool.isOpen.value, isFalse);
    });

    testWidgets('onto a page while already open', (tester) async {
      await tester.pumpWidget(_app(tool));
      tool.open();
      await tester.pumpAndSettle();
      tool.open(
        page: (_) => PocketLogPage.box(
            title: const Text('Mine'), child: const Text('Hi')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hi'), findsOneWidget);
    });

    testWidgets('a keyboard shortcut toggles the panel', (tester) async {
      await tester.pumpWidget(_app(tool));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(tool.isOpen.value, isTrue);
    });

    testWidgets('no shortcuts, no toggle', (tester) async {
      await tester.pumpWidget(_app(tool, shortcuts: const []));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(tool.isOpen.value, isFalse);
    });

    testWidgets('a tool navigates the app through appNavigator', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          tool,
          items: [
            PocketLogItem(
              icon: Icons.settings,
              title: 'Go to settings',
              closeOnTap: true,
              onTap: (_) => tool.appNavigator!.pushNamed('/settings'),
            ),
          ],
        ),
      );
      expect(tool.appContext, isNotNull);
      tool.open();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go to settings'));
      await tester.pumpAndSettle();
      expect(tool.isOpen.value, isFalse);
      expect(find.text('Settings page'), findsOneWidget);
    });
  });

  group('robustness', () {
    testWidgets('a throwing tool is reported, not fatal', (tester) async {
      await tester.pumpWidget(
        _app(
          tool,
          items: [
            PocketLogItem(
              icon: Icons.error,
              title: 'Broken',
              onTap: (_) => throw StateError('kaboom'),
            ),
          ],
        ),
      );
      tool.open();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Broken'));
      await tester.pumpAndSettle();
      expect(find.textContaining('kaboom'), findsOneWidget);
      expect(tool.console.entries[0].isError, isTrue);
      expect(find.text('Developer Tools'), findsOneWidget);
    });

    testWidgets('turning the tool on and off keeps the app state', (
      tester,
    ) async {
      final enabled = ValueNotifier(false);
      await tester.pumpWidget(
        ValueListenableBuilder<bool>(
          valueListenable: enabled,
          builder: (context, on, _) =>
              _app(tool, enabled: on, home: const _Counter()),
        ),
      );
      await tester.tap(find.text('Count 0'));
      await tester.pump();
      expect(find.text('Count 1'), findsOneWidget);

      enabled.value = true;
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.bug_report), findsOneWidget);
      expect(find.text('Count 1'), findsOneWidget, reason: 'state kept');

      enabled.value = false;
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.bug_report), findsNothing);
      expect(find.text('Count 1'), findsOneWidget, reason: 'state kept');
    });

    testWidgets('swapping the tool moves the overlay to the new one', (
      tester,
    ) async {
      final other = PocketLog();
      final current = ValueNotifier(tool);
      await tester.pumpWidget(
        ValueListenableBuilder<PocketLog>(
          valueListenable: current,
          builder: (context, t, _) => _app(t),
        ),
      );
      current.value = other;
      await tester.pumpAndSettle();
      other.open();
      await tester.pumpAndSettle();
      expect(find.text('Developer Tools'), findsOneWidget);
      expect(tool.overlayOwner.value, isNull);
    });
  });
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => setState(() => _count++),
            child: Text('Count $_count'),
          ),
        ),
      );
}
