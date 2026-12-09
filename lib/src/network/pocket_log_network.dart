import 'package:flutter/foundation.dart';

import '../core/observable_list.dart';
import '../core/sanitizer.dart';
import 'network_filter.dart';
import 'network_log_entry.dart';
import 'simulator.dart';

/// Collects network traffic for the debug tool's Network page.
///
/// HTTP through Dio is logged by [PocketLogDioInterceptor]; for anything else
/// (another HTTP client, a socket, push notifications) call [startHttp],
/// [startSocketRequest] or [logEvent] yourself.
class PocketLogNetwork {
  PocketLogNetwork({
    required PocketLogSanitizer Function() sanitizer,
    String? Function()? currentPage,
    this.maxEntries = 500,
    this.captureCallSite = true,
    this.callSiteSkipPatterns = const [],
    VoidCallback? onError,
    bool Function()? isEnabled,
  })  : _sanitizerOf = sanitizer,
        _currentPage = currentPage ?? _noPage,
        _onError = onError,
        _isEnabled = isEnabled ?? _always;

  static String? _noPage() => null;
  static bool _always() => true;

  final PocketLogSanitizer Function() _sanitizerOf;
  final bool Function() _isEnabled;
  final String? Function() _currentPage;
  final VoidCallback? _onError;

  /// The most entries kept; the oldest are dropped first. `0` keeps all.
  int maxEntries;

  /// Whether to record the app frames that started each request.
  bool captureCallSite;

  /// Extra stack-frame substrings to leave out of a call site, such as your
  /// own repository layer (`'_repository.dart'`).
  List<String> callSiteSkipPatterns;

  /// Every entry, oldest first.
  final ObservableList<NetworkLogEntry> logs = ObservableList();

  /// Kinds of entry the user chose to hide from the list.
  final ObservableList<PocketLogKey> hiddenKeys = ObservableList();

  /// Delays and fake failures applied by the built-in clients.
  final PocketLogSimulator simulator = PocketLogSimulator();

  /// The Network page's filter chips. Kept here, so it survives leaving the
  /// page, and so an app can preset it.
  final ValueNotifier<PocketLogNetworkFilter> filter =
      ValueNotifier(const PocketLogNetworkFilter());

  int _nextId = 0;

  final _changes = _Changes();

  /// Fires when an entry is added, updated (its answer arrived) or removed.
  Listenable get changes => Listenable.merge([logs, _changes]);

  /// Puts entries read back from an earlier session before the current
  /// ones, oldest first. They are kept, and trimmed, like any other.
  void restoreEntries(Iterable<NetworkLogEntry> entries) {
    logs.insertAll(0, entries);
    logs.trimTo(maxEntries, newestFirst: false);
  }

  /// Reserves [count] entry numbers, so entries rebuilt from JSON never
  /// share a number with this session's. Returns the first.
  int reserveIds(int count) {
    final first = _nextId;
    _nextId += count;
    return first;
  }

  /// Whether new entries are recorded. While off, the start methods still
  /// return an entry, but it holds nothing and is not kept.
  bool get isEnabled => _isEnabled();

  PocketLogSanitizer _sanitizer() =>
      isEnabled ? _sanitizerOf() : const PocketLogInertSanitizer();

  T _add<T extends NetworkLogEntry>(T entry) {
    if (!isEnabled) return entry;
    entry.addListener(_changes.fire);
    if (_onError case final onError?) {
      var reported = false;
      void check() {
        if (reported || !entry.hasError) return;
        reported = true;
        entry.removeListener(check);
        onError();
      }

      entry.addListener(check);
      check();
    }
    logs.add(entry);
    logs.trimTo(maxEntries, newestFirst: false);
    return entry;
  }

  /// Logs an HTTP request as sent. Call [HttpLogEntry.complete] or
  /// [HttpLogEntry.fail] on the result when it finishes.
  HttpLogEntry startHttp({
    required String method,
    required String url,
    String? baseUrl,
    Map<String, dynamic>? headers,
    Object? payload,
  }) {
    return _add(
      HttpLogEntry(
        id: _nextId++,
        sanitizer: _sanitizer(),
        pageName: _currentPage(),
        baseUrl: baseUrl,
        callSite: _callSite(),
        method: method.toUpperCase(),
        url: url,
        requestHeaders: headers,
        payload: payload,
      ),
    );
  }

  /// Logs a socket emit that expects an answer.
  SocketRequestLogEntry startSocketRequest({
    required String event,
    String namespace = '/',
    String? baseUrl,
    Object? payload,
  }) {
    return _add(
      SocketRequestLogEntry(
        id: _nextId++,
        sanitizer: _sanitizer(),
        pageName: _currentPage(),
        baseUrl: baseUrl,
        callSite: _callSite(),
        namespace: namespace,
        event: event,
        payload: payload,
      ),
    );
  }

  /// Logs something that arrived on its own: a socket event, a push
  /// notification, a deep link.
  EventLogEntry logEvent({
    required String source,
    required String event,
    Object? data,
    String? baseUrl,
  }) {
    return _add(
      EventLogEntry(
        id: _nextId++,
        sanitizer: _sanitizer(),
        pageName: _currentPage(),
        baseUrl: baseUrl,
        source: source,
        event: event,
        data: data,
      ),
    );
  }

  void hide(PocketLogKey key) {
    if (!hiddenKeys.contains(key)) hiddenKeys.add(key);
  }

  void unhide(PocketLogKey key) => hiddenKeys.remove(key);

  /// Entries whose kind is not hidden, oldest first.
  List<NetworkLogEntry> get visibleLogs {
    final hidden = hiddenKeys.items.toSet();
    return [
      for (final log in logs.items)
        if (!hidden.contains(log.key)) log,
    ];
  }

  void clear() => logs.clear();

  static const _ownFrames = [
    'package:pocket_log/',
    'package:dio/',
    'dart:async',
    'dart:core',
    'package:flutter/',
  ];

  String? _callSite() {
    if (!captureCallSite || !isEnabled) return null;
    final frames = StackTrace.current.toString().split('\n');
    final kept = <String>[];
    for (final frame in frames) {
      if (frame.trim().isEmpty || frame.contains('<asynchronous suspension>')) {
        continue;
      }
      if (_ownFrames.any(frame.contains)) continue;
      if (callSiteSkipPatterns.any(frame.contains)) continue;
      kept.add(frame);
      if (kept.length >= 12) break;
    }
    return kept.isEmpty ? null : _sanitizer().text(kept.join('\n'));
  }
}

class _Changes extends ChangeNotifier {
  void fire() => notifyListeners();
}
