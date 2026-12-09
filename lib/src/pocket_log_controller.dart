import 'package:flutter/foundation.dart' show kDebugMode;
// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'package:dio/dio.dart' show Dio;
import 'package:http/http.dart' as http;

import 'console/pocket_log_console.dart';
import 'core/sanitizer.dart';
import 'export/export.dart';
import 'export/persistence.dart';
import 'export/store.dart';
import 'navigation/pocket_log_navigator_observer.dart';
import 'network/dio_interceptor.dart';
import 'network/http_client.dart';
import 'network/pocket_log_network.dart';
import 'ui/pocket_log_item.dart';

/// A page the panel was asked to show, by feature or by builder.
@immutable
class PocketLogPageRequest {
  const PocketLogPageRequest._({this.feature, this.builder});

  /// The built-in tool to open, or `null` for a custom page.
  final PocketLogFeature? feature;

  /// Builds the custom page to open, or `null` for a built-in tool.
  final WidgetBuilder? builder;
}

/// The debug tool's state: what it has logged, and whether its button and
/// panel are showing.
///
/// [enabled] is the one switch for the whole tool. Off (the default outside
/// debug builds) nothing is recorded, the interceptors pass requests straight
/// through, and the overlay draws nothing. Turn it on for an internal or QA
/// release build:
///
/// ```dart
/// PocketLog.instance.enabled = const bool.fromEnvironment('QA');
/// ```
///
/// Nothing here needs a [BuildContext]. Log, open the panel or navigate the
/// app from a service, an interceptor or a GetX controller alike. Most apps
/// use the shared [instance]; every part of the package falls back to it.
class PocketLog {
  /// Creates a tool. [enabled] defaults to on in debug builds only.
  /// [routeLabel] names routes for the Navigation page and the network log;
  /// [maxNetworkEntries] and [maxConsoleEntries] cap how much is kept.
  PocketLog({
    this.sanitizer = const PocketLogSanitizer(),
    bool enabled = kDebugMode,
    PocketLogRouteLabel? routeLabel,
    int maxNetworkEntries = 500,
    int maxConsoleEntries = 1000,
  }) : isEnabled = ValueNotifier(enabled) {
    navigatorObserver = PocketLogNavigatorObserver(routeLabel: routeLabel);
    network = PocketLogNetwork(
      sanitizer: () => sanitizer,
      currentPage: () => navigatorObserver.currentPageLabel,
      maxEntries: maxNetworkEntries,
      onError: () => unseenErrorCount.value++,
      isEnabled: () => isEnabled.value,
    );
    console = PocketLogConsole(
      sanitizer: () => sanitizer,
      maxEntries: maxConsoleEntries,
      isEnabled: () => isEnabled.value,
    );
  }

  /// Whether the tool records anything and shows. Listen to it to react to
  /// a change at runtime.
  final ValueNotifier<bool> isEnabled;

  /// Whether the tool records anything and shows; see [isEnabled].
  bool get enabled => isEnabled.value;

  /// Turning it off closes the panel; what was logged is kept.
  set enabled(bool value) {
    if (!value) isOpen.value = false;
    isEnabled.value = value;
  }

  /// The shared tool. Replace it before `runApp` to configure it up front.
  static PocketLog instance = PocketLog();

  /// How logged values are copied and redacted. Applies to entries logged
  /// after the change.
  PocketLogSanitizer sanitizer;

  /// Add to your app's `navigatorObservers` (or `GetMaterialApp`'s, or
  /// `GoRouter(observers: ...)`).
  late final PocketLogNavigatorObserver navigatorObserver;

  /// The network log, shown on the Network page.
  late final PocketLogNetwork network;

  /// The captured console, shown on the Console page.
  late final PocketLogConsole console;

  /// Whether the panel is open.
  final ValueNotifier<bool> isOpen = ValueNotifier(false);

  /// Whether the floating button is showing. Listen to it to remember the
  /// user's choice between launches.
  final ValueNotifier<bool> isButtonVisible = ValueNotifier(true);

  /// Requests that failed since the panel was last opened; the button's
  /// badge shows it.
  final ValueNotifier<int> unseenErrorCount = ValueNotifier(0);

  /// The navigator inside the panel. Owned by the overlay that draws it.
  final GlobalKey<NavigatorState> panelNavigatorKey = GlobalKey(
    debugLabel: 'pocket_log panel',
  );

  /// The page waiting to be shown, consumed by the overlay.
  final ValueNotifier<PocketLogPageRequest?> pageRequest = ValueNotifier(null);

  /// The mounted overlay drawing this tool. Overlays claim it in turn, so two
  /// mounted for one tool never draw two buttons. Managed by the overlay.
  final ValueNotifier<Object?> overlayOwner = ValueNotifier(null);

  /// The app's navigator, as seen by [navigatorObserver]. Use it from a
  /// [PocketLogItem] to navigate the app without its context:
  ///
  /// ```dart
  /// onTap: (_) => PocketLog.instance.appNavigator?.pushNamed('/settings'),
  /// ```
  ///
  /// `null` until the observer is registered and the app has built.
  NavigatorState? get appNavigator => navigatorObserver.navigator;

  /// A context under the app's navigator, for APIs that insist on one
  /// (`showDialog`, `ScaffoldMessenger.of`). `null` like [appNavigator].
  BuildContext? get appContext => appNavigator?.context;

  /// A new interceptor that logs into [network]. Pass the [dio] it is added
  /// to, to turn on the Resend button.
  PocketLogDioInterceptor dioInterceptor({Dio? dio}) =>
      PocketLogDioInterceptor(logger: network, dio: dio);

  /// An `http` client that logs into [network], wrapping [inner] or a new
  /// client.
  PocketLogHttpClient httpClient({http.Client? inner}) =>
      PocketLogHttpClient(inner: inner, logger: network);

  /// Opens the panel, on its home page or straight on [feature] or [page].
  /// Brings the button back if it was hidden.
  void open({PocketLogFeature? feature, WidgetBuilder? page}) {
    if (!enabled) return;
    assert(
      feature == null || page == null,
      'Pass a feature or a page, not both',
    );
    if (feature != null || page != null) {
      pageRequest.value =
          PocketLogPageRequest._(feature: feature, builder: page);
    }
    unseenErrorCount.value = 0;
    isButtonVisible.value = true;
    isOpen.value = true;
  }

  /// Closes the panel.
  void close() => isOpen.value = false;

  /// Opens the panel when closed, closes it when open.
  void toggle() => isOpen.value ? close() : open();

  /// Shows the floating button again after [hideButton].
  void showButton() => isButtonVisible.value = true;

  /// Hides the button and closes the panel. Bring it back with [showButton]
  /// or [open], for example from a [PocketLogTrigger] or a keyboard shortcut.
  void hideButton() {
    isOpen.value = false;
    isButtonVisible.value = false;
  }

  /// Called by the Network page's "Share…" export, to hand the file to the
  /// platform's share sheet or save it. The menu item shows only when set.
  ///
  /// ```dart
  /// // with share_plus
  /// PocketLog.instance.onExport = (file) => SharePlus.instance.share(
  ///   ShareParams(files: [
  ///     XFile.fromData(utf8.encode(file.content),
  ///         name: file.name, mimeType: file.mimeType),
  ///   ]),
  /// );
  /// ```
  Future<void> Function(PocketLogExportFile file)? onExport;

  /// The HTTP log as a HAR file, which Chrome DevTools opens directly.
  PocketLogExportFile exportHar() => PocketLogExport.har(network.logs.items);

  /// The whole network log and console as JSON.
  PocketLogExportFile exportJson() => PocketLogExport.json(
        network: network.logs.items,
        console: console.entries.items,
      );

  PocketLogPersistence? _persistence;
  bool _restoredSaved = false;

  /// Keeps the log in [store] from now on, so the next launch shows what
  /// happened before a crash. The previous session's entries are loaded
  /// first, marked as restored; calling again (to change options, or the
  /// store) doesn't load anything a second time.
  ///
  /// Keeps the newest [keepNetwork] requests and [keepConsole] lines, in
  /// about [maxBytes] bytes (UTF-8) at most; text longer than
  /// [keepBodyChars] is cut in the save. With [keepSimulation], the
  /// simulator's rules are saved and restored too (never its global offline
  /// switch or delay). Each finished entry is encoded once, so a save costs
  /// little however long the log is. Call it early, after setting
  /// [enabled].
  Future<void> persistTo(
    PocketLogStore store, {
    int keepNetwork = 200,
    int keepConsole = 500,
    int maxBytes = 1024 * 1024,
    int keepBodyChars = 8000,
    bool keepSimulation = false,
  }) async {
    await stopPersisting();
    final persistence = PocketLogPersistence(
      store: store,
      network: network,
      console: console,
      keepNetwork: keepNetwork,
      keepConsole: keepConsole,
      maxBytes: maxBytes,
      keepBodyChars: keepBodyChars,
      keepSimulation: keepSimulation,
    );
    _persistence = persistence;
    // The previous session is read once; calling again (to change options)
    // must not load it a second time.
    final restore = !_restoredSaved;
    _restoredSaved = true;
    await persistence.start(restore: restore);
  }

  /// Writes any pending change to the store now.
  Future<void> flushLogs() async => _persistence?.flush();

  /// Stops saving; what was saved stays in the store.
  Future<void> stopPersisting() async {
    final persistence = _persistence;
    _persistence = null;
    await persistence?.stop();
  }

  /// Clears the network log and console, as on sign-out.
  void clearLogs() {
    network.clear();
    console.clear();
    unseenErrorCount.value = 0;
  }
}
