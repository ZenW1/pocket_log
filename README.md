# PocketLog

Your app's logs and debug tools, in your pocket. PocketLog is an in-app debug
tool for Flutter: a draggable bug button floats over your app, and tapping it
opens a panel with:

- **Network**: every Dio or `http` request with headers, bodies, status,
  timing and the screen that made it. Filter by errors, method or host, search,
  resend a request, copy as Markdown or cURL, export the session as a HAR file
  for Chrome DevTools. GraphQL requests show their operation name. WebSocket
  traffic, Meteor methods and subscriptions, push notifications and other
  events can be logged too.
- **Simulate**: go offline, slow every request down, or make one endpoint
  answer 500, without touching the server.
- **Console**: `debugPrint` output, uncaught errors and your own logger's
  lines, with levels, a level filter and search, for builds with no IDE
  attached.
- **Routes**: the live navigation stack, pages and dialogs.
- **App Info**: whatever you pass it (version, flavor, user, base URL) plus
  screen metrics.
- **Your own tools**: tiles that run an action or open a page inside the sheet.

Release builds record nothing unless you turn it on, secrets are redacted
outside debug builds, and the log can survive a crash.

<p align="center">
  <img src="https://raw.githubusercontent.com/ZenW1/pocket_log/main/doc/demo/demo.gif" width="300" alt="The example app on an iPhone: a few requests, then the panel's Network, request details, Console, and Simulate going offline">
</p>

<p>
  <img src="https://raw.githubusercontent.com/ZenW1/pocket_log/main/doc/screenshots/home.png" width="19%" alt="The panel over an app">
  <img src="https://raw.githubusercontent.com/ZenW1/pocket_log/main/doc/screenshots/network.png" width="19%" alt="Network log with filters">
  <img src="https://raw.githubusercontent.com/ZenW1/pocket_log/main/doc/screenshots/detail.png" width="19%" alt="Request details, redacted">
  <img src="https://raw.githubusercontent.com/ZenW1/pocket_log/main/doc/screenshots/simulate.png" width="19%" alt="Network simulation">
  <img src="https://raw.githubusercontent.com/ZenW1/pocket_log/main/doc/screenshots/console.png" width="19%" alt="Console">
</p>

## Install

```yaml
dependencies:
  pocket_log: ^0.3.0
```

## Quick start

Three lines connect it to an app:

```dart
import 'package:pocket_log/pocket_log.dart';

final dio = Dio();
dio.interceptors.add(PocketLogDioInterceptor(dio: dio));                 // 1

MaterialApp(
  navigatorObservers: [PocketLog.instance.navigatorObserver],       // 2
  builder: (context, child) => PocketLogOverlay(child: child!),     // 3
  home: const HomePage(),
);
```

Passing `dio` to the interceptor turns on the Resend button; leave it out if
you don't want it. Using the `http` package instead? See
[Other HTTP clients](#other-http-clients).

## On, off and release builds

`PocketLog.instance.enabled` is the one switch for the whole tool, and it
defaults to `kDebugMode`. While it is off nothing is recorded: the Dio
interceptor passes requests straight through, the console ignores new lines,
and the overlay draws nothing. Release builds therefore keep no request
headers or bodies in memory unless you ask for it.

Turn it on for an internal or QA build, before `runApp`:

```dart
PocketLog.instance.enabled = const bool.fromEnvironment('QA');
```

It can be flipped at runtime without the app beneath losing any state, and
what was already logged is kept. `PocketLogOverlay(enabled: …)` still exists
to show or hide the button alone; when omitted it follows the switch.

Large responses are capped before they are stored (`maxTextLength`,
`maxJsonLength`, `maxItems`, `maxNodes` on `PocketLogSanitizer`), so a multi-megabyte body
costs a bounded amount of work on the UI thread.

## Works in any app

The overlay needs nothing from your app: no `BuildContext`, navigator, theme
or localizations. Anything missing (a `MediaQuery`, Material localizations,
the Escape key binding) it supplies itself, so it runs the same in every
setup. Each one is covered by a test:

```dart
// GetX
GetMaterialApp(
  navigatorObservers: [PocketLog.instance.navigatorObserver],
  builder: (context, child) => PocketLogOverlay(child: child!),
);

// go_router
final router = GoRouter(observers: [PocketLog.instance.navigatorObserver], routes: [...]);
MaterialApp.router(
  routerConfig: router,
  builder: (context, child) => PocketLogOverlay(child: child!),
);

// CupertinoApp, or around the whole app when you have no builder to use
runApp(PocketLogOverlay(child: const MyApp()));
```

Mounting two overlays for the same tool is harmless: one draws, and the other
takes over if the first is removed. A failure while logging (a throwing
custom sanitizer, a body that won't encode) never reaches your request, and a
throwing custom tool shows an error instead of closing the panel.

### No context needed

Everything on `PocketLog` works from a service, an interceptor or a GetX
controller, with no context:

```dart
final tool = PocketLog.instance;
tool.open();                                   // the home page
tool.open(feature: PocketLogFeature.network);  // straight to a tool
tool.open(page: (_) => const MyDebugPage());   // or to your own page
tool.appNavigator?.pushNamed('/settings');     // the app's navigator
tool.appContext;                               // a context under it, for showDialog
```

`appNavigator` comes from the registered `navigatorObserver`, so it stays
valid when `Get.context` or a stored context has gone stale.

## Look and feel

Pass a `PocketLogStyle` with only what you want to change:

```dart
PocketLogOverlay(
  style: const PocketLogStyle(
    presentation: PocketLogPresentation.adaptive, // bottomSheet | fullScreen | sidePanel | adaptive
    homeLayout: PocketLogHomeLayout.list,         // grid | list
    themeMode: PocketLogThemeMode.dark,           // inherit | auto | light | dark
    seedColor: Colors.teal,                   // for the tool's own theme
    initialSheetSize: 0.6,
    snapSheetSizes: [0.4, 0.8],
    sidePanelWidth: 420,
    barrierColor: Colors.transparent,         // keep the app fully visible
    barrierDismissible: false,
    showTitle: false,
    button: PocketLogButtonStyle(
      icon: Icons.build,
      size: 56,
      backgroundColor: Colors.teal,
      initialAlignment: Alignment.bottomLeft,
      snapToEdge: false,         // stay where it is dropped
      idleOpacity: 0.4,          // fade when untouched
      showErrorBadge: true,      // count of failed requests since last opened
    ),
  ),
  child: child!,
)
```

By default (`inherit`) the panel uses your app's theme, or the `style.theme`
you pass. `light`, `dark` and `auto` (light or dark to match the app) give it
a theme of its own, built from `seedColor`. The Console is always dark, and
the icons keep their colours.
Both styles have `copyWith`.

### Keyboard

On desktop, the web or a simulator, Ctrl+Shift+D (⌘⇧D on a Mac) toggles the
panel and Escape steps back inside it. Change the keys with `shortcuts:`, or
pass `const []` to turn the toggle off.

## Your own tools

```dart
PocketLogOverlay(
  items: [
    // Runs in place.
    PocketLogItem(
      icon: Icons.translate,
      title: 'Language',
      onTap: (context) => cycleLocale(),
    ),
    // Opens a page inside the sheet.
    PocketLogItem(
      icon: Icons.flag_outlined,
      title: 'Feature Flags',
      color: Colors.teal,
      pageBuilder: (_) => const FeatureFlagsPage(),
    ),
    // Closes the sheet after running, so the result shows in the app.
    PocketLogItem(
      icon: Icons.logout,
      title: 'Clear Session',
      closeOnTap: true,
      onTap: (_) => session.clear(),
      onLongPress: (context) => showResetOptions(context),
    ),
  ],
  child: child!,
)
```

Build pages with `PocketLogPage` (or `PocketLogPage.box` for a single widget). It
drags the sheet with its scroll view, like the built-in pages:

```dart
class FeatureFlagsPage extends StatelessWidget {
  const FeatureFlagsPage({super.key});

  @override
  Widget build(BuildContext context) => PocketLogPage(
    title: const Text('Feature Flags'),
    slivers: [SliverList.list(children: [/* ... */])],
  );
}
```

Choose and order the built-in tiles with `features:`, for example
`features: [PocketLogFeature.network, PocketLogFeature.console]`.

## Other HTTP clients

For the `http` package, wrap your client. Responses still stream; the body is
copied for the log on the side:

```dart
final client = PocketLogHttpClient();                 // wraps http.Client()
final client = PocketLogHttpClient(inner: myClient);  // or your own
```

Plain requests can be resent; multipart and streamed bodies can't be read
twice, so they show no Resend button.

### GraphQL

Requests that carry a GraphQL query show the operation instead of
`POST /graphql`: `GraphQL query GetUser`, `mutation Login`, `query First +2`
for a batch. It is read from `operationName`, or from the query text, in the
body or in a GET URL. Search finds it, and hiding `GetUser` keeps `Login`
showing. No setup needed; `entry.graphQL` has the details.

### WebSockets and other streams

Wrap any `Stream` and `StreamSink` to log each message as an event, with
everything passed through unchanged:

```dart
// web_socket_channel
final channel = WebSocketChannel.connect(uri);
final network = PocketLog.instance.network;
final messages = network.logIncoming(channel.stream,
    source: 'chat', baseUrl: '$uri',
    describe: (m) => (jsonDecode(m as String) as Map)['type'] as String);
final send = network.logOutgoing(channel.sink, source: 'chat');
```

Errors and the end of the stream are logged too, each message once even on
a broadcast stream with several listeners. Close the socket through
`channel.sink` itself, to pass a close code and reason. For `socket_io_client`, use
its own hooks:

```dart
final network = PocketLog.instance.network;
socket.onAny((event, data) =>
    network.logEvent(source: 'socket.io', event: event, data: data));

final call = network.startSocketRequest(event: 'join', payload: {'room': 4});
socket.emitWithAck('join', {'room': 4}, ack: call.complete);
```

### Meteor (dart_meteor)

PocketLog doesn't depend on `dart_meteor`; the app adds this class, a
`MeteorClient` that logs as it goes:

```dart
import 'package:dart_meteor/dart_meteor.dart';
import 'package:pocket_log/pocket_log.dart';

/// A [MeteorClient] that logs its method calls, subscriptions and connection
/// status to PocketLog's Network page.
class LoggedMeteorClient extends MeteorClient {
  LoggedMeteorClient.connect({required super.url}) : super.connect() {
    status().listen((status) => _network.logEvent(
          source: 'meteor',
          event: status.status.name,
          data: status.reason,
          baseUrl: connection.url,
        ));
  }

  final _network = PocketLog.instance.network;

  @override
  Future<dynamic> call(String name, {List<dynamic> args = const []}) =>
      _track(name, args, () => super.call(name, args: args));

  @override
  Future<dynamic> apply(String name, List<dynamic> args) =>
      _track(name, args, () => super.apply(name, args));

  Future<dynamic> _track(
    String name,
    List<dynamic> args,
    Future<dynamic> Function() send,
  ) async {
    final entry = _network.startSocketRequest(
      event: name,
      namespace: 'method',
      baseUrl: connection.url,
      payload: args,
    );
    try {
      final result = await send();
      entry.complete(result);
      return result;
    } catch (error) {
      entry.fail(_message(error));
      rethrow;
    }
  }

  @override
  SubscriptionHandler subscribe(
    String name, {
    List<dynamic> args = const [],
    Function Function(dynamic error)? onStop,
    Function? onReady,
  }) {
    final entry = _network.startSocketRequest(
      event: name,
      namespace: 'subscription',
      baseUrl: connection.url,
      payload: args,
    );
    return super.subscribe(
      name,
      args: args,
      onReady: () {
        // Sent again after every reconnect; the first one counts.
        if (entry.isPending) entry.complete('ready');
        return onReady?.call();
      },
      onStop: (error) {
        if (error != null) {
          entry.fail(_message(error));
        } else {
          _network.logEvent(
            source: 'meteor',
            event: '$name stopped',
            baseUrl: connection.url,
          );
        }
        onStop?.call(error);
        return () {};
      },
    );
  }

  // Meteor's own one-line message, such as `Not allowed [403]`.
  static Object _message(Object error) => switch (error) {
        MeteorError(message: final String message) => message,
        {'message': final String message} => message,
        _ => error,
      };
}
```

Then connect with `LoggedMeteorClient.connect(url: …)` where the app used
`MeteorClient.connect(url: …)`; nothing else changes. Method calls, logins
included, show their arguments, result or error, and timing; subscriptions
show when they are ready or why the server refused them; connection changes
arrive as events. Passwords and login tokens are redacted outside debug
builds, like any other secret. Documents added to or removed from
collections are not logged, and Simulate does not slow or fail Meteor
traffic.

### Anything else

Anything else goes through `PocketLog.instance.network`:

```dart
final network = PocketLog.instance.network;

// Another HTTP client
final entry = network.startHttp(method: 'GET', url: url, headers: headers);
entry.complete(statusCode: res.statusCode, headers: res.headers, data: res.body);
// or: entry.fail(error, statusCode: 500, data: body);

// A socket emit with an acknowledgement
final call = network.startSocketRequest(event: 'join', payload: {'room': 4});
call.complete(ack);

// Something that just arrived: a socket event, a push, a deep link
network.logEvent(source: 'FCM', event: message.data['type'], data: message.toMap());
```

## Filters and timing

Above the network list, chips filter by **Errors**, **Pending**, method and
host, and a summary line shows the count, failures, average and median time.
Tap **slowest** to open the slowest request. The filter stays set while you
move around the panel; preset it from code with
`PocketLog.instance.network.filter.value = const PocketLogNetworkFilter(errorsOnly: true)`.

## Simulating a bad network

The **Simulate** tile slows down or breaks requests, in both the Dio
interceptor and `PocketLogHttpClient`:

- **Offline**: every request fails with a connection error.
- **Delay every request**: from 500 ms to 10 s.
- **Rules**: for URLs containing a piece of text (and optionally one method),
  add a delay, answer with a status code such as 401 or 503 without reaching
  the server, or fail as offline.

A rule can also answer with a body you type (JSON, or plain text), to fake
an empty cart or a validation error. Without a status code it answers 200.

While anything is switched on, the floating button shows a small purple mark,
so a forgotten rule doesn't go unnoticed. Simulated requests are marked in
the log. Set rules from code too, for example in an integration test:

```dart
PocketLog.instance.network.simulator.rules.add(
  const PocketLogSimulationRule(pattern: '/checkout', statusCode: 500),
);
```

It only acts while the tool is enabled, so it can't leak into a release build
that has PocketLog switched off.

## Export and share

The **Export** button on the Network page copies the session as a HAR file
(opens in Chrome DevTools, Firefox and Charles) or as PocketLog's JSON, which
includes sockets, events and the console. To share a file instead of copying
it, hand it to your share plugin; the menu then offers **Share…**:

```dart
// with share_plus
PocketLog.instance.onExport = (file) => SharePlus.instance.share(
  ShareParams(files: [
    XFile.fromData(utf8.encode(file.content),
        name: file.name, mimeType: file.mimeType),
  ]),
);
```

From code: `PocketLog.instance.exportHar()` and `exportJson()`.

## Keeping logs across a crash

By default the log lives in memory and is gone when the app dies, which is
exactly when you need it. Save it as it changes:

```dart
import 'package:path_provider/path_provider.dart';
import 'package:pocket_log/pocket_log_io.dart';

final dir = await getApplicationSupportDirectory();
await PocketLog.instance.persistTo(
  PocketLogFileStore('${dir.path}/pocket_log.json'),
);
```

The previous session's requests and console lines are loaded first and marked
"From the previous session". Changes are written a second later, but straight
away after a failed request or an error line, and when the app goes to the
background.

Saving stays cheap however long the log grows: each finished entry is encoded
once, and a save joins the pieces. Limits, all optional:

| Option | Default | |
|-|-|-|
| `keepNetwork` | 200 | newest requests kept |
| `keepConsole` | 500 | newest console lines kept |
| `maxBytes` | 1 MB | about the most one save writes (UTF-8); oldest dropped first, and an entry too big on its own is skipped |
| `keepBodyChars` | 8000 | longer text is cut in the save (not in memory), marked `…[truncated N chars]` |
| `keepSimulation` | false | also keep the Simulate rules (never Offline or the global delay) |

On the web, save to the browser instead:

```dart
import 'package:pocket_log/pocket_log_web.dart';

await PocketLog.instance.persistTo(PocketLogWebStore());
```

It uses `localStorage` (about 5 MB per site, so keep `maxBytes` near the
default). Full or blocked storage is reported once and skipped. Off the web
`PocketLogWebStore` keeps nothing, so shared code still compiles.

`PocketLogFileStore` needs `dart:io` and `PocketLogWebStore` needs the browser,
so each lives in its own import and the main library works everywhere. For
your own storage, implement `PocketLogStore` (two methods, `read` and `write`).

## Console

Nothing is captured until you ask. Do it early in `main`, after your crash
reporter installs its handlers, so both receive every error:

```dart
PocketLog.instance.console
  ..captureDebugPrint()   // mirrors debugPrint; output still reaches the IDE
  ..captureErrors();      // FlutterError.onError + PlatformDispatcher.onError

final console = PocketLog.instance.console;
console.log('Cart restored');                                  // info
console.log('Retrying', level: PocketLogLevel.warning, tag: 'sync');
console.log('Payment failed', level: PocketLogLevel.error,
    error: e, stackTrace: stack);
```

Lines have a level (`debug`, `info`, `warning`, `error`) and an optional tag.
The Console page colours them and filters by minimum level. `debugPrint`
lines are `debug`, captured errors are `error`, and `isError: true` still
means `error`. `console.restore()` puts the original handlers back.

### From `logging` or `logger`

PocketLog doesn't depend on either; connect the one you use in a few lines.

```dart
// package:logging
Logger.root.level = Level.ALL;
Logger.root.onRecord.listen((r) => PocketLog.instance.console.log(
      r.message,
      tag: r.loggerName,
      error: r.error,
      stackTrace: r.stackTrace,
      level: switch (r.level.value) {
        >= 1000 => PocketLogLevel.error,   // SEVERE, SHOUT
        >= 900 => PocketLogLevel.warning,  // WARNING
        >= 800 => PocketLogLevel.info,     // INFO
        _ => PocketLogLevel.debug,         // CONFIG, FINE…
      },
    ));
```

```dart
// package:logger: add as one more output
class LoggerToPocketLog extends LogOutput {
  @override
  void output(OutputEvent event) {
    final origin = event.origin;
    PocketLog.instance.console.log(
      origin.message,
      error: origin.error,
      stackTrace: origin.stackTrace,
      level: switch (event.level.value) {
        >= 5000 => PocketLogLevel.error,   // error, fatal
        >= 4000 => PocketLogLevel.warning,
        >= 3000 => PocketLogLevel.info,
        _ => PocketLogLevel.debug,         // debug, trace
      },
    );
  }
}

final logger = Logger(output: MultiOutput([ConsoleOutput(), LoggerToPocketLog()]));
```

Both recipes are covered by the package's tests.

## Redaction

```dart
PocketLog.instance.sanitizer = const PocketLogSanitizer(redact: true);
```

Redaction is on by default in profile and release builds and off in debug
builds; pass `redact` to choose either way. With `redact: true`, values under
sensitive keys (`token`, `password`, `authorization`, `cookie`, `apiKey`,
`pin`, `otp`, …), bearer tokens, JWTs and `key=value` secrets in text are
replaced with `[REDACTED]` before they are stored. Extend the lists, or subclass and override `isSensitiveKey`, `text` or
`uri`:

```dart
const PocketLogSanitizer(
  redact: true,
  sensitiveKeys: {...PocketLogSanitizer.defaultSensitiveKeys, 'studentid'},
);
```

Redaction or not, every value is stored as a detached copy, so a model mutated
after a request never changes what the log shows.

## Translations

The panel's titles, buttons, labels, hints and messages, including what
screen readers say, come from `PocketLogStrings`, in English by default.
Override what you need, once:

```dart
final frenchTools = PocketLogStrings(
  network: 'Réseau',
  search: 'Rechercher',
  entryCount: (n) => n == 1 ? '1 requête' : '$n requêtes',
);

PocketLogOverlay(strings: frenchTools, child: child!)
```

Make it once (a top-level `final`, or `const` without functions) rather than
in `build`, so the panel doesn't rebuild with your app. Text with a number or
a name is a function, so the value can go where the language needs it.

What the log itself records stays as it is: HTTP methods, status codes,
GraphQL operations, simulation summaries such as `fake 503, delayed 2000ms`,
durations, and format names (cURL, HAR, JSON).

## Showing and hiding

```dart
final tool = PocketLog.instance;
tool.open();          // open the sheet
tool.close();
tool.hideButton();    // also the "Hide Debug Tool" tile
tool.showButton();
tool.clearLogs();     // e.g. on sign-out
```

`tool.isOpen` and `tool.isButtonVisible` are `ValueNotifier`s. Listen to
`isButtonVisible` to remember the choice between launches.

Once the button is hidden, `PocketLogTrigger` is a hidden way back. It opens
the tool after a run of quick taps, and leaves the child's own taps alone:

```dart
PocketLogTrigger(taps: 7, child: Text('Version $version'))
```

## Naming routes

By default a route is named by `settings.name`, then by its type. If your app
pushes unnamed routes, name them yourself:

```dart
PocketLog.instance = PocketLog(
  routeLabel: (route) => (route.settings.arguments as MyRouteInfo?)?.screenName,
);
```

Replace `PocketLog.instance` before `runApp`, so every part of the package uses
the configured tool.

## Android back button

While the panel is open, the system back button steps back inside it and then
closes it, instead of popping the app's route underneath.

## Platforms

Android, iOS, web, macOS, Windows and Linux. CI runs the tests on the newest
stable Flutter and on 3.27, the oldest supported release, and runs them in
Chrome as well.

| Import | What | Platforms |
|-|-|-|
| `package:pocket_log/pocket_log.dart` | everything else | all |
| `package:pocket_log/pocket_log_io.dart` | `PocketLogFileStore` | all but the web |
| `package:pocket_log/pocket_log_web.dart` | `PocketLogWebStore` | the web (a no-op elsewhere) |

## Contributing

```sh
flutter test                              # the suite
flutter test --platform chrome            # the same, on the web
flutter test tool/screenshots --update-goldens   # re-render doc/screenshots
```

To re-record `doc/demo`, run the scripted tour in the example app on an iOS
simulator; it prints `DEMO_SHOT <name>` at each moment worth a screenshot:

```sh
cd example && flutter test integration_test/demo_test.dart -d <simulator id>
```

Releases publish from a version tag (`v0.3.0`) through GitHub Actions; see
`.github/workflows/publish.yml`.
