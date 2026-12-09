# PocketLog

Your app's logs and debug tools, in your pocket. PocketLog is an in-app debug
tool for Flutter: a draggable bug button floats over your app, and tapping it
opens a panel with:

- **Network** — every Dio request with headers, bodies, status, timing and the
  screen that made it. Search, hide noisy endpoints, copy as Markdown or cURL.
  Socket calls, push notifications and other events can be logged too.
- **Console** — `debugPrint` output and uncaught errors, searchable, for builds
  with no IDE attached.
- **Routes** — the live navigation stack, pages and dialogs.
- **App Info** — whatever you pass it (version, flavor, user, base URL) plus
  screen metrics.
- **Your own tools** — tiles that run an action or open a page inside the sheet.

Values can be redacted before they are stored, so a tester's screenshot never
leaks a token.

## Install

```yaml
dependencies:
  pocket_log: ^0.1.0
```

## Quick start

Three lines connect it to an app:

```dart
import 'package:pocket_log/pocket_log.dart';

final dio = Dio()..interceptors.add(PocketLogDioInterceptor());         // 1

MaterialApp(
  navigatorObservers: [PocketLog.instance.navigatorObserver],       // 2
  builder: (context, child) => PocketLogOverlay(child: child!),     // 3
  home: const HomePage(),
);
```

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
`maxItems`, `maxNodes` on `PocketLogSanitizer`), so a multi-megabyte body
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
    themeMode: PocketLogThemeMode.dark,           // inherit | light | dark
    seedColor: Colors.teal,                   // for light/dark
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

`themeMode: inherit` uses the app's theme, or `style.theme` when you pass one.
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

## Logging more than Dio

Anything that isn't Dio goes through `PocketLog.instance.network`:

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

## Console

Nothing is captured until you ask. Do it early in `main`, after your crash
reporter installs its handlers, so both receive every error:

```dart
PocketLog.instance.console
  ..captureDebugPrint()   // mirrors debugPrint; output still reaches the IDE
  ..captureErrors();      // FlutterError.onError + PlatformDispatcher.onError

PocketLog.instance.console.log('Cart restored', isError: false);
```

`console.restore()` puts the original handlers back.

## Redaction

```dart
PocketLog.instance.sanitizer = const PocketLogSanitizer(redact: true);
```

Redaction is on by default in profile and release builds and off in debug
builds; pass `redact` to choose either way. With `redact: true`, values under sensitive keys (`token`, `password`,
`authorization`, `cookie`, `apiKey`, `pin`, `otp`, …), bearer tokens, JWTs and
`key=value` secrets in text are replaced with `[REDACTED]` before they are
stored. Extend the lists, or subclass and override `isSensitiveKey`, `text` or
`uri`:

```dart
const PocketLogSanitizer(
  redact: true,
  sensitiveKeys: {...PocketLogSanitizer.defaultSensitiveKeys, 'studentid'},
);
```

Redaction or not, every value is stored as a detached copy, so a model mutated
after a request never changes what the log shows.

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
