import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';

PocketLogGraphQLOperation? _detect(Object? body,
        [String url = 'https://a/graphql']) =>
    PocketLogGraphQLOperation.detect(body, url);

void main() {
  group('PocketLogGraphQLOperation.detect', () {
    test('a named query', () {
      final op = _detect(
          {'query': 'query GetUser(\$id: ID!) { user(id: \$id) { id } }'})!;
      expect(op.type, 'query');
      expect(op.name, 'GetUser');
      expect(op.label, 'query GetUser');
    });

    test('operationName picks among several operations', () {
      final op = _detect({
        'query': 'query A { a } mutation Login { login }',
        'operationName': 'Login',
      })!;
      expect(op.label, 'mutation Login');
    });

    test('comments and fragments before the operation', () {
      final op = _detect({
        'query': '# query NotThis\nfragment F on User { id }\n'
            'subscription OnMessage { message { ...F } }',
      })!;
      expect(op.label, 'subscription OnMessage');
    });

    test('anonymous shorthand and anonymous mutation', () {
      expect(_detect({'query': '{ me { id } }'})!.label, 'query (anonymous)');
      expect(_detect({'query': 'mutation { logout }'})!.label,
          'mutation (anonymous)');
    });

    test('a batch shows the first and how many more', () {
      final op = _detect([
        {'query': 'query First { a }'},
        {'query': 'query Second { b }'},
        {'query': 'query Third { c }'},
      ])!;
      expect(op.label, 'query First +2');
      expect(op.batchSize, 3);
    });

    test('GET with the query in the URL', () {
      final url = Uri.https('a.example.com', '/graphql', {
        'query': 'query Feed { posts { id } }',
      }).toString();
      expect(_detect(null, url)!.label, 'query Feed');
    });

    test('not GraphQL', () {
      expect(_detect({'user': 'sam'}), isNull);
      expect(_detect({'query': 42}), isNull);
      expect(_detect('plain text'), isNull);
      expect(_detect(null), isNull);
      expect(_detect({'query': 'search terms'}), isNull);
    });
  });

  group('in the log', () {
    late PocketLog tool;

    HttpLogEntry post(String query) => tool.network.startHttp(
          method: 'POST',
          url: 'https://api.example.com/graphql',
          baseUrl: 'https://api.example.com',
          payload: {'query': query},
        );

    setUp(() => tool = PocketLog());

    test('title, search and Markdown name the operation', () {
      final entry = post('query GetUser { user { id } }');
      expect(entry.title, 'GraphQL query GetUser');
      expect(entry.matches('getuser'), isTrue);
      expect(entry.matches('/graphql'), isTrue);
      expect(entry.toMarkdown(), contains('GraphQL: **query GetUser**'));
    });

    test('hiding one operation keeps the others', () {
      final getUser = post('query GetUser { user { id } }');
      final login = post('mutation Login { login }');
      expect(getUser.key, isNot(login.key));
      tool.network.hide(getUser.key);
      expect(tool.network.visibleLogs, [login]);
    });

    test('a JSON string body works, and so does a restored entry', () {
      final entry = tool.network.startHttp(
        method: 'POST',
        url: 'https://api.example.com/graphql',
        payload: '{"query":"query FromString { a }"}',
      );
      expect(entry.graphQL!.name, 'FromString');
      final restored = NetworkLogEntry.fromJson(entry.toJson()) as HttpLogEntry;
      expect(restored.graphQL!.label, 'query FromString');
    });

    test('a plain REST call is unchanged', () {
      final entry = tool.network
          .startHttp(method: 'GET', url: 'https://api.example.com/users');
      expect(entry.graphQL, isNull);
      expect(entry.title, '[GET] https://api.example.com/users');
      expect(entry.key.name, '/users');
    });
  });

  group('edge cases', () {
    PocketLogGraphQLOperation? detect(Object? payload) =>
        PocketLogGraphQLOperation.detect(payload, 'https://x.dev/graphql');

    test('a persisted query is named from operationName', () {
      expect(
        detect({
          'operationName': 'GetUser',
          'extensions': {
            'persistedQuery': {'version': 1, 'sha256Hash': 'abc'},
          },
        })?.label,
        'query GetUser',
      );
      expect(detect({'operationName': 'GetUser'}), isNull);
    });

    test('block strings and escaped quotes are skipped', () {
      expect(
        detect({
          'query': 'mutation Save { save(note: """query Evil { }""", '
              'title: "a \\" mutation Bad {") { id } }',
        })?.label,
        'mutation Save',
      );
    });

    test('unclosed text does not throw', () {
      expect(detect({'query': 'query Open { a(b: "unterminated'}), isNotNull);
      expect(detect({'query': '"""never closed'}), isNull);
    });
  });
}
