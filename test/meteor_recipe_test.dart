// The README's dart_meteor recipe, run against a small fake Meteor server,
// so the recipe keeps compiling and working as both packages change.
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_meteor/dart_meteor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';

import 'meteor/logged_meteor_client.dart';

void main() {
  late _FakeMeteorServer server;
  late LoggedMeteorClient meteor;
  final network = PocketLog.instance.network;

  List<SocketRequestLogEntry> requests() =>
      network.logs.items.whereType<SocketRequestLogEntry>().toList();
  List<String> events() => [
        for (final e in network.logs.items.whereType<EventLogEntry>()) e.event,
      ];

  setUp(() async {
    PocketLog.instance.sanitizer = const PocketLogSanitizer();
    network.logs.clear();
    server = await _FakeMeteorServer.start();
    meteor = LoggedMeteorClient.connect(url: server.url);
    await meteor.status().firstWhere((s) => s.connected);
  });

  tearDown(() async {
    meteor.disconnect();
    await server.close();
  });

  test('the README carries the recipe as tested here', () {
    final recipe =
        File('test/meteor/logged_meteor_client.dart').readAsStringSync().trim();
    expect(File('README.md').readAsStringSync(), contains(recipe));
  });

  test('connection status is logged as events', () {
    expect(events(), containsAllInOrder(['connecting', 'connected']));
    final connected = network.logs.items
        .whereType<EventLogEntry>()
        .firstWhere((e) => e.event == 'connected');
    expect(connected.source, 'meteor');
    expect(connected.baseUrl, '${server.url}/websocket');
  });

  test('a method call is logged with its arguments and result', () async {
    expect(await meteor.call('add', args: [1, 2]), 3);
    expect(await meteor.apply('add', [3, 4]), 7);

    final [call, apply] = requests();
    expect(call.event, 'add');
    expect(call.namespace, 'method');
    expect(call.payload, [1, 2]);
    expect(call.response, 3);
    expect(call.isPending, isFalse);
    expect(call.error, isNull);
    expect(call.baseUrl, '${server.url}/websocket');
    expect(apply.payload, [3, 4]);
    expect(apply.response, 7);
  });

  test('a method error is logged and still reaches the app', () async {
    await expectLater(
      meteor.call('boom'),
      throwsA(
          isA<MeteorError>().having((e) => e.reason, 'reason', 'Not allowed')),
    );
    final entry = requests().single;
    expect(entry.error, 'Not allowed [403]');
    expect(entry.isPending, isFalse);
  });

  test('a subscription is logged once ready, even if ready comes twice',
      () async {
    var readyCalls = 0;
    final handler =
        meteor.subscribe('news', args: ['world'], onReady: () => readyCalls++);
    await handler.ready().firstWhere((ready) => ready);
    final entry = requests().single;
    expect(entry.event, 'news');
    expect(entry.namespace, 'subscription');
    expect(entry.payload, ['world']);
    expect(entry.response, 'ready');
    final firstReceivedAt = entry.receivedAt;

    await server.sendReadyAgain();
    expect(readyCalls, 2, reason: "the app's own onReady still runs");
    expect(entry.receivedAt, firstReceivedAt);
    expect(entry.response, 'ready');

    final stopped = Completer<void>();
    final sub = meteor.subscribe('news', onStop: (error) {
      stopped.complete();
      return () {};
    });
    await sub.ready().firstWhere((ready) => ready);
    sub.stop();
    await stopped.future;
    expect(events(), contains('news stopped'));
  });

  test('a refused subscription is logged as failed', () async {
    final stopped = Completer<Object?>();
    meteor.subscribe('secret', onStop: (error) {
      stopped.complete(error);
      return () {};
    });
    expect(await stopped.future, isA<Map>());
    final entry = requests().single;
    expect(entry.error, 'Subscription not allowed [403]');
    expect(entry.isPending, isFalse);
  });

  test('a login is logged, its secrets redacted when redaction is on',
      () async {
    PocketLog.instance.sanitizer = const PocketLogSanitizer(redact: true);
    final result = await meteor.loginWithPassword('ann', 'hunter2');
    expect(result.userId, 'user-1');

    final entry = requests().single;
    expect(entry.event, 'login');
    final text = jsonEncode([entry.payload, entry.response]);
    expect(text, isNot(contains(server.lastPasswordDigest!)));
    expect(text, isNot(contains('secret-token')));
  });
}

/// Enough of Meteor's DDP protocol to answer the recipe's calls.
class _FakeMeteorServer {
  _FakeMeteorServer._(this._http);

  final HttpServer _http;
  final _sockets = <WebSocket>[];
  final _readySubs = <String>[];
  String? lastPasswordDigest;

  String get url => 'ws://${_http.address.host}:${_http.port}';

  static Future<_FakeMeteorServer> start() async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final server = _FakeMeteorServer._(http);
    http.transform(WebSocketTransformer()).listen(server._serve);
    return server;
  }

  void _serve(WebSocket socket) {
    _sockets.add(socket);
    void send(Map<String, Object?> message) {
      if (socket.closeCode == null) socket.add(jsonEncode(message));
    }

    Map<String, Object> error(String reason) => {
          'isClientSafe': true,
          'error': 403,
          'reason': reason,
          'message': '$reason [403]',
          'errorType': 'Meteor.Error',
        };

    socket.listen((raw) {
      final message = jsonDecode(raw as String) as Map<String, dynamic>;
      final id = message['id'];
      final params = message['params'] as List<dynamic>? ?? const [];
      switch (message['msg']) {
        case 'connect':
          send({'msg': 'connected', 'session': 'session-1'});
        case 'ping':
          send({'msg': 'pong', if (id != null) 'id': id});
        case 'method':
          switch (message['method']) {
            case 'add':
              send({
                'msg': 'result',
                'id': id,
                'result': (params[0] as int) + (params[1] as int),
              });
            case 'login':
              final password = (params[0] as Map)['password'] as Map;
              lastPasswordDigest = password['digest'] as String;
              send({
                'msg': 'result',
                'id': id,
                'result': {
                  'id': 'user-1',
                  'token': 'secret-token',
                  'tokenExpires': {r'$date': 4102444800000},
                },
              });
            default:
              send({'msg': 'result', 'id': id, 'error': error('Not allowed')});
          }
          send({
            'msg': 'updated',
            'methods': [id],
          });
        case 'sub':
          if (message['name'] == 'secret') {
            send({
              'msg': 'nosub',
              'id': id,
              'error': error('Subscription not allowed'),
            });
          } else {
            _readySubs.add(id as String);
            send({
              'msg': 'ready',
              'subs': [id],
            });
          }
        case 'unsub':
          send({'msg': 'nosub', 'id': id});
      }
    });
  }

  /// Sends `ready` again for every subscription, as after a reconnect, and
  /// waits for the client to have handled it.
  Future<void> sendReadyAgain() async {
    for (final socket in _sockets) {
      socket.add(jsonEncode({'msg': 'ready', 'subs': _readySubs}));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }

  Future<void> close() async {
    for (final socket in _sockets) {
      await socket.close();
    }
    await _http.close(force: true);
  }
}
