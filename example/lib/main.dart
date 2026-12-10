import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:pocket_log/pocket_log.dart';

final dio = Dio(BaseOptions(baseUrl: 'https://jsonplaceholder.typicode.com'));

void main() {
  // Passing the dio turns on the Resend button in request details.
  dio.interceptors.add(PocketLogDioInterceptor(dio: dio));

  // On in debug builds by default. Also turn it on in profile builds, so
  // testers can use it; release builds record nothing.
  PocketLog.instance.enabled = !kReleaseMode;

  // Optional: mirror debugPrint and uncaught errors into the Console page.
  PocketLog.instance.console
    ..captureDebugPrint()
    ..captureErrors();

  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'pocket_log',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF3D5A80)),
      navigatorObservers: [PocketLog.instance.navigatorObserver],
      builder: (context, child) => PocketLogOverlay(
        style: const PocketLogStyle(
          // A side panel on tablets and desktop, a bottom sheet on phones.
          presentation: PocketLogPresentation.adaptive,
          snapSheetSizes: [0.45],
          button: PocketLogButtonStyle(idleOpacity: 0.5),
        ),
        appInfo: () => {
          'flavor': 'example',
          'baseUrl': dio.options.baseUrl,
          'release': kReleaseMode,
        },
        items: [
          PocketLogItem(
            icon: Icons.flag_outlined,
            title: 'Feature Flags',
            color: const Color(0xFFFF2D55), // Apple's system pink
            pageBuilder: (_) => const FeatureFlagsPage(),
          ),
          PocketLogItem(
            icon: Icons.open_in_new,
            title: 'Open Details',
            color: const Color(0xFF00C0E8), // system cyan
            closeOnTap: true,
            // No BuildContext needed: navigate the app from anywhere.
            onTap: (_) => PocketLog.instance.appNavigator?.push(
              MaterialPageRoute<void>(
                settings: const RouteSettings(name: '/details'),
                builder: (_) => const DetailsPage(),
              ),
            ),
          ),
          PocketLogItem(
            icon: Icons.notifications_active_outlined,
            title: 'Fake Push',
            color: const Color(0xFFFF383C), // system red
            onTap: (_) => PocketLog.instance.network.logEvent(
              source: 'FCM',
              event: 'order_shipped',
              data: {'orderId': 1042, 'title': 'Your order is on its way'},
            ),
          ),
        ],
        child: child!,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Future<void> _call(BuildContext context, String path) async {
    try {
      final response = await dio.get<dynamic>(path);
      debugPrint('GET $path → ${response.statusCode}');
    } on DioException catch (error) {
      debugPrint('GET $path failed: ${error.type.name}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('pocket_log')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Tap the bug button to open the debug tool. Make a few requests '
            'first, then look at Network, Console and Routes.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => _call(context, '/posts/1'),
            child: const Text('GET /posts/1'),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: () => _call(context, '/does-not-exist'),
            child: const Text('GET a 404'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => dio.post<dynamic>(
              '/posts',
              data: {'title': 'Hello', 'password': 'hunter2'},
              options: Options(headers: {'Authorization': 'Bearer abc.def'}),
            ),
            child: const Text('POST with secrets (redacted in release)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            // GraphQL requests show their operation name in the Network list.
            onPressed: () async {
              try {
                await dio.post<dynamic>(
                  'https://countries.trevorblades.com/graphql',
                  data: {
                    'operationName': 'GetCountry',
                    'query':
                        'query GetCountry { country(code: "KH") { name } }',
                  },
                );
              } on DioException catch (error) {
                debugPrint('GraphQL failed: ${error.type.name}');
              }
            },
            child: const Text('GraphQL query'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            // Lines have levels; the Console page filters by them.
            onPressed: () {
              final console = PocketLog.instance.console;
              console
                ..log('Cart restored', tag: 'cart')
                ..log('Token expires in 1 min',
                    level: PocketLogLevel.warning, tag: 'auth')
                ..log('Payment failed',
                    level: PocketLogLevel.error, tag: 'checkout');
            },
            child: const Text('Log at each level'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                settings: const RouteSettings(name: '/details'),
                builder: (_) => const DetailsPage(),
              ),
            ),
            child: const Text('Push a route'),
          ),
          const SizedBox(height: 32),
          const Center(
            child: PocketLogTrigger(
              taps: 5,
              child: Text('Version 1.0.0 (tap 5× to open the tool)'),
            ),
          ),
        ],
      ),
    );
  }
}

class DetailsPage extends StatelessWidget {
  const DetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Details')),
      body: Center(
        child: FilledButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => const AlertDialog(content: Text('A dialog')),
          ),
          child: const Text('Open a dialog'),
        ),
      ),
    );
  }
}

class FeatureFlagsPage extends StatefulWidget {
  const FeatureFlagsPage({super.key});

  @override
  State<FeatureFlagsPage> createState() => _FeatureFlagsPageState();
}

class _FeatureFlagsPageState extends State<FeatureFlagsPage> {
  final _flags = {'new_checkout': true, 'dark_launch': false};

  @override
  Widget build(BuildContext context) {
    return PocketLogPage(
      title: const Text('Feature Flags'),
      slivers: [
        SliverList.list(
          children: [
            for (final flag in _flags.entries)
              SwitchListTile(
                title: Text(flag.key),
                value: flag.value,
                onChanged: (value) => setState(() => _flags[flag.key] = value),
              ),
          ],
        ),
      ],
    );
  }
}
