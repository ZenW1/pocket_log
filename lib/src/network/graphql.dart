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

  /// The operation in a request with [payload] as its body and [url], or
  /// `null` when it is not a GraphQL request.
  ///
  /// Understands a JSON body (`{"query": …, "operationName": …}`), a batch
  /// (a list of those), a persisted query (`operationName` and
  /// `extensions.persistedQuery`, no text) and a GET with `?query=`.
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
    final name = value['operationName'];
    if (query is String) return _fromText(query, name is String ? name : null);
    // A persisted query sends a hash instead of the text.
    final extensions = value['extensions'];
    if (query == null &&
        name is String &&
        name.isNotEmpty &&
        extensions is Map &&
        extensions['persistedQuery'] != null) {
      return PocketLogGraphQLOperation(type: 'query', name: name);
    }
    return null;
  }

  static PocketLogGraphQLOperation? _fromText(String query, String? name) {
    final operations = _operations(query);
    if (operations.isEmpty) return null;
    // The named operation wins; otherwise the first one in the document.
    if (name != null && name.isNotEmpty) {
      for (final operation in operations) {
        if (operation.name == name) return operation;
      }
      return PocketLogGraphQLOperation(
        type: operations.first.type,
        name: name,
      );
    }
    return operations.first;
  }

  static const _types = {'query', 'mutation', 'subscription'};

  /// The operations defined at the top of [document], in order. Strings and
  /// comments are skipped, so a field or an argument that reads `query Foo`
  /// is not mistaken for one, and an operation must have a `{ … }` body.
  /// One pass over the text: safe on any input.
  static List<PocketLogGraphQLOperation> _operations(String document) {
    final operations = <PocketLogGraphQLOperation>[];
    var depth = 0;
    // A definition read at the top, waiting for its body.
    String? type;
    String? name;
    var definition = false;
    var i = 0;
    final length = document.length;
    while (i < length) {
      final char = document[i];
      if (char == '#') {
        while (i < length && document[i] != '\n') {
          i++;
        }
        continue;
      }
      if (char == '"') {
        i = _skipString(document, i);
        continue;
      }
      if (char == '{' || char == '(' || char == '[') {
        if (char == '{' && depth == 0) {
          if (type != null) {
            operations.add(PocketLogGraphQLOperation(type: type, name: name));
          } else if (!definition) {
            operations.add(const PocketLogGraphQLOperation(type: 'query'));
          }
          type = name = null;
          definition = false;
        }
        depth++;
        i++;
        continue;
      }
      if (char == '}' || char == ')' || char == ']') {
        if (depth > 0) depth--;
        i++;
        continue;
      }
      if (_isNameStart(char.codeUnitAt(0))) {
        final start = i;
        while (i < length && _isNamePart(document.codeUnitAt(i))) {
          i++;
        }
        if (depth > 0) continue;
        final word = document.substring(start, i);
        if (!definition && type == null) {
          if (_types.contains(word)) {
            type = word;
          } else {
            // `fragment`, or text that is not GraphQL: its body isn't an
            // operation.
            definition = true;
          }
        } else if (type != null && name == null && !definition) {
          name = word;
          definition = true; // Anything after the name is not the name.
        }
        continue;
      }
      i++;
    }
    return operations;
  }

  /// The index just past the string starting at [start], block or plain.
  static int _skipString(String text, int start) {
    if (text.startsWith('"""', start)) {
      final end = text.indexOf('"""', start + 3);
      return end < 0 ? text.length : end + 3;
    }
    var i = start + 1;
    while (i < text.length) {
      final char = text[i];
      if (char == '\\') {
        i += 2;
      } else if (char == '"' || char == '\n') {
        return i + 1;
      } else {
        i++;
      }
    }
    return i;
  }

  static bool _isNameStart(int unit) =>
      unit == 0x5F ||
      (unit >= 0x41 && unit <= 0x5A) ||
      (unit >= 0x61 && unit <= 0x7A);

  static bool _isNamePart(int unit) =>
      _isNameStart(unit) || (unit >= 0x30 && unit <= 0x39);
}
