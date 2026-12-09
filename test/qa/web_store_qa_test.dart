import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/pocket_log_web.dart';

const _isWeb = kIsWeb;

void main() {
  test('round trip (web) / keeps nothing (VM)', () async {
    final store = PocketLogWebStore('pocket_log_qa_rt');
    await store.write('{"a":"héllo 😀"}');
    expect(await store.read(), _isWeb ? '{"a":"héllo 😀"}' : isNull);
  });

  test('quota exceeded write does not throw and keeps the old value', () async {
    final store = PocketLogWebStore('pocket_log_qa_quota');
    await store.write('small');
    await store.write('x' * (12 * 1024 * 1024));
    expect(await store.read(), _isWeb ? 'small' : isNull);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('persistTo over PocketLogWebStore restores the previous session',
      () async {
    final store = PocketLogWebStore('pocket_log_qa_persist');
    final a = PocketLog(enabled: true);
    await a.persistTo(store);
    a.network
        .startHttp(method: 'GET', url: 'https://a.example.com/1')
        .complete(statusCode: 200, data: {'n': 1});
    a.console.log('saved line', level: PocketLogLevel.warning, tag: 't');
    await a.flushLogs();
    await a.stopPersisting();

    final b = PocketLog(enabled: true);
    await b.persistTo(store);
    if (_isWeb) {
      expect(b.network.logs.length, 1);
      expect(b.console.entries.items.single.level, PocketLogLevel.warning);
      expect(b.console.entries.items.single.tag, 't');
    } else {
      expect(b.network.logs.length, 0);
    }
    await b.stopPersisting();
  });
}
