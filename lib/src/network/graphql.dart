import 'package:flutter/foundation.dart';

/// The GraphQL operation a request carries, so the log can say `GetUser`
/// instead of `POST /graphql` for every call.
///
/// Read it from [HttpLogEntry.graphQL]:
///
/// ```dart
/// final op = entry.graphQL;
/// if (op != null) print('${op.type} ${op.name}'); // query GetUser
/// ```
@immutable
class PocketLogGraphQLOperation {
  /// An operation of [type] named [name]; [batchSize] counts the operations
  /// sent together in one request.
  const PocketLogGraphQLOperation({
    required this.type,
    this.name,
    this.batchSize = 1,
  });

  /// `query`, `mutation` or `subscription`.
  final String type;

  /// The operation's name, or `null` for an anonymous one.
  final String? name;

  /// How many operations the request sent in a batch; 1 for most.
  final int batchSize;

  /// `query GetUser`, `mutation (anonymous)`, or `query GetUser +2` for a
  /// batch of three.
  String get label =>
      '$type ${name ?? '(anonymous)'}${batchSize > 1 ? ' +${batchSize - 1}' : ''}';

  static final _named = RegExp(
    r'\b(query|mutation|subscription)\s+([_A-Za-z][_0-9A-Za-z]*)',
  );
  static final _anonymous = RegExp(r'^\s*(query|mutation|subscription)\b');
  static final _comment = RegExp(r'#[^\n]*');

  /// The operation in a request with [payload] as its body and [url], or
  /// `null` when it is not a GraphQL request.
  ///
  /// Understands a JSON body (`{"query": …, "operationName": …}`), a batch
  /// (a list of those) and a GET with `?query=`.
  static PocketLogGraphQLOperation? detect(Object? payload, String url) {
    if (payload is List && payload.isNotEmpty) {
      final first = _fromMap(payload.first);
      if (first == null) return null;
      return PocketLogGraphQLOperation(
        type: first.type,
        name: first.name,
        batchSize: payload.length,
      );
    }
    if (_fromMap(payload) case final operation?) return operation;
    final query = Uri.tryParse(url)?.queryParameters;
    if (query == null || query['query'] == null) return null;
    return _fromText(query['query']!, query['operationName']);
  }

  static PocketLogGraphQLOperation? _fromMap(Object? value) {
    if (value is! Map) return null;
    final query = value['query'];
    if (query is! String) return null;
    final name = value['operationName'];
    return _fromText(query, name is String ? name : null);
  }

  static PocketLogGraphQLOperation? _fromText(String query, String? name) {
    final text = query.replaceAll(_comment, '');
    // The named operation wins; otherwise the first one in the document.
    if (name != null && name.isNotEmpty) {
      for (final match in _named.allMatches(text)) {
        if (match.group(2) == name) {
          return PocketLogGraphQLOperation(type: match.group(1)!, name: name);
        }
      }
      final type = _anonymous.firstMatch(text)?.group(1) ?? 'query';
      return PocketLogGraphQLOperation(type: type, name: name);
    }
    if (_named.firstMatch(text) case final match?) {
      return PocketLogGraphQLOperation(
        type: match.group(1)!,
        name: match.group(2),
      );
    }
    if (text.trimLeft().startsWith('{')) {
      return const PocketLogGraphQLOperation(type: 'query');
    }
    if (_anonymous.firstMatch(text) case final match?) {
      return PocketLogGraphQLOperation(type: match.group(1)!);
    }
    return null;
  }
}
