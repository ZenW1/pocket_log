import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';

void main() {
  late PocketLog tool;

  setUp(() => tool = PocketLog());

  List<String> events() => [
        for (final e in tool.network.logs.items) (e as EventLogEntry).event,
      ];

  test('incoming messages pass through unchanged and are logged', () async {
    final source = StreamController<Map<String, Object>>();
    final logged = tool.network.logIncoming(
      source.stream,
      source: 'chat',
      baseUrl: 'wss://chat.example.com',
      describe: (message) => message['type']! as String,
    );
    final received = <Map<String, Object>>[];
    final errors = <Object>[];
    final done = Completer<void>();
    logged.listen(received.add, onError: errors.add, onDone: done.complete);

    source
      ..add({'type': 'hello', 'n': 1})
      ..addError(StateError('dropped'))
      ..add({'type': 'bye', 'n': 2});
    await source.close();
    await done.future;

    expect(received, [
      {'type': 'hello', 'n': 1},
      {'type': 'bye', 'n': 2},
    ]);
    expect(errors.single, isA<StateError>());
    expect(events(), ['hello', 'error', 'bye', 'closed']);
    final first = tool.network.logs.items.first as EventLogEntry;
    expect(first.source, 'chat');
    expect(first.baseUrl, 'wss://chat.example.com');
    expect(first.data, {'type': 'hello', 'n': 1});
  });

  test('a broadcast stream stays broadcast', () {
    final source = StreamController<int>.broadcast();
    final logged = tool.network.logIncoming(source.stream, source: 's');
    expect(logged.isBroadcast, isTrue);
    logged.listen((_) {});
    logged.listen((_) {});
    source.close();
  });

  test('a throwing describe falls back to the default name', () async {
    final logged = tool.network.logIncoming(
      Stream.fromIterable([1]),
      source: 's',
      describe: (_) => throw StateError('oops'),
    );
    await logged.drain<void>();
    expect(events(), ['received', 'closed']);
  });

  test('outgoing messages are logged, then sent', () async {
    final target = StreamController<String>();
    final sent = <String>[];
    target.stream.listen(sent.add);
    final sink = tool.network.logOutgoing(target.sink, source: 'chat');

    sink.add('one');
    await sink.addStream(Stream.fromIterable(['two', 'three']));
    await sink.close();
    await Future<void>.delayed(Duration.zero);

    expect(sent, ['one', 'two', 'three']);
    expect(events(), ['sent', 'sent', 'sent']);
  });

  test('while disabled, messages flow and nothing is logged', () async {
    tool.enabled = false;
    final values = await tool.network
        .logIncoming(Stream.fromIterable([1, 2]), source: 's')
        .toList();
    expect(values, [1, 2]);
    final target = StreamController<int>();
    final got = <int>[];
    target.stream.listen(got.add);
    tool.network.logOutgoing(target.sink, source: 's').add(3);
    await Future<void>.delayed(Duration.zero);
    expect(got, [3]);
    expect(tool.network.logs.length, 0);
  });
}
