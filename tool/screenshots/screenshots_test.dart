// Renders the README screenshots into doc/screenshots/ with real fonts.
//
//   flutter test tool/screenshots --update-goldens
//
// Not part of the normal suite: text rendering differs between machines, so
// these are pictures for the docs, not regression tests.
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';

const _size = Size(390, 844);
const _out = '../../doc/screenshots';

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('$dir/$name').readAsBytes());

  final roboto = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold', 'Italic']) {
    roboto.addFont(read('Roboto-$weight.ttf'));
  }
  await roboto.load();
  // The console's monospace text; macOS ships Courier New.
  const courier = '/System/Library/Fonts/Supplemental/Courier New.ttf';
  if (File(courier).existsSync()) {
    final mono = FontLoader('monospace')
      ..addFont(File(courier)
          .readAsBytes()
          .then((bytes) => ByteData.sublistView(bytes)));
    await mono.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(read('MaterialIcons-Regular.otf'));
  await icons.load();
}

void _finish(HttpLogEntry entry, int ms, {int status = 200, Object? data}) {
  entry.complete(statusCode: status, data: data);
  entry.receivedAt = entry.sentAt.add(Duration(milliseconds: ms));
}

PocketLog _sampleTool() {
  final tool = PocketLog(
    sanitizer: const PocketLogSanitizer(redact: true),
  );
  final network = tool.network..captureCallSite = false;
  _finish(
    network.startHttp(
      method: 'GET',
      url: 'https://api.shop.dev/v1/products?page=1',
      baseUrl: 'https://api.shop.dev',
      headers: {'Accept': 'application/json'},
    ),
    182,
    data: {
      'items': [
        {'id': 1, 'name': 'Linen shirt', 'price': 39.0},
        {'id': 2, 'name': 'Canvas tote', 'price': 18.5},
      ],
      'page': 1,
    },
  );
  _finish(
    network.startHttp(
      method: 'POST',
      url: 'https://api.shop.dev/v1/auth/login',
      baseUrl: 'https://api.shop.dev',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer eyJhbGciOiJIUzI1NiJ9.e30.abc',
      },
      payload: {'email': 'sam@example.com', 'password': 'hunter2'},
    ),
    421,
    data: {
      'token': 'eyJhbGciOiJIUzI1NiJ9.e30.xyz',
      'user': {'id': 42, 'name': 'Sam'},
    },
  );
  _finish(
    network.startHttp(
      method: 'GET',
      url: 'https://api.shop.dev/v1/cart',
      baseUrl: 'https://api.shop.dev',
    )..simulation = 'fake 503',
    2003,
    status: 503,
    data: {'error': 'Simulated by PocketLog', 'statusCode': 503},
  );
  network.logEvent(
    source: 'FCM',
    event: 'order_shipped',
    data: {'orderId': 'A-1029', 'carrier': 'DHL'},
  );
  _finish(
    network.startHttp(
      method: 'PUT',
      url: 'https://api.shop.dev/v1/cart/items/2',
      baseUrl: 'https://api.shop.dev',
      payload: {'quantity': 2},
    ),
    96,
    data: {'ok': true},
  );
  network.startHttp(
    method: 'GET',
    url: 'https://cdn.shop.dev/banners.json',
    baseUrl: 'https://cdn.shop.dev',
  );

  tool.console
    ..log('App started in 412ms', level: PocketLogLevel.debug)
    ..log('Cart restored: 2 items', tag: 'cart')
    ..log('GET /v1/cart failed: 503 Service Unavailable',
        level: PocketLogLevel.error, tag: 'api')
    ..log('Retrying in 2s', level: PocketLogLevel.warning, tag: 'api')
    ..log('Push received: {"orderId":"A-1029","carrier":"DHL"}', tag: 'push');

  network.simulator
    ..delay.value = const Duration(seconds: 1)
    ..rules.addAll(const [
      PocketLogSimulationRule(pattern: '/v1/cart', statusCode: 503),
      PocketLogSimulationRule(
        pattern: '/auth/login',
        method: 'POST',
        delay: Duration(seconds: 2),
      ),
    ]);
  return tool;
}

class _ShopHome extends StatelessWidget {
  const _ShopHome();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shop')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (name, price) in const [
            ('Linen shirt', '\$39.00'),
            ('Canvas tote', '\$18.50'),
            ('Wool scarf', '\$29.00'),
            ('Leather wallet', '\$45.00'),
            ('Cotton cap', '\$15.00'),
          ])
            Card(
              child: ListTile(
                leading: const Icon(Icons.shopping_bag_outlined),
                title: Text(name),
                trailing: Text(price),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> _shoot(
  WidgetTester tester,
  String name, {
  required PocketLog tool,
  PocketLogFeature? feature,
  Brightness brightness = Brightness.light,
  PocketLogPresentation presentation = PocketLogPresentation.bottomSheet,
  Future<void> Function(WidgetTester tester)? then,
}) async {
  tester.view.physicalSize = _size * 2;
  tester.view.devicePixelRatio = 2;
  // Tests draw elevation as a black outline unless real shadows are on.
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        brightness: brightness,
        fontFamily: 'Roboto',
      ),
      navigatorObservers: [tool.navigatorObserver],
      builder: (context, child) => PocketLogOverlay(
        tool: tool,
        style: PocketLogStyle(
          presentation: presentation,
          initialSheetSize: 0.62,
          themeMode: brightness == Brightness.dark
              ? PocketLogThemeMode.dark
              : PocketLogThemeMode.light,
        ),
        appInfo: () => {'version': '2.4.0 (118)', 'flavor': 'staging'},
        child: child!,
      ),
      home: const _ShopHome(),
    ),
  );
  tool.open(feature: feature);
  await tester.pumpAndSettle();
  if (then != null) await then(tester);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('$_out/$name.png'),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('home', (tester) async {
    await _shoot(tester, 'home', tool: _sampleTool());
  });

  testWidgets('network', (tester) async {
    await _shoot(
      tester,
      'network',
      tool: _sampleTool(),
      feature: PocketLogFeature.network,
      presentation: PocketLogPresentation.fullScreen,
    );
  });

  testWidgets('detail', (tester) async {
    await _shoot(
      tester,
      'detail',
      tool: _sampleTool(),
      feature: PocketLogFeature.network,
      presentation: PocketLogPresentation.fullScreen,
      then: (tester) async {
        await tester.tap(find.textContaining('/auth/login').first);
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('simulate', (tester) async {
    await _shoot(
      tester,
      'simulate',
      tool: _sampleTool(),
      feature: PocketLogFeature.simulate,
      presentation: PocketLogPresentation.fullScreen,
    );
  });

  testWidgets('console', (tester) async {
    await _shoot(
      tester,
      'console',
      tool: _sampleTool(),
      feature: PocketLogFeature.console,
      brightness: Brightness.dark,
      presentation: PocketLogPresentation.fullScreen,
    );
  });
}
