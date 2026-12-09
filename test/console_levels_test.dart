// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart' as lg;
import 'package:logging/logging.dart' as logging;
import 'package:pocket_log/pocket_log.dart';

// ---- The README recipes, verbatim apart from the tool they log to. ----

/// package:logging → PocketLog console.
void bridgeLogging(PocketLog tool) {
  logging.Logger.root.level = logging.Level.ALL;
  logging.Logger.root.onRecord.listen((record) {
    tool.console.log(
      record.message,
      tag: record.loggerName,
      error: record.error,
      stackTrace: record.stackTrace,
      level: switch (record.level.value) {
        >= 1000 => PocketLogLevel.error, // SEVERE, SHOUT
        >= 900 => PocketLogLevel.warning, // WARNING
        >= 800 => PocketLogLevel.info, // INFO
        _ => PocketLogLevel.debug, // CONFIG, FINE…
      },
    );
  });
}

/// package:logger → PocketLog console, as one more output.
class LoggerToPocketLog extends lg.LogOutput {
  LoggerToPocketLog([PocketLog? tool]) : _tool = tool;

  final PocketLog? _tool;

  @override
  void output(lg.OutputEvent event) {
    final origin = event.origin;
    (_tool ?? PocketLog.instance).console.log(
          origin.message,
          error: origin.error,
          stackTrace: origin.stackTrace,
          level: switch (event.level.value) {
            >= 5000 => PocketLogLevel.error, // error, fatal
            >= 4000 => PocketLogLevel.warning,
            >= 3000 => PocketLogLevel.info,
            _ => PocketLogLevel.debug, // debug, trace
          },
        );
  }
}

void main() {
  late PocketLog tool;

  setUp(() => tool = PocketLog());

  group('levels', () {
    test('default info; isError still means error', () {
      tool.console
        ..log('plain')
        ..log('old style', isError: true);
      final [errorLine, plain] = tool.console.entries.items;
      expect(plain.level, PocketLogLevel.info);
      expect(errorLine.level, PocketLogLevel.error);
      expect(errorLine.isError, isTrue);
    });

    test('error, stack trace and tag are kept', () {
      tool.console.log(
        'refresh failed',
        level: PocketLogLevel.warning,
        tag: 'auth',
        error: StateError('expired'),
        stackTrace: StackTrace.fromString('#0 main'),
      );
      final line = tool.console.entries.items.single;
      expect(line.tag, 'auth');
      expect(line.message, contains('refresh failed'));
      expect(line.message, contains('expired'));
      expect(line.message, contains('#0 main'));
      expect(line.isError, isFalse);
    });

    test('an empty tag is dropped', () {
      tool.console.log('x', tag: '');
      expect(tool.console.entries.items.single.tag, isNull);
    });

    test('captured debugPrint lines are debug', () {
      tool.console.captureDebugPrint();
      addTearDown(tool.console.restore);
      debugPrint('from debugPrint');
      expect(tool.console.entries.items.single.level, PocketLogLevel.debug);
    });

    test('minLevel filters visibleEntries', () {
      for (final level in PocketLogLevel.values) {
        tool.console.log(level.name, level: level);
      }
      tool.console.minLevel.value = PocketLogLevel.warning;
      expect(
        [for (final e in tool.console.visibleEntries) e.message],
        ['error', 'warning'],
      );
    });

    test('levels round-trip through JSON; old lines still read', () {
      tool.console.log('w', level: PocketLogLevel.warning, tag: 't');
      final back = ConsoleEntry.fromJson(
        tool.console.entries.items.single.toJson(),
      );
      expect(back.level, PocketLogLevel.warning);
      expect(back.tag, 't');
      expect(
        ConsoleEntry.fromJson({'message': 'a', 'isError': true}).level,
        PocketLogLevel.error,
      );
      expect(
        ConsoleEntry.fromJson({'message': 'b'}).level,
        PocketLogLevel.info,
      );
    });

    test('only errors make a save urgent', () async {
      final store = PocketLogMemoryStore();
      await tool.persistTo(store);
      tool.console.log('careful', level: PocketLogLevel.warning);
      await Future<void>.delayed(Duration.zero);
      expect(store.writes, 0);
      tool.console.log('broken', level: PocketLogLevel.error);
      await Future<void>.delayed(Duration.zero);
      expect(store.writes, 1);
      await tool.stopPersisting();
    });
  });

  group('bridges', () {
    test('package:logging records arrive with level and tag', () async {
      bridgeLogging(tool);
      final log = logging.Logger('payments');
      log.fine('detail');
      log.info('charged');
      log.warning('slow');
      log.severe('declined', StateError('card'));
      await Future<void>.delayed(Duration.zero);
      final lines = tool.console.entries.items.reversed.toList();
      expect([
        for (final l in lines) l.level
      ], [
        PocketLogLevel.debug,
        PocketLogLevel.info,
        PocketLogLevel.warning,
        PocketLogLevel.error,
      ]);
      expect(lines.every((l) => l.tag == 'payments'), isTrue);
      expect(lines.last.message, contains('card'));
      logging.Logger.root.clearListeners();
    });

    test('package:logger events arrive as plain messages', () {
      final logger = lg.Logger(
        output: LoggerToPocketLog(tool),
        printer: lg.SimplePrinter(),
        filter: lg.ProductionFilter(),
        level: lg.Level.trace,
      );
      logger.d('debugging');
      logger.w('watch out');
      logger.e('failed', error: 'boom');
      final lines = tool.console.entries.items.reversed.toList();
      expect([
        for (final l in lines) l.level
      ], [
        PocketLogLevel.debug,
        PocketLogLevel.warning,
        PocketLogLevel.error,
      ]);
      expect(lines.last.message, 'failed\nboom');
    });
  });

  testWidgets('the Console page filters by level', (tester) async {
    tool.console
      ..log('noise', level: PocketLogLevel.debug)
      ..log('real problem', level: PocketLogLevel.error, tag: 'api');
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
    tool.open(feature: PocketLogFeature.console);
    await tester.pumpAndSettle();
    expect(find.textContaining('noise', findRichText: true), findsOneWidget);
    expect(find.textContaining('[api]', findRichText: true), findsOneWidget);

    await tester.tap(find.byTooltip('Minimum level'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('error and above'));
    await tester.pumpAndSettle();
    expect(tool.console.minLevel.value, PocketLogLevel.error);
    expect(find.textContaining('noise', findRichText: true), findsNothing);
    expect(
      find.textContaining('real problem', findRichText: true),
      findsOneWidget,
    );

    tool.console.clear();
    tool.console.log('only noise', level: PocketLogLevel.debug);
    await tester.pumpAndSettle();
    expect(find.text('No lines at error or above'), findsOneWidget);
  });
}
