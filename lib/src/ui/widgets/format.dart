import 'dart:async';

import 'package:flutter/widgets.dart';

/// `850ms`, `4.2s`, `3m 05s`.
String formatDuration(Duration duration) {
  final ms = duration.inMilliseconds;
  if (ms < 1000) return '${ms}ms';
  if (ms < 60000) return '${(ms / 1000).toStringAsFixed(1)}s';
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds % 60;
  if (minutes < 60) return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
  return '${duration.inHours}h ${(minutes % 60).toString().padLeft(2, '0')}m';
}

/// `13:04:59.123`.
String formatClock(DateTime time) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}'
      '.${time.millisecond.toString().padLeft(3, '0')}';
}

/// Rebuilds once a second, for "time since" labels.
class EverySecond extends StatefulWidget {
  /// Creates a widget that calls [builder] again every second.
  const EverySecond({super.key, required this.builder});

  /// Builds the content, once a second.
  final WidgetBuilder builder;

  @override
  State<EverySecond> createState() => _EverySecondState();
}

class _EverySecondState extends State<EverySecond> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
