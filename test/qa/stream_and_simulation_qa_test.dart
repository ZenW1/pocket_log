import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_log/pocket_log.dart';

class _Server implements HttpClientAdapter {
  int calls = 0;
  @override
  Future<ResponseBody> fetch(
      RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    calls++;
    return ResponseBody.fromString('{"real":true}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

List<String> _events(PocketLog tool) => [
      for (final e in tool.network.logs.items) (e as EventLogEntry).event,
    ];

void main() {
  group('logIncoming', () {
    test('broadcast stream with two listeners logs each message once',
        () async {
      final tool = PocketLog(enabled: true);
      final source = StreamController<String>.broadcast();
      final logged = tool.network.logIncoming(source.stream, source: 'ws');
      expect(logged.isBroadcast, isTrue);
      final a = <String>[], b = <String>[];
      logged.listen(a.add);
      logged.listen(b.add);
      source.add('hello');
      await source.close();
      await pumpEventQueue();
      expect(a, ['hello']);
      expect(b, ['hello']);
      expect(_events(tool), ['received', 'closed'],
          reason: 'each listener re-runs the logging handlers');
    });

    test('single-subscription semantics, pause and cancel propagate', () async {
      final tool = PocketLog(enabled: true);
      var cancelled = false;
      var paused = false;
      final source = StreamController<int>(
          onCancel: () => cancelled = true, onPause: () => paused = true);
      final logged = tool.network.logIncoming(source.stream, source: 's');
      expect(logged.isBroadcast, isFalse);
      final sub = logged.listen((_) {});
      expect(() => logged.listen((_) {}), throwsStateError);
      sub.pause();
      await pumpEventQueue();
      expect(paused, isTrue);
      await sub.cancel();
      expect(cancelled, isTrue);
      expect(_events(tool), isEmpty, reason: 'no "closed" on cancel');
    });

    test('describe that throws falls back; disabled logs nothing', () async {
      final tool = PocketLog(enabled: true);
      final source = StreamController<int>();
      final out = <int>[];
      tool.network
          .logIncoming<int>(source.stream,
              source: 's', describe: (_) => throw StateError('x'))
          .listen(out.add, onError: (_) {});
      source.add(1);
      await pumpEventQueue();
      expect(_events(tool), ['received']);
      tool.enabled = false;
      source
        ..add(2)
        ..addError('e');
      await source.close().catchError((_) {});
      await pumpEventQueue();
      expect(out, [1, 2]);
      expect(_events(tool), ['received']);
    });
  });

  group('logOutgoing', () {
    test('add, addStream logged; close while addStream active', () async {
      final tool = PocketLog(enabled: true);
      final inner = StreamController<String>();
      final got = <String>[];
      inner.stream.listen(got.add);
      final sink = tool.network.logOutgoing<String>(inner.sink, source: 'ws');
      sink.add('a');
      final feeder = StreamController<String>();
      final adding = sink.addStream(feeder.stream);
      feeder.add('b');
      await pumpEventQueue();
      // Closing the underlying sink while addStream is active is a
      // StateError in dart:async; it must surface as a failed future,
      // not a synchronous throw or an uncaught zone error.
      Object? error;
      try {
        await sink.close();
      } catch (e) {
        error = e;
      }
      expect(error, isA<StateError>());
      await feeder.close();
      await adding;
      await sink.close();
      expect(got, ['a', 'b']);
      expect(_events(tool), ['sent', 'sent']);
    });
  });

  group('simulation bodies', () {
    test('encodedBody / contentType', () {
      String enc(Object? b) =>
          PocketLogSimulation(statusCode: 200, body: b).encodedBody;
      expect(enc(null), contains('Simulated by PocketLog'));
      expect(enc(''), '');
      expect(enc('42'), '42');
      expect(const PocketLogSimulation(statusCode: 200, body: '42').contentType,
          startsWith('text/plain'));
      expect(enc(42), '42');
      expect(const PocketLogSimulation(statusCode: 200, body: 42).contentType,
          'application/json');
      expect(enc({'é': '😀'}), jsonEncode({'é': '😀'}));
    });

    test('http: unicode text body arrives intact with charset', () async {
      final tool = PocketLog(enabled: true);
      final client = tool.httpClient(
          inner: MockClient((_) async => http.Response('real', 200)));
      tool.network.simulator.rules.add(const PocketLogSimulationRule(
          pattern: '/t', statusCode: 418, body: 'héllo 😀'));
      final r = await client.get(Uri.parse('https://a.example.com/t'));
      expect(r.statusCode, 418);
      expect(r.body, 'héllo 😀');
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.response, 'héllo 😀');
      expect(entry.simulation, 'fake 418');
    });

    test('dio: JSON body with ResponseType.plain gives a String', () async {
      final tool = PocketLog(enabled: true);
      final server = _Server();
      final dio = Dio()
        ..httpClientAdapter = server
        ..interceptors.add(PocketLogDioInterceptor(logger: tool.network));
      tool.network.simulator.rules.add(const PocketLogSimulationRule(
          pattern: '/j', statusCode: 200, body: {'a': 1}));
      final r = await dio.get<String>('https://a.example.com/j',
          options: Options(responseType: ResponseType.plain));
      expect(server.calls, 0);
      expect(r.data, '{"a":1}');
    });

    test('dio: text body with default ResponseType.json and status 500',
        () async {
      final tool = PocketLog(enabled: true);
      final dio = Dio()
        ..httpClientAdapter = _Server()
        ..interceptors.add(PocketLogDioInterceptor(logger: tool.network));
      tool.network.simulator.rules.add(const PocketLogSimulationRule(
          pattern: '/e', statusCode: 500, body: 'oops'));
      try {
        await dio.get<dynamic>('https://a.example.com/e');
        fail('should throw');
      } on DioException catch (e) {
        expect(e.response?.data, 'oops');
        expect(e.response?.headers.value('content-type'),
            startsWith('text/plain'));
      }
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.statusCode, 500);
      expect(entry.response, 'oops');
    });

    test('rule toJson/fromJson/copyWith', () {
      const rule = PocketLogSimulationRule(
          pattern: '/x', method: 'POST', statusCode: 503, body: 'down');
      expect(PocketLogSimulationRule.fromJson(rule.toJson()).toJson(),
          rule.toJson());
      // Documented: null keeps a field; clearing needs a new rule.
      final copy = rule.copyWith(method: null, enabled: false);
      expect(copy.method, 'POST');
      expect(copy.enabled, isFalse);
      expect(copy.body, 'down');
    });

    test('active flips with enabled rules, offline and delay', () {
      final sim = PocketLog(enabled: true).network.simulator;
      expect(sim.active.value, isFalse);
      sim.rules.add(const PocketLogSimulationRule(enabled: false));
      expect(sim.active.value, isFalse);
      sim.rules.add(const PocketLogSimulationRule(pattern: '/a'));
      expect(sim.active.value, isTrue);
      sim.reset();
      expect(sim.active.value, isFalse);
      sim.delay.value = const Duration(milliseconds: 1);
      expect(sim.active.value, isTrue);
    });
  });
}
