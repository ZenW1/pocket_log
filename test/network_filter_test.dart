// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';

void main() {
  late PocketLog tool;

  setUp(() {
    tool = PocketLog();
    tool.network
        .startHttp(method: 'GET', url: 'https://a.example.com/users')
        .complete(statusCode: 200);
    tool.network
        .startHttp(method: 'POST', url: 'https://a.example.com/login')
        .complete(statusCode: 401);
    tool.network.startHttp(method: 'GET', url: 'https://b.example.com/slow');
    tool.network.logEvent(source: 'FCM', event: 'message');
  });

  List<NetworkLogEntry> pick(PocketLogNetworkFilter filter) =>
      tool.network.logs.items.where(filter.accepts).toList();

  group('PocketLogNetworkFilter', () {
    test('an empty filter lets everything through', () {
      expect(const PocketLogNetworkFilter().isEmpty, isTrue);
      expect(pick(const PocketLogNetworkFilter()).length, 4);
    });

    test('errors only', () {
      final entries = pick(const PocketLogNetworkFilter(errorsOnly: true));
      expect(entries.single, isA<HttpLogEntry>());
      expect((entries.single as HttpLogEntry).statusCode, 401);
    });

    test('pending only', () {
      final entries = pick(const PocketLogNetworkFilter(pendingOnly: true));
      expect((entries.single as HttpLogEntry).url, endsWith('/slow'));
    });

    test('by method leaves out events', () {
      expect(pick(const PocketLogNetworkFilter(methods: {'GET'})).length, 2);
    });

    test('by host, with events grouped under their source', () {
      expect(
        pick(const PocketLogNetworkFilter(hosts: {'a.example.com'})).length,
        2,
      );
      expect(pick(const PocketLogNetworkFilter(hosts: {'FCM'})).length, 1);
    });

    test('toggled adds and removes', () {
      expect(PocketLogNetworkFilter.toggled({'GET'}, 'POST'), {'GET', 'POST'});
      expect(PocketLogNetworkFilter.toggled({'GET'}, 'GET'), isEmpty);
    });
  });

  test('PocketLogNetworkStats counts and times entries', () {
    final stats = PocketLogNetworkStats.of(tool.network.logs.items);
    expect(stats.count, 4);
    expect(stats.failed, 1);
    expect(stats.pending, 1);
    expect(stats.average, isNotNull);
    expect(stats.slowest, isA<HttpLogEntry>());
    expect(PocketLogNetworkStats.of(const []).average, isNull);
  });

  testWidgets('the Network page filters with its chips', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            PocketLogOverlay(tool: tool, child: child!),
        home: const Scaffold(body: Text('App home')),
      ),
    );
    tool.open(feature: PocketLogFeature.network);
    await tester.pumpAndSettle();

    expect(find.textContaining('4 entries'), findsOneWidget);
    expect(find.textContaining('1 failed'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, 'Errors'));
    await tester.pumpAndSettle();
    expect(tool.network.filter.value.errorsOnly, isTrue);
    expect(find.textContaining('1 of 4'), findsOneWidget);
    expect(find.textContaining('/login'), findsOneWidget);
    expect(find.textContaining('/users'), findsNothing);

    await tester.tap(find.byTooltip('Clear filters'));
    await tester.pumpAndSettle();
    expect(tool.network.filter.value.isEmpty, isTrue);
    expect(find.textContaining('4 entries'), findsOneWidget);
  });
}
