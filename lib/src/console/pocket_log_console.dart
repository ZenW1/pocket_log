import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../core/observable_list.dart';
import '../core/sanitizer.dart';

/// How serious a console line is. The Console page can hide lines below a
/// level, and colours each one.
enum PocketLogLevel {
  /// Detail for debugging; captured `debugPrint` output.
  debug,

  /// Normal messages; the default for [PocketLogConsole.log].
  info,

  /// Something unexpected the app recovered from.
  warning,

  /// A failure; captured errors. Saved at once by [PocketLog.persistTo].
  error;

  /// Whether this level is [other] or more serious.
  bool operator >=(PocketLogLevel other) => index >= other.index;
}

/// One line of the console.
@immutable
class ConsoleEntry {
  /// A line logged at [createdAt]. [level] defaults to
  /// [PocketLogLevel.error] when [isError] is set, otherwise to
  /// [PocketLogLevel.info].
  const ConsoleEntry({
    required this.message,
    required this.createdAt,
    PocketLogLevel? level,
    bool isError = false,
    this.tag,
    this.restored = false,
  }) : level = level ?? (isError ? PocketLogLevel.error : PocketLogLevel.info);

  /// The text, already sanitised.
  final String message;

  /// When it was logged.
  final DateTime createdAt;

  /// How serious it is.
  final PocketLogLevel level;

  /// Where it came from, such as a logger's name; shown before the message.
  final String? tag;

  /// Whether [level] is [PocketLogLevel.error].
  bool get isError => level == PocketLogLevel.error;

  /// Whether the line was read back from an earlier session's saved log.
  final bool restored;

  /// A plain JSON map of the line; [ConsoleEntry.fromJson] reads it back.
  Map<String, dynamic> toJson() => {
        'message': message,
        'createdAt': createdAt.toIso8601String(),
        'level': level.name,
        if (tag != null) 'tag': tag,
        // Kept for files read by older versions.
        if (isError) 'isError': true,
      };

  /// Reads back [toJson]'s output, marked [restored]. A line saved before
  /// levels existed is an error when it said `isError`, otherwise info.
  factory ConsoleEntry.fromJson(Map<String, dynamic> json) => ConsoleEntry(
        message: json['message'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        level: PocketLogLevel.values.asNameMap()[json['level']],
        isError: json['isError'] == true,
        tag: json['tag'] as String?,
        restored: true,
      );
}

/// The debug tool's Console page: an in-app view of `debugPrint` output and
/// uncaught errors, for builds with no IDE attached.
///
/// Nothing is captured until you ask:
///
/// ```dart
/// PocketLog.instance.console
///   ..captureDebugPrint()
///   ..captureErrors();
/// ```
class PocketLogConsole {
  /// Creates a console that cleans every line with the sanitizer [sanitizer]
  /// returns at the time, and keeps at most [maxEntries] lines.
  ///
  /// While [isEnabled] returns `false`, [log] records nothing; it defaults to
  /// always on. Most apps use `PocketLog.instance.console` rather than build
  /// their own.
  PocketLogConsole({
    required PocketLogSanitizer Function() sanitizer,
    this.maxEntries = 1000,
    bool Function()? isEnabled,
  })  : _sanitizer = sanitizer,
        _isEnabled = isEnabled ?? _always;

  static bool _always() => true;

  final PocketLogSanitizer Function() _sanitizer;
  final bool Function() _isEnabled;

  /// The most lines kept; the oldest are dropped first. `0` keeps all.
  int maxEntries;

  /// Every line, newest first.
  final ObservableList<ConsoleEntry> entries = ObservableList();

  /// The Console page shows lines of this level and above. Kept here, so it
  /// survives leaving the page.
  final ValueNotifier<PocketLogLevel> minLevel =
      ValueNotifier(PocketLogLevel.debug);

  /// [entries] at [minLevel] or above, newest first.
  List<ConsoleEntry> get visibleEntries {
    final min = minLevel.value;
    final all = entries.items;
    if (min == PocketLogLevel.debug) return all;
    return [
      for (final entry in all)
        if (entry.level >= min) entry,
    ];
  }

  DebugPrintCallback? _previousDebugPrint;
  FlutterExceptionHandler? _previousFlutterError;
  ErrorCallback? _previousPlatformError;
  bool _capturingErrors = false;

  /// Adds a line. Does nothing while the tool is disabled.
  ///
  /// A [message] that is a map or a list is stored as JSON, which the Console
  /// page shows formatted. Anything else becomes its `toString()`.
  ///
  /// [level] defaults to info, or to error with [isError]. An [error] and
  /// [stackTrace] are added below the message; [tag] names the source, such
  /// as a logger:
  ///
  /// ```dart
  /// console.log('Token refresh failed',
  ///     level: PocketLogLevel.warning, tag: 'auth', error: e);
  /// ```
  void log(
    Object? message, {
    PocketLogLevel? level,
    bool isError = false,
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!_isEnabled()) return;
    final sanitizer = _sanitizer();
    final text = StringBuffer(_json(message, sanitizer) ?? '$message');
    if (error != null) text.write('\n$error');
    if (stackTrace != null) text.write('\n$stackTrace');
    entries.insert(
      0,
      ConsoleEntry(
        message: sanitizer.text(text.toString()),
        createdAt: DateTime.now(),
        level: level,
        isError: isError,
        tag: tag == null || tag.isEmpty ? null : tag,
      ),
    );
    entries.trimTo(maxEntries, newestFirst: true);
  }

  /// A clean copy of [message] as JSON, or `null` when it is better as text.
  static String? _json(Object? message, PocketLogSanitizer sanitizer) {
    if (message is! Map && message is! Iterable) return null;
    try {
      final copy = sanitizer.snapshot(message);
      if (copy is String) return copy; // Bytes, described in words.
      return jsonEncode(copy);
    } catch (_) {
      return null;
    }
  }

  /// Removes every line.
  void clear() => entries.clear();

  /// Puts lines read back from an earlier session after the current ones
  /// (they are older), newest first.
  void restoreEntries(Iterable<ConsoleEntry> lines) {
    entries.addAll(lines);
    entries.trimTo(maxEntries, newestFirst: true);
  }

  /// Copies every `debugPrint` into the console. The original output still
  /// reaches the IDE and device log.
  void captureDebugPrint() {
    if (_previousDebugPrint != null) return;
    final previous = debugPrint;
    _previousDebugPrint = previous;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) log(message, level: PocketLogLevel.debug);
      previous(message, wrapWidth: wrapWidth);
    };
  }

  /// Logs Flutter framework errors and uncaught async errors as red lines,
  /// then hands them on to whatever handler was installed before (Crashlytics,
  /// Sentry, the default presenter).
  ///
  /// Call it after your crash reporter installs its own handlers, so both
  /// receive every error.
  void captureErrors() {
    if (_capturingErrors) return;
    _capturingErrors = true;

    final previousFlutterError = FlutterError.onError;
    _previousFlutterError = previousFlutterError;
    FlutterError.onError = (details) {
      log('${details.exceptionAsString()}\n${details.stack ?? ''}',
          isError: true);
      (previousFlutterError ?? FlutterError.presentError)(details);
    };

    final dispatcher = PlatformDispatcher.instance;
    final previousPlatformError = dispatcher.onError;
    _previousPlatformError = previousPlatformError;
    dispatcher.onError = (error, stack) {
      log('$error\n$stack', isError: true);
      return previousPlatformError?.call(error, stack) ?? false;
    };
  }

  /// Undoes [captureDebugPrint] and [captureErrors].
  void restore() {
    if (_previousDebugPrint case final previous?) {
      debugPrint = previous;
      _previousDebugPrint = null;
    }
    if (_capturingErrors) {
      FlutterError.onError = _previousFlutterError;
      PlatformDispatcher.instance.onError = _previousPlatformError;
      _previousFlutterError = null;
      _previousPlatformError = null;
      _capturingErrors = false;
    }
  }
}
