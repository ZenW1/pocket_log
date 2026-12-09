import 'dart:convert';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/src/export/persistence.dart';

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

    test('restored entries get new numbers, never reused', () async {
      final store = PocketLogMemoryStore();
      await tool.persistTo(store);
      tool.console.log('x');
      await tool.flushLogs();

      final next = PocketLog();
      next.network.startHttp(method: 'GET', url: 'https://a/early');
      await next.persistTo(store);
      next.network.startHttp(method: 'GET', url: 'https://a/later');
      final ids = [for (final e in next.network.logs.items) e.id];
      expect(ids.toSet().length, ids.length, reason: 'ids: $ids');
      expect(next.network.logs.items.last.id, greaterThan(ids.first));
    });

    test('a save encodes only what changed', () async {
      final store = PocketLogMemoryStore();
      final persistence = PocketLogPersistence(
        store: store,
        network: tool.network,
        console: tool.console,
      );
      await persistence.start();
      tool.console.log('one');
      await persistence.flush();
      final first = persistence.encodeCount;
      expect(first, 7, reason: '4 entries and 3 lines');

      tool.console.log('two');
      await persistence.flush();
      expect(persistence.encodeCount - first, 1);

      // An entry that completes is encoded again.
      final pending = tool.network.startHttp(method: 'GET', url: 'https://a/p');
      await persistence.flush();
      final before = persistence.encodeCount;
      pending.complete(statusCode: 200, data: {'late': true});
      await persistence.flush();
      expect(persistence.encodeCount - before, 1);
      final saved = jsonDecode(store.data!) as Map<String, dynamic>;
      expect((saved['network'] as List).last['response'], {'late': true});
      await persistence.stop();
    });

    test('a big log saves fast and within maxBytes, newest kept', () async {
      final big = PocketLog();
      final body = 'x' * 50000;
      for (var i = 0; i < 200; i++) {
        big.network
            .startHttp(method: 'GET', url: 'https://a/$i')
            .complete(statusCode: 200, data: body);
      }
      final store = PocketLogMemoryStore();
      await big.persistTo(store, maxBytes: 1024 * 1024);
      big.console.log('go');

      final watch = Stopwatch()..start();
      await big.flushLogs();
      final firstSave = watch.elapsedMilliseconds;
      expect(store.data!.length, lessThanOrEqualTo(1024 * 1024));
      final saved = jsonDecode(store.data!) as Map<String, dynamic>;
      final urls = [for (final e in saved['network'] as List) e['url']];
      expect(urls.last, 'https://a/199');
      expect(urls.length, lessThan(200));

      watch.reset();
      big.console.log('again');
      await big.flushLogs();
      expect(watch.elapsedMilliseconds, lessThan(firstSave + 50));
      expect(watch.elapsedMilliseconds, lessThan(100));
      await big.stopPersisting();
    });

    test('long bodies are cut in the save, not in memory', () async {
      final store = PocketLogMemoryStore();
      await tool.persistTo(store, keepBodyChars: 10);
      final entry = tool.network.startHttp(method: 'GET', url: 'https://a/b')
        ..complete(statusCode: 200, data: 'y' * 30);
      await tool.flushLogs();
      expect(entry.response, 'y' * 30);
      final saved = jsonDecode(store.data!) as Map<String, dynamic>;
      expect(
        (saved['network'] as List).last['response'],
        '${'y' * 10}…[truncated 20 chars]',
      );
      await tool.stopPersisting();
    });

    test('one write at a time, and the last change is never lost', () async {
      final store = _SlowStore();
      await tool.persistTo(store);
      tool.console.log('a');
      final first = tool.flushLogs();
      tool.console.log('b');
      final second = tool.flushLogs();
      await Future.wait([first, second]);
      await tool.flushLogs();
      expect(store.maxConcurrent, 1);
      final saved = jsonDecode(store.data!) as Map<String, dynamic>;
      expect((saved['console'] as List).first['message'], 'b');
      await tool.stopPersisting();
    });

    test('a version 1 save from before this change still restores', () async {
      const old =
          '{"format":"pocket_log","version":1,"savedAt":"2026-01-01T00:00:00.000",'
          '"network":[{"type":"http","id":3,"method":"GET","url":"https://a/old",'
          '"sentAt":"2026-01-01T00:00:00.000","statusCode":200,'
          '"receivedAt":"2026-01-01T00:00:00.250"}],'
          '"console":[{"message":"old line","createdAt":"2026-01-01T00:00:00.000","isError":true}]}';
      final next = PocketLog();
      await next.persistTo(PocketLogMemoryStore(old));
      final entry = next.network.logs.items.single as HttpLogEntry;
      expect(entry.url, 'https://a/old');
      expect(entry.duration, const Duration(milliseconds: 250));
      expect(next.console.entries.items.single.isError, isTrue);
      await next.stopPersisting();
    });

    test('an unreadable save is ignored', () async {
      final next = PocketLog();
      await next.persistTo(PocketLogMemoryStore('not json'));
      expect(next.network.logs.length, 0);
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

/// A store whose writes take a while, recording how many overlap.
class _SlowStore extends PocketLogMemoryStore {
  int _running = 0;
  int maxConcurrent = 0;

  @override
  Future<void> write(String data) async {
    _running++;
    if (_running > maxConcurrent) maxConcurrent = _running;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await super.write(data);
    _running--;
  }
}
