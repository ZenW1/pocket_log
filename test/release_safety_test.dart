import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_log/pocket_log.dart';

/// About 4 MB of JSON: 2,000 records of 40 fields.
final _hugeJson = jsonEncode([
  for (var i = 0; i < 2000; i++)
    {for (var j = 0; j < 40; j++) 'field$j': 'value $i $j with some padding'},
]);

class _HugeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(_hugeJson, 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

int _leaves(dynamic value) => switch (value) {
      Map() => value.values.fold(0, (sum, v) => sum + _leaves(v)),
      List() => value.fold(0, (sum, v) => sum + _leaves(v)),
      _ => 1,
    };

class _EchoAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        jsonEncode({'path': options.uri.path}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

Widget _app(PocketLog tool) => MaterialApp(
      builder: (context, child) => PocketLogOverlay(tool: tool, child: child!),
      home: const Scaffold(body: Text('App home')),
    );

void main() {
  group('enabled switch', () {
    test('is on in debug builds, where tests run', () {
      expect(PocketLog().enabled, isTrue);
    });

    test('while off, nothing is recorded', () {
      final tool = PocketLog(enabled: false);
      final entry = tool.network.startHttp(
        method: 'GET',
        url: 'https://api.example.com/me',
        headers: {'Authorization': 'Bearer secret'},
        payload: {'password': 'hunter2'},
      );
      tool.console.log('hello');

      expect(tool.network.logs.length, 0);
      expect(tool.console.entries.length, 0);
      // The entry handed back holds none of the data.
      expect(entry.payload, isEmpty);
      expect(entry.requestHeaders, isEmpty);
      expect(entry.url, isEmpty);
      entry.complete(statusCode: 200, data: '{"token":"x"}');

      tool.network.startSocketRequest(
          event: 'join', payload: {'room': 1}).complete({'ok': true});
      tool.network.logEvent(source: 'push', event: 'hi', data: {'a': 1});
      expect(tool.network.logs.length, 0);
    });

    test('turning it back on resumes recording and keeps old logs', () {
      final tool = PocketLog();
      tool.console.log('one');
      tool.enabled = false;
      tool.console.log('dropped');
      tool.enabled = true;
      tool.console.log('two');
      expect(tool.console.entries.length, 2);
    });

    test('turning it off closes the panel, and open() does nothing', () {
      final tool = PocketLog()..isOpen.value = true;
      tool.enabled = false;
      expect(tool.isOpen.value, isFalse);
      tool.open();
      expect(tool.isOpen.value, isFalse);
    });

    test('the Dio interceptor passes requests straight through', () async {
      final tool = PocketLog(enabled: false);
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = _EchoAdapter()
        ..interceptors.add(tool.dioInterceptor());

      final response = await dio.get<dynamic>('/users');
      expect(response.data, {'path': '/users'});
      expect(tool.network.logs.length, 0);
    });

    testWidgets('the overlay follows the switch at runtime', (tester) async {
      final tool = PocketLog();
      await tester.pumpWidget(_app(tool));
      expect(find.byIcon(Icons.bug_report), findsOneWidget);

      tool.enabled = false;
      await tester.pump();
      expect(find.byIcon(Icons.bug_report), findsNothing);
      expect(find.text('App home'), findsOneWidget);

      tool.enabled = true;
      await tester.pump();
      expect(find.byIcon(Icons.bug_report), findsOneWidget);
    });

    testWidgets('an explicit overlay enabled overrides the switch', (
      tester,
    ) async {
      final tool = PocketLog(enabled: false);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              PocketLogOverlay(tool: tool, enabled: true, child: child!),
          home: const Scaffold(body: Text('App home')),
        ),
      );
      expect(find.byIcon(Icons.bug_report), findsOneWidget);
    });
  });

  group('size limits', () {
    test('redaction is off by default in debug builds', () {
      expect(const PocketLogSanitizer().redact, isFalse);
    });

    test('long text is cut', () {
      const sanitizer = PocketLogSanitizer(maxTextLength: 10);
      final out = sanitizer.text('x' * 25);
      expect(out, startsWith('x' * 10));
      expect(out, contains('15 more characters'));
    });

    test('a JSON string past maxJsonLength is kept as text, not decoded', () {
      const sanitizer = PocketLogSanitizer(maxJsonLength: 20);
      final body = jsonEncode({'items': List.filled(50, 'abc')});
      expect(sanitizer.snapshot(body), isA<String>());
    });

    test('a JSON string longer than maxTextLength is still shown as a tree',
        () {
      const sanitizer = PocketLogSanitizer(redact: true);
      final body = jsonEncode({
        'rows': [
          for (var i = 0; i < 900; i++)
            {'id': i, 'note': 'some text that is long $i', 'token': 'secret'},
        ],
      });
      expect(body.length, greaterThan(sanitizer.maxTextLength));
      final rows = (sanitizer.snapshot(body) as Map)['rows'] as List;
      expect(rows, hasLength(900));
      expect(rows.last, {
        'id': 899,
        'note': 'some text that is long 899',
        'token': '[REDACTED]',
      });
    });

    test('long lists and maps are summarised', () {
      const sanitizer = PocketLogSanitizer(maxItems: 3);
      final list = sanitizer.snapshot(List.generate(10, (i) => i)) as List;
      expect(list, [0, 1, 2, '… 7 more items']);

      final map =
          sanitizer.snapshot({for (var i = 0; i < 5; i++) 'k$i': i}) as Map;
      expect(map.length, 4);
      expect(map['…'], '2 more entries');
    });

    test('a huge response copies a bounded number of values, quickly', () {
      const sanitizer = PocketLogSanitizer();
      final huge = jsonEncode([
        for (var i = 0; i < 200; i++)
          {for (var j = 0; j < 200; j++) 'field$j': 'value $i $j'},
      ]); // 40,000 values, a few megabytes.

      final watch = Stopwatch()..start();
      final copy = sanitizer.snapshot(jsonDecode(huge));
      watch.stop();

      var leaves = 0;
      void count(dynamic v) {
        if (v is Map) {
          v.values.forEach(count);
        } else if (v is List) {
          v.forEach(count);
        } else {
          leaves++;
        }
      }

      count(copy);
      // Each container cut short adds one summary line.
      expect(leaves, lessThanOrEqualTo(sanitizer.maxNodes + 2));
      expect(watch.elapsedMilliseconds, lessThan(1000));
    });
  });

  group('a multi-megabyte response', () {
    test('through Dio: the app gets it whole, the log keeps a capped copy',
        () async {
      expect(_hugeJson.length, greaterThan(3000000));
      final tool = PocketLog();
      final dio = Dio()
        ..httpClientAdapter = _HugeAdapter()
        ..interceptors.add(tool.dioInterceptor());

      final watch = Stopwatch()..start();
      final response = await dio.get<dynamic>('https://a.example.com/big');
      watch.stop();

      expect((response.data as List).length, 2000);
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(_leaves(entry.response), lessThanOrEqualTo(20002));
      expect(entry.toMarkdown().length, lessThan(_hugeJson.length));
      // Generous, for slow CI machines; uncapped this takes several seconds
      // and holds a second copy of the whole body.
      expect(watch.elapsedMilliseconds, lessThan(3000));
    });

    test('through http: the body text is cut, not decoded', () async {
      final tool = PocketLog();
      final client = tool.httpClient(
        inner: MockClient((_) async => http.Response(_hugeJson, 200,
            headers: {'content-type': 'application/json'})),
      );
      final response = await client.get(Uri.parse('https://a.example.com/big'));
      expect(response.body.length, _hugeJson.length);

      final entry = tool.network.logs.items.single as HttpLogEntry;
      // Past maxLoggedBytes (1 MB) only the size is kept.
      expect(entry.response,
          '<${utf8.encode(_hugeJson).length} bytes, not logged>');
    });

    test('a long JSON string is kept as capped text', () {
      final tool = PocketLog();
      tool.network
          .startHttp(method: 'GET', url: 'https://a/x')
          .complete(statusCode: 200, data: _hugeJson);
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.response, isA<String>());
      expect((entry.response as String).length, lessThan(60000));
    });
  });
}
