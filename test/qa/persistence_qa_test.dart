import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/src/export/persistence.dart';

class _SlowStore implements PocketLogStore {
  String? data;
  final gates = <Completer<void>>[];
  int writes = 0;
  @override
  Future<String?> read() async => data;
  @override
  Future<void> write(String data) async {
    writes++;
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    this.data = data;
  }
}

class _ThrowingStore implements PocketLogStore {
  int writes = 0;
  @override
  Future<String?> read() async => throw StateError('read boom');
  @override
  Future<void> write(String data) async {
    writes++;
    throw StateError('write boom');
  }
}

bool _hasLoneSurrogate(String s) {
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    if (c >= 0xD800 && c <= 0xDBFF) {
      if (i + 1 >= s.length) return true;
      final n = s.codeUnitAt(i + 1);
      if (n < 0xDC00 || n > 0xDFFF) return true;
      i++;
    } else if (c >= 0xDC00 && c <= 0xDFFF) {
      return true;
    }
  }
  return false;
}

PocketLogPersistence _p(PocketLog tool, PocketLogStore store,
        {int maxBytes = 1024 * 1024,
        int keepBodyChars = 8000,
        bool keepSimulation = false}) =>
    PocketLogPersistence(
      store: store,
      network: tool.network,
      console: tool.console,
      debounce: const Duration(milliseconds: 1),
      maxBytes: maxBytes,
      keepBodyChars: keepBodyChars,
      keepSimulation: keepSimulation,
    );

List<Map<String, dynamic>> _savedNetwork(String? data) => [
      for (final e in (jsonDecode(data!) as Map)['network'] as List)
        Map<String, dynamic>.from(e as Map),
    ];

void main() {
  test('one oversize newest entry must not wipe all older entries', () async {
    final tool = PocketLog(enabled: true);
    final store = PocketLogMemoryStore();
    final p = _p(tool, store, maxBytes: 20000, keepBodyChars: 100);
    await p.start();
    for (var i = 0; i < 5; i++) {
      tool.network
          .startHttp(method: 'GET', url: 'https://a.example.com/small$i')
          .complete(statusCode: 200, data: {'i': i});
    }
    // A large JSON list of short strings: keepBodyChars cannot shrink it.
    tool.network
        .startHttp(method: 'GET', url: 'https://a.example.com/huge')
        .complete(
            statusCode: 200, data: [for (var i = 0; i < 900; i++) 'x' * 90]);
    await p.flush();
    final urls = [for (final e in _savedNetwork(store.data)) e['url']];
    // Expected: the five small entries survive (the huge one is skipped).
    expect(urls, contains('https://a.example.com/small4'));
    await p.stop();
  });

  test('truncation must not split a surrogate pair (valid UTF-16 saved)',
      () async {
    final tool = PocketLog(enabled: true);
    final store = PocketLogMemoryStore();
    final p = _p(tool, store, keepBodyChars: 5);
    await p.start();
    // 'abcd' + emoji: char index 5 falls between the two halves of the emoji.
    tool.network
        .startHttp(method: 'GET', url: 'https://a.example.com/u')
        .complete(statusCode: 200, data: 'abcd\u{1F600}tail-tail-tail');
    await p.flush();
    final saved = _savedNetwork(store.data).single['response'] as String;
    expect(saved, contains('truncated'));
    expect(_hasLoneSurrogate(saved), isFalse,
        reason: saved.codeUnits.toString());
    // What a file store writes: UTF-8 bytes. A lone surrogate becomes U+FFFD.
    final roundTrip = utf8.decode(utf8.encode(store.data!));
    expect(roundTrip, store.data);
    await p.stop();
  });

  test('stop() waits for the in-flight write and the pending change', () async {
    final tool = PocketLog(enabled: true);
    final store = _SlowStore();
    final p = _p(tool, store);
    await p.start();
    tool.console.log('first');
    final first = p.flush(); // write #1 in flight, blocked on gate
    await Future<void>.delayed(Duration.zero);
    expect(store.gates, hasLength(1));
    tool.console.log('second'); // marks dirty while writing
    var stopped = false;
    final stopping = p.stop().then((_) => stopped = true);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    // stop() promised "Writes what is pending first": it must not have
    // completed while 'second' was never written.
    final completedEarly = stopped;
    store.gates.first.complete();
    await Future<void>.delayed(Duration.zero);
    for (final g in store.gates.skip(1)) {
      g.complete();
    }
    await first;
    await stopping;
    expect(completedEarly, isFalse,
        reason: 'stop() resolved before the pending write finished');
  });

  test('one malformed console line must not discard the whole restore',
      () async {
    final tool = PocketLog(enabled: true);
    final store = PocketLogMemoryStore(jsonEncode({
      'format': 'pocket_log',
      'version': 1,
      'network': [
        {
          'type': 'http',
          'method': 'GET',
          'url': 'https://a.example.com/kept',
          'sentAt': DateTime(2024).toIso8601String(),
        },
      ],
      'console': [
        {'message': 'ok', 'createdAt': DateTime(2024).toIso8601String()},
        {'message': 42, 'createdAt': DateTime(2024).toIso8601String()},
      ],
    }));
    final p = _p(tool, store);
    await p.start();
    expect(tool.network.logs.length, 1,
        reason: 'a bad console line wiped the network restore');
    expect(tool.console.entries.length, greaterThanOrEqualTo(1));
    await p.stop();
  });

  test('restored ids never collide with new ones', () async {
    final tool = PocketLog(enabled: true);
    final saved = PocketLog(enabled: true);
    for (var i = 0; i < 3; i++) {
      saved.network
          .startHttp(method: 'GET', url: 'https://a.example.com/$i')
          .complete(statusCode: 200);
    }
    final store = PocketLogMemoryStore();
    final p0 = _p(saved, store);
    await p0.start();
    saved.console.log('x');
    await p0.flush();
    await p0.stop();

    tool.network.startHttp(method: 'GET', url: 'https://live/0');
    final p = _p(tool, store);
    await p.start();
    for (var i = 0; i < 3; i++) {
      tool.network.startHttp(method: 'GET', url: 'https://live/${i + 1}');
    }
    final ids = [for (final e in tool.network.logs.items) e.id];
    expect(ids.toSet().length, ids.length);
    expect(tool.network.logs.items.where((e) => e.restored).length, 3);
    await p.stop();
  });

  test('urgent save after fail() on a finished entry writes the fresh entry',
      () async {
    final tool = PocketLog(enabled: true);
    final store = PocketLogMemoryStore();
    final p = _p(tool, store);
    await p.start();
    final e = tool.network.startHttp(method: 'GET', url: 'https://a/x');
    await p.flush();
    expect(_savedNetwork(store.data).single.containsKey('statusCode'), false);
    e.complete(statusCode: 201, data: {'ok': 1});
    await p.flush();
    expect(_savedNetwork(store.data).single['statusCode'], 201);
    final count = p.encodeCount;
    tool.console.log('more');
    await p.flush();
    expect(p.encodeCount, count + 1, reason: 'finished entry is cached');
    // A later fail() on an already finished entry also invalidates.
    e.fail('late');
    await p.flush();
    expect(_savedNetwork(store.data).single['error'], 'late');
    await p.stop();
  });

  test('throwing store on read and write does not break the app', () async {
    final tool = PocketLog(enabled: true);
    final store = _ThrowingStore();
    final p = _p(tool, store);
    await p.start();
    tool.console.log('x', isError: true);
    await p.flush();
    tool.console.log('y', isError: true);
    await p.flush();
    expect(store.writes, 2);
    await p.stop();
  });

  for (final bad in [
    'not json',
    '[]',
    '{"network": {"a": 1}}',
    '{"network": [1, "x", null, {"type": "weird"}], "console": "x"}',
    '{"network":[{"type":"http","url":5}]}',
    '{"net',
  ]) {
    test('foreign/corrupt saved text is ignored: $bad', () async {
      final tool = PocketLog(enabled: true);
      final p = _p(tool, PocketLogMemoryStore(bad));
      await p.start();
      expect(tool.network.logs.length, 0);
      await p.stop();
    });
  }

  test('pre-levels console lines restore with isError -> error', () async {
    final tool = PocketLog(enabled: true);
    final p = _p(
        tool,
        PocketLogMemoryStore(jsonEncode({
          'console': [
            {
              'message': 'a',
              'createdAt': '2024-01-01T00:00:00.000',
              'isError': true
            },
            {'message': 'b', 'createdAt': '2024-01-01T00:00:00.000'},
          ],
        })));
    await p.start();
    expect([for (final e in tool.console.entries.items) e.level],
        [PocketLogLevel.error, PocketLogLevel.info]);
    await p.stop();
  });

  test('maxBytes is honoured in UTF-8 bytes for non-ASCII text', () async {
    final tool = PocketLog(enabled: true);
    final store = PocketLogMemoryStore();
    final p = _p(tool, store, maxBytes: 4000, keepBodyChars: 100000);
    await p.start();
    for (var i = 0; i < 50; i++) {
      tool.console.log('日本語のログ' * 10);
    }
    await p.flush();
    expect(utf8.encode(store.data!).length, lessThanOrEqualTo(4000),
        reason: 'maxBytes counts UTF-16 code units, not bytes');
    await p.stop();
  });

  test('keepSimulation round trip and rules saved within maxBytes', () async {
    final tool = PocketLog(enabled: true);
    final store = PocketLogMemoryStore();
    final p = _p(tool, store, keepSimulation: true, maxBytes: 3000);
    await p.start();
    tool.network.simulator.offline.value = true;
    tool.network.simulator.rules.add(PocketLogSimulationRule(
        pattern: '/x', statusCode: 200, body: 'z' * 2000));
    tool.network.simulator.rules.add(const PocketLogSimulationRule(
        pattern: '/y', statusCode: 500, body: {'a': 1}, enabled: false));
    tool.console.log('c' * 1500);
    await p.flush();
    final json = jsonDecode(store.data!) as Map;
    expect(json.containsKey('offline'), isFalse);
    await p.stop();

    final next = PocketLog(enabled: true);
    final p2 = _p(next, store, keepSimulation: true);
    await p2.start();
    expect(next.network.simulator.rules.length, 2);
    expect(next.network.simulator.offline.value, isFalse);
    expect(next.network.simulator.rules[1].body, {'a': 1});
    await p2.stop();
    expect(store.data!.length, lessThanOrEqualTo(3000),
        reason: 'simulation rules are written outside the maxBytes budget');
  });

  test('calling persistTo again (to change options) does not duplicate the log',
      () async {
    final tool = PocketLog(enabled: true);
    final store = PocketLogMemoryStore();
    await tool.persistTo(store, keepSimulation: true);
    tool.network
        .startHttp(method: 'GET', url: 'https://a.example.com/1')
        .complete(statusCode: 200);
    tool.console.log('line');
    tool.network.simulator.rules
        .add(const PocketLogSimulationRule(pattern: '/a', statusCode: 500));
    await tool.flushLogs();
    await tool.persistTo(store, keepSimulation: true, maxBytes: 2 << 20);
    expect([
      tool.network.logs.length,
      tool.console.entries.length,
      tool.network.simulator.rules.length,
    ], [
      1,
      1,
      1
    ], reason: '[network, console, rules] after a 2nd persistTo');
    await tool.stopPersisting();
  });
}
