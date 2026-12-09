import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/pocket_log_io.dart';

void _fill(PocketLog tool) {
  tool.network.startHttp(
    method: 'POST',
    url: 'https://api.example.com/login?next=home',
    baseUrl: 'https://api.example.com',
    headers: {'content-type': 'application/json'},
    payload: {'user': 'sam'},
  ).complete(
    statusCode: 200,
    headers: {
      'content-type': ['application/json'],
    },
    data: '{"token":"abc"}',
  );
  tool.network.startHttp(method: 'GET', url: 'https://api.example.com/x')
    ..simulation = 'fake 503'
    ..fail('boom', statusCode: 503);
  tool.network.startSocketRequest(
      event: 'join', payload: {'room': 1}).complete({'ok': true});
  tool.network.logEvent(source: 'FCM', event: 'push', data: {'id': 7});
  tool.console
    ..log('started')
    ..log('it broke', isError: true);
}

void main() {
  late PocketLog tool;

  setUp(() {
    tool = PocketLog();
    _fill(tool);
  });

  group('export', () {
    test('HAR holds the HTTP entries in HAR 1.2 shape', () {
      final file = tool.exportHar();
      expect(file.name, endsWith('.har'));
      final har = jsonDecode(file.content) as Map<String, dynamic>;
      final log = har['log'] as Map<String, dynamic>;
      expect(log['version'], '1.2');
      final entries = log['entries'] as List;
      expect(entries.length, 2, reason: 'sockets and events are left out');

      final login = entries.first as Map<String, dynamic>;
      final request = login['request'] as Map<String, dynamic>;
      expect(request['method'], 'POST');
      expect(request['queryString'], [
        {'name': 'next', 'value': 'home'},
      ]);
      expect(
          jsonDecode(request['postData']['text'] as String), {'user': 'sam'});
      final response = login['response'] as Map<String, dynamic>;
      expect(response['status'], 200);
      expect(response['headers'], [
        {'name': 'content-type', 'value': 'application/json'},
      ]);
      expect(
          jsonDecode(response['content']['text'] as String), {'token': 'abc'});
      expect(login['startedDateTime'], endsWith('Z'));

      final failed = entries.last as Map<String, dynamic>;
      expect(failed['response']['status'], 503);
      expect(failed['_simulation'], 'fake 503');
    });

    test('JSON holds everything and reads back', () {
      final file = tool.exportJson();
      final json = jsonDecode(file.content) as Map<String, dynamic>;
      expect(json['format'], 'pocket_log');
      final network = json['network'] as List;
      expect(network.length, 4);
      expect((json['console'] as List).length, 2);

      final back = [
        for (final item in network)
          NetworkLogEntry.fromJson(item as Map<String, dynamic>),
      ];
      final http = back.first as HttpLogEntry;
      final original = tool.network.logs.items.first as HttpLogEntry;
      expect(http.restored, isTrue);
      expect(http.url, original.url);
      expect(http.statusCode, 200);
      expect(http.response, {'token': 'abc'});
      expect(http.sentAt, original.sentAt);
      expect(http.duration, original.duration);
      expect(back[1].error, 'boom');
      expect((back[1] as HttpLogEntry).simulation, 'fake 503');
      expect((back[2] as SocketRequestLogEntry).response, {'ok': true});
      expect((back[3] as EventLogEntry).data, {'id': 7});
    });

    test('an unknown type is a FormatException', () {
      expect(
        () => NetworkLogEntry.fromJson({'type': 'carrier pigeon'}),
        throwsFormatException,
      );
    });
  });

  group('persistTo', () {
    test('saves, and a new session restores, marked as restored', () async {
      final store = PocketLogMemoryStore();
      await tool.persistTo(store);
      await tool.flushLogs();
      // Nothing changed since persistTo started, so nothing was written yet.
      expect(store.writes, 0);

      tool.console.log('one more');
      await tool.flushLogs();
      expect(store.writes, 1);

      final next = PocketLog();
      next.console.log('new session');
      await next.persistTo(store);
      expect(next.network.logs.length, 4);
      expect(next.network.logs.items.every((e) => e.restored), isTrue);
      expect(next.console.entries.items.first.message, 'new session');
      expect(next.console.entries.items.first.restored, isFalse);
      expect(next.console.entries.items.last.restored, isTrue);
      expect(next.console.entries.length, 4);
    });

    test('writes after a debounce, and at once after an error', () async {
      final store = PocketLogMemoryStore();
      await tool.persistTo(store);

      tool.console.log('quiet');
      await Future<void>.delayed(Duration.zero);
      expect(store.writes, 0);

      tool.console.log('crash coming', isError: true);
      await Future<void>.delayed(Duration.zero);
      expect(store.writes, 1);

      tool.network.startHttp(method: 'GET', url: 'https://a/x').complete(
            statusCode: 500,
          );
      await Future<void>.delayed(Duration.zero);
      expect(store.writes, 2);

      tool.console.log('later');
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(store.writes, 3);
      await tool.stopPersisting();
    });

    test('keeps only the newest entries', () async {
      final store = PocketLogMemoryStore();
      await tool.persistTo(store, keepNetwork: 1, keepConsole: 1);
      tool.console.log('newest');
      await tool.flushLogs();
      final saved = jsonDecode(store.data!) as Map<String, dynamic>;
      expect((saved['network'] as List).single['type'], 'event');
      expect((saved['console'] as List).single['message'], 'newest');
    });

    test('an unreadable save is ignored', () async {
      final next = PocketLog();
      await next.persistTo(PocketLogMemoryStore('not json'));
      expect(next.network.logs.length, 0);
    });

    test('PocketLogFileStore writes and reads a real file', () async {
      final dir = await Directory.systemTemp.createTemp('pocket_log_test');
      addTearDown(() => dir.delete(recursive: true));
      final store = PocketLogFileStore('${dir.path}/nested/log.json');
      expect(await store.read(), isNull);

      await tool.persistTo(store);
      tool.console.log('to disk');
      await tool.flushLogs();
      await tool.stopPersisting();
      expect(File('${dir.path}/nested/log.json.tmp').existsSync(), isFalse);

      final next = PocketLog();
      await next.persistTo(store);
      expect(next.network.logs.length, 4);
      await next.stopPersisting();
    });
  });

  testWidgets('the Export menu copies HAR, and shares when onExport is set', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    PocketLogExportFile? shared;
    tool.onExport = (file) async => shared = file;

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

    await tester.tap(find.byTooltip('Export'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy as HAR'));
    await tester.pumpAndSettle();
    expect(jsonDecode(copied!)['log']['version'], '1.2');

    await tester.tap(find.byTooltip('Export'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share as JSON…'));
    await tester.pumpAndSettle();
    expect(shared!.name, endsWith('.json'));
  });
}
