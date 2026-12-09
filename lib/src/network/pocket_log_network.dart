import 'dart:async';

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
  /// Creates a logger that cleans entries with the sanitizer [sanitizer]
  /// returns at the time.
  ///
  /// [currentPage] names the screen on top, stored with each entry.
  /// [onError] runs once for each entry that fails. While [isEnabled] returns
  /// `false`, nothing is kept. Most apps use `PocketLog.instance.network`
  /// rather than build their own.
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

  /// [stream] unchanged, with every message logged as an event as it
  /// arrives, for a WebSocket or any other stream of messages:
  ///
  /// ```dart
  /// final channel = WebSocketChannel.connect(uri);
  /// final messages = network.logIncoming(channel.stream,
  ///     source: 'chat', baseUrl: '$uri');
  /// ```
  ///
  /// [describe] names each message (its `type` field, say); `received` when
  /// omitted. Errors and the end of the stream are logged too. Broadcast
  /// streams stay broadcast.
  Stream<T> logIncoming<T>(
    Stream<T> stream, {
    required String source,
    String? baseUrl,
    String Function(T message)? describe,
  }) {
    void received(T message) =>
        _logMessage(source, baseUrl, describe, message, 'received');
    void failed(Object error) => logEvent(
        source: source, baseUrl: baseUrl, event: 'error', data: '$error');
    void closed() =>
        logEvent(source: source, baseUrl: baseUrl, event: 'closed');

    if (stream.isBroadcast) {
      // One subscription upstream, so each message is logged once however
      // many listen.
      StreamSubscription<T>? upstream;
      late final StreamController<T> out;
      out = StreamController<T>.broadcast(
        sync: true,
        onListen: () => upstream = stream.listen(
          (message) {
            received(message);
            out.add(message);
          },
          onError: (Object error, StackTrace stack) {
            failed(error);
            out.addError(error, stack);
          },
          onDone: () {
            closed();
            out.close();
          },
        ),
        onCancel: () {
          final subscription = upstream;
          upstream = null;
          if (subscription != null) unawaited(subscription.cancel());
        },
      );
      return out.stream;
    }
    return stream.transform(
      StreamTransformer<T, T>.fromHandlers(
        handleData: (message, sink) {
          received(message);
          sink.add(message);
        },
        handleError: (error, stack, sink) {
          failed(error);
          sink.addError(error, stack);
        },
        handleDone: (sink) {
          closed();
          sink.close();
        },
      ),
    );
  }

  /// [sink] with every message added to it logged as an event (`sent`, or
  /// what [describe] names it) before it goes out:
  ///
  /// ```dart
  /// final send = network.logOutgoing(channel.sink, source: 'chat');
  /// send.add(jsonEncode({'type': 'join', 'room': 4}));
  /// ```
  StreamSink<T> logOutgoing<T>(
    StreamSink<T> sink, {
    required String source,
    String? baseUrl,
    String Function(T message)? describe,
  }) =>
      _LoggingSink(sink, (message) {
        _logMessage(source, baseUrl, describe, message, 'sent');
      });

  void _logMessage<T>(
    String source,
    String? baseUrl,
    String Function(T message)? describe,
    T message,
    String fallback,
  ) {
    if (!isEnabled) return;
    String name;
    try {
      name = describe?.call(message) ?? fallback;
    } catch (_) {
      name = fallback;
    }
    logEvent(source: source, baseUrl: baseUrl, event: name, data: message);
  }

  /// Hides every entry with [key] from the list; see [hiddenKeys].
  void hide(PocketLogKey key) {
    if (!hiddenKeys.contains(key)) hiddenKeys.add(key);
  }

  /// Shows entries with [key] again.
  void unhide(PocketLogKey key) => hiddenKeys.remove(key);

  /// Entries whose kind is not hidden, oldest first.
  List<NetworkLogEntry> get visibleLogs {
    final hidden = hiddenKeys.items.toSet();
    return [
      for (final log in logs.items)
        if (!hidden.contains(log.key)) log,
    ];
  }

  /// Removes every entry.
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

/// Passes everything to [_inner], logging each message first.
class _LoggingSink<T> implements StreamSink<T> {
  _LoggingSink(this._inner, this._log);

  final StreamSink<T> _inner;
  final void Function(T message) _log;

  @override
  void add(T event) {
    _log(event);
    _inner.add(event);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _inner.addError(error, stackTrace);

  @override
  Future<void> addStream(Stream<T> stream) =>
      _inner.addStream(stream.map((event) {
        _log(event);
        return event;
      }));

  @override
  Future<void> close() async => _inner.close();

  @override
  Future<void> get done => _inner.done;
}
