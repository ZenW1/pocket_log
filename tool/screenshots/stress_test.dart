// Renders the panel with long and awkward data, to see what gets cut off.
//
//   flutter test tool/screenshots/stress_test.dart --update-goldens
//
// The pictures go to STRESS_OUT, or a folder in the system's temp directory.
import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log/src/ui/widgets/network_log_tile.dart';

final _out = Platform.environment['STRESS_OUT'] ??
    '${Directory.systemTemp.path}/pocket_log_stress';
const longPath =
    '/v2/organisations/7f3c1a52-90be-4d1e-a0c4-5b1f0f7f2f11/warehouses/'
    'phnom-penh-central/inventory/adjustments/pending-approval'
    '?page=1&pageSize=50&sort=createdAt%3Adesc&include=items,approver,history'
    '&filter=LAST-PART-OF-URL';
const _url =
    'https://api-gateway.staging.internal.example-company.com$longPath';

Future<void> _fonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String p) async =>
      ByteData.sublistView(await File(p).readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'Bold', 'Italic']) {
    roboto.addFont(read('$dir/Roboto-$w.ttf'));
  }
  await roboto.load();
  await (FontLoader('monospace')
        ..addFont(read('/System/Library/Fonts/Supplemental/Courier New.ttf')))
      .load();
  await (FontLoader('MaterialIcons')
        ..addFont(read('$dir/MaterialIcons-Regular.otf')))
      .load();
}

Object _nested(int depth) => depth == 0
    ? {'leaf': 'DEEP-LEAF-VALUE'}
    : {'level$depth': _nested(depth - 1)};

PocketLog _tool() {
  final tool = PocketLog();
  final n = tool.network..captureCallSite = false;
  n.startHttp(
    method: 'POST',
    url: _url,
    baseUrl: 'https://api-gateway.staging.internal.example-company.com',
    headers: {'Content-Type': 'application/json', 'X-Trace': 'a' * 90},
    payload: {
      'note': 'A long sentence that has to wrap on a phone, more than once, '
          'without losing its end. END-OF-NOTE',
      'raw': jsonEncode({'inner': 'json in a string', 'n': 1}),
    },
  ).complete(statusCode: 200, data: {
    'ok': true,
    'count': 3,
    'items': [
      {'id': 1, 'name': 'Linen shirt', 'price': 39.0, 'tags': <String>[]},
      {'id': 2, 'name': 'Canvas tote', 'price': 18.5, 'meta': null},
    ],
    'signedUrl': 'https://cdn.example.com/${'x' * 150}END',
    'nested': _nested(9),
  });
  // Over the sanitizer's 50 000 character text limit, sent as a raw string.
  n.startHttp(method: 'GET', url: 'https://a.dev/big').complete(
      statusCode: 200,
      data: jsonEncode({
        'rows': [
          for (var i = 0; i < 900; i++)
            {'id': i, 'name': 'Row number $i', 'note': 'some text here $i'}
        ]
      }));
  n.startHttp(method: 'OPTIONS', url: '$_url&second=1').fail(
      'DioException [bad response]: This exception was thrown because the '
      'response has a status code of 503 and RequestOptions.validateStatus '
      'was configured to throw for this status code. END-OF-ERROR\nline 2',
      statusCode: 503);
  n.logEvent(
      source: 'firebase-cloud-messaging-background-isolate',
      event: 'inventory.adjustment.approval.requested.by.regional.manager',
      data: {'id': 1});
  tool.console
    ..log(
        'Response: ${jsonEncode({
              'user': {
                'id': 42,
                'name': 'Sam',
                'roles': ['admin', 'editor']
              },
              'ok': true
            })}',
        tag: 'api')
    ..log({'id': 42, 'name': 'Sam'}.toString(), tag: 'map')
    ..log('Short line', tag: 'a-very-long-logger-name-from-a-package');
  n.simulator.rules.add(const PocketLogSimulationRule(
      pattern: longPath,
      method: 'POST',
      statusCode: 503,
      delay: Duration(seconds: 2)));
  return tool;
}

Future<void> _shoot(WidgetTester t, String name, PocketLogFeature? f,
    {Size size = const Size(360, 780),
    double scale = 1,
    Brightness b = Brightness.light,
    Future<void> Function()? then}) async {
  t.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final tool = _tool();
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(fontFamily: 'Roboto', brightness: b),
    navigatorObservers: [tool.navigatorObserver],
    builder: (_, child) => PocketLogOverlay(
      tool: tool,
      style:
          const PocketLogStyle(presentation: PocketLogPresentation.fullScreen),
      appInfo: () => {'version': '2.4.0', 'api': _url},
      items: [
        PocketLogItem(
            icon: Icons.flag,
            title: 'Switch environment and feature flags',
            onTap: (_) {}),
      ],
      child: child!,
    ),
    home: const Scaffold(),
  ));
  tool.open(feature: f);
  await t.pumpAndSettle();
  if (then != null) await then();
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('$_out/$name.png'));
}

void main() {
  setUpAll(_fonts);
  const net = PocketLogFeature.network;
  // Rows may shorten long text, so they are found by their entry.
  Future<void> Function() openRow(WidgetTester t, String text) => () async {
        await t.tap(find
            .byWidgetPredicate((w) =>
                w is NetworkLogTile &&
                switch (w.entry) {
                  HttpLogEntry(:final url) => url.endsWith(text),
                  SocketRequestLogEntry(:final event) => event.endsWith(text),
                  EventLogEntry(:final event) => event.endsWith(text),
                })
            .first);
        await t.pumpAndSettle();
      };
  testWidgets('home', (t) => _shoot(t, 'home', null));
  testWidgets('home big', (t) => _shoot(t, 'home_big', null, scale: 1.6));
  testWidgets('network', (t) => _shoot(t, 'network', net));
  testWidgets('network big', (t) => _shoot(t, 'network_big', net, scale: 1.6));
  testWidgets(
      'detail',
      (t) => _shoot(t, 'detail', net,
          size: const Size(360, 1900), then: openRow(t, 'LAST-PART-OF-URL')));
  testWidgets(
      'detail dark',
      (t) => _shoot(t, 'detail_dark', net,
          size: const Size(360, 1900),
          b: Brightness.dark,
          then: openRow(t, 'LAST-PART-OF-URL')));
  testWidgets('detail error',
      (t) => _shoot(t, 'detail_error', net, then: openRow(t, 'second=1')));
  testWidgets('detail big json',
      (t) => _shoot(t, 'detail_big_json', net, then: openRow(t, '/big')));
  testWidgets(
      'detail event',
      (t) =>
          _shoot(t, 'detail_event', net, then: openRow(t, 'regional.manager')));
  testWidgets('console', (t) => _shoot(t, 'console', PocketLogFeature.console));
  testWidgets(
      'simulate', (t) => _shoot(t, 'simulate', PocketLogFeature.simulate));
  testWidgets(
      'routes', (t) => _shoot(t, 'routes', PocketLogFeature.navigation));
  testWidgets(
      'app info', (t) => _shoot(t, 'app_info', PocketLogFeature.appInfo));
}
