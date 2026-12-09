import 'package:pocket_log/pocket_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PocketLogSanitizer', () {
    const off = PocketLogSanitizer();
    const on = PocketLogSanitizer(redact: true);

    test('copies without redacting when redaction is off', () {
      final original = {
        'token': 'abc',
        'nested': [1, 2],
      };
      final copy = off.snapshot(original) as Map<String, dynamic>;
      expect(copy, {
        'token': 'abc',
        'nested': [1, 2],
      });
      (original['nested'] as List).add(3);
      expect(copy['nested'], [1, 2], reason: 'the copy is detached');
    });

    test('redacts sensitive keys at any depth', () {
      final copy = on.snapshot({
        'accessToken': 'abc',
        'user': {'password': 'hunter2', 'displayName': 'Sam'},
        'items': [
          {'X-Api-Key': 'k', 'id': 7},
        ],
      });
      expect(copy, {
        'accessToken': '[REDACTED]',
        'user': {'password': '[REDACTED]', 'displayName': 'Sam'},
        'items': [
          {'X-Api-Key': '[REDACTED]', 'id': 7},
        ],
      });
    });

    test('does not treat words that merely contain a short key as secret', () {
      expect(on.isSensitiveKey('shipping'), isFalse);
      expect(on.isSensitiveKey('pin'), isTrue);
      expect(on.isSensitiveKey('refresh_token'), isTrue);
    });

    test('decodes JSON strings into trees', () {
      expect(off.snapshot('{"a":1,"b":[true,null]}'), {
        'a': 1,
        'b': [true, null],
      });
      expect(off.snapshot('{not json'), '{not json');
    });

    test('uses toJson when an object has one', () {
      expect(off.snapshot(_Model()), {'name': 'model'});
    });

    test('strips bearer tokens, JWTs and key=value secrets from text', () {
      const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl';
      expect(on.text('Authorization: Bearer abc.def'), isNot(contains('abc')));
      expect(on.text('got $jwt back'), 'got [REDACTED] back');
      expect(on.text('password=hunter2&page=2'), 'password=[REDACTED]&page=2');
      expect(off.text('password=hunter2'), 'password=hunter2');
    });

    test('redacts sensitive query parameters and user info in URLs', () {
      final url =
          on.uri('https://me:pw@api.example.com/v1/items?token=abc&page=2');
      expect(url, isNot(contains('abc')));
      expect(url, isNot(contains('me:pw')));
      expect(url, contains('page=2'));
      expect(off.uri('https://x.com/?token=abc'), 'https://x.com/?token=abc');
    });

    test('custom keys extend what is redacted', () {
      const custom = PocketLogSanitizer(
        redact: true,
        sensitiveKeys: {'studentid'},
        sensitiveKeyFragments: {},
      );
      expect(custom.snapshot({'student_id': 1, 'token': 'x'}), {
        'student_id': '[REDACTED]',
        'token': 'x',
      });
    });
  });
}

class _Model {
  Map<String, dynamic> toJson() => {'name': 'model'};
}
