import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../core/observable_list.dart';
import '../core/sanitizer.dart';

/// One line of the console.
@immutable
class ConsoleEntry {
  const ConsoleEntry({
    required this.message,
    required this.createdAt,
    this.isError = false,
    this.restored = false,
  });

  final String message;
  final DateTime createdAt;
  final bool isError;

  /// Whether the line was read back from an earlier session's saved log.
  final bool restored;

  Map<String, dynamic> toJson() => {
        'message': message,
        'createdAt': createdAt.toIso8601String(),
        if (isError) 'isError': true,
      };

  /// Reads back [toJson]'s output.
  factory ConsoleEntry.fromJson(Map<String, dynamic> json) => ConsoleEntry(
        message: json['message'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        isError: json['isError'] == true,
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

  DebugPrintCallback? _previousDebugPrint;
  FlutterExceptionHandler? _previousFlutterError;
  ErrorCallback? _previousPlatformError;
  bool _capturingErrors = false;

  /// Adds a line. Does nothing while the tool is disabled.
  void log(Object? message, {bool isError = false}) {
    if (!_isEnabled()) return;
    entries.insert(
      0,
      ConsoleEntry(
        message: _sanitizer().text('$message'),
        createdAt: DateTime.now(),
        isError: isError,
      ),
    );
    entries.trimTo(maxEntries, newestFirst: true);
  }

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
      if (message != null) log(message);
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
