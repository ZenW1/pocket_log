import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pocket_log/pocket_log.dart';

PocketLogGraphQLOperation? _d(Object? p, [String url = 'https://x/graphql']) =>
    PocketLogGraphQLOperation.detect(p, url);

class _Echo implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
          RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async =>
      ResponseBody.fromString('{"data":{}}', 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });
  @override
  void close({bool force = false}) {}
}

void main() {
  group('detect: passes', () {
    test('named query, operationName, mutation, subscription', () {
      expect(
          _d({'query': 'query GetUser { me { id } }'})!.label, 'query GetUser');
      expect(
          _d({'query': 'query A { a } mutation B { b }', 'operationName': 'B'})!
              .label,
          'mutation B');
      expect(_d({'query': 'subscription OnMsg { msg }'})!.type, 'subscription');
    });

    test('fragment first, comments, anonymous', () {
      expect(
          _d({
            'query': 'fragment F on User { id }\nquery GetUser { me { ...F } }'
          })!
              .label,
          'query GetUser');
      expect(_d({'query': '# query Fake\nmutation Real { x }'})!.label,
          'mutation Real');
      expect(_d({'query': '{ me { id } }'})!.label, 'query (anonymous)');
      expect(_d({'query': 'mutation { x }'})!.label, 'mutation (anonymous)');
    });

    test('batch and GET', () {
      expect(
          _d([
            {'query': 'query A { a }'},
            {'query': 'query B { b }'},
          ])!
              .label,
          'query A +1');
      expect(
          _d(null,
                  'https://x/graphql?query=${Uri.encodeQueryComponent('query Q { a }')}')!
              .label,
          'query Q');
      expect(_d(null, 'https://shop/search?query=shoes'), isNull);
      expect(_d({'query': 'shoes'}), isNull);
      expect(_d(<Object?>[]), isNull);
      expect(_d([1, 2]), isNull);
    });

    test('pathological input is fast', () {
      final sw = Stopwatch()..start();
      _d({'query': 'query ${' ' * 200000}'});
      _d({'query': 'query ' * 50000});
      _d({'query': '#' * 200000});
      _d({'query': '${'{' * 100000}query'});
      expect(sw.elapsedMilliseconds, lessThan(2000));
    });
  });

  group('detect: defects', () {
    test('anonymous query with a field named "query" is not a named op', () {
      // { search { query results } } — `query` is a field here.
      expect(_d({'query': '{ search { query results } }'})!.label,
          'query (anonymous)');
    });

    test('string literal "mutation Evil" does not name the operation', () {
      expect(_d({'query': '{ search(text: "mutation Evil") { id } }'})!.label,
          'query (anonymous)');
    });

    test('search API ?query=query+builder is not GraphQL', () {
      expect(_d(null, 'https://shop.example.com/search?query=query+builder'),
          isNull);
    });
  });

  group('clients', () {
    test('PocketLogHttpClient POST with a JSON body is detected', () async {
      final tool = PocketLog(enabled: true);
      final client = tool.httpClient(
          inner: MockClient((_) async => http.Response('{"data":{}}', 200,
              headers: {'content-type': 'application/json'})));
      await client.post(Uri.parse('https://api.example.com/graphql'),
          headers: {'content-type': 'application/json'},
          body: jsonEncode({
            'query': 'query GetUser { me { id } }',
            'operationName': 'GetUser',
          }));
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.graphQL?.label, 'query GetUser',
          reason: 'payload logged as ${entry.payload.runtimeType}');
    });

    test('Dio POST with a pre-encoded JSON string body is detected', () async {
      final tool = PocketLog(enabled: true);
      final dio = Dio()
        ..httpClientAdapter = _Echo()
        ..interceptors.add(PocketLogDioInterceptor(logger: tool.network));
      await dio.post<dynamic>('https://api.example.com/graphql',
          data: jsonEncode({'query': 'mutation Login { login }'}));
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.graphQL?.label, 'mutation Login');
    });

    test('Dio POST with a Map body is detected', () async {
      final tool = PocketLog(enabled: true);
      final dio = Dio()
        ..httpClientAdapter = _Echo()
        ..interceptors.add(PocketLogDioInterceptor(logger: tool.network));
      await dio.post<dynamic>('https://api.example.com/graphql',
          data: {'query': 'mutation Login { login }'});
      final entry = tool.network.logs.items.single as HttpLogEntry;
      expect(entry.graphQL?.label, 'mutation Login');
    });
  });
}
