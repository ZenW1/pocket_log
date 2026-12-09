@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/pocket_log_io.dart';

void main() {
  test('PocketLogFileStore saves the log and a new session restores it',
      () async {
    final tool = PocketLog();
    tool.network
        .startHttp(method: 'GET', url: 'https://a.example.com/x')
        .complete(statusCode: 200, data: {'ok': true});
    final dir = await Directory.systemTemp.createTemp('pocket_log_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = PocketLogFileStore('${dir.path}/nested/log.json');
    expect(await store.read(), isNull);

    await tool.persistTo(store);
    tool.console.log('to disk');
    await tool.flushLogs();
    await tool.stopPersisting();
    expect(File('${dir.path}/nested/log.json.tmp').existsSync(), isFalse);

    final next = PocketLog();
    await next.persistTo(store);
    expect(next.network.logs.length, 1);
    expect(next.console.entries.items.single.message, 'to disk');
    await next.stopPersisting();
  });
}
