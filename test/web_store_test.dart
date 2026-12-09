import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/pocket_log_web.dart';

void main() {
  final onWeb = identical(0, 0.0);

  test('PocketLogWebStore round-trips through persistTo', () async {
    final key = 'pocket_log_test_${DateTime.now().microsecondsSinceEpoch}';
    final tool = PocketLog();
    tool.network
        .startHttp(method: 'GET', url: 'https://a.example.com/x')
        .complete(statusCode: 200);
    final store = PocketLogWebStore(key);
    await tool.persistTo(store);
    tool.console.log('saved in the browser');
    await tool.flushLogs();
    await tool.stopPersisting();

    final next = PocketLog();
    await next.persistTo(PocketLogWebStore(key));
    if (onWeb) {
      expect(next.network.logs.length, 1);
      expect(next.console.entries.items.single.message, 'saved in the browser');
      expect(jsonDecode((await store.read())!)['format'], 'pocket_log');
    } else {
      // Off the web the stand-in keeps nothing, and nothing throws.
      expect(await store.read(), isNull);
      expect(next.network.logs.length, 0);
    }
    await next.stopPersisting();
  });

  test('a write too big for the browser is skipped, not thrown', () async {
    final store = PocketLogWebStore('pocket_log_quota_test');
    // ~20 MB: past every browser's localStorage quota.
    await store.write('x' * (20 * 1024 * 1024));
    expect(true, isTrue);
  });
}
