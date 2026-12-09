import 'package:flutter/widgets.dart';

import '../pocket_log_controller.dart';

/// Opens the debug tool after [taps] quick taps on [child] — a hidden way back
/// once the button has been hidden, or into a build where it starts hidden.
///
/// It listens to raw pointer events, so [child] keeps its own tap handling:
///
/// ```dart
/// PocketLogTrigger(child: Text('Version 1.4.2'))
/// ```
class PocketLogTrigger extends StatefulWidget {
  /// Wraps [child] so [taps] taps within [window] open the tool.
  const PocketLogTrigger({
    super.key,
    required this.child,
    this.taps = 7,
    this.window = const Duration(seconds: 3),
    this.enabled = true,
    this.tool,
    this.onTriggered,
  });

  /// The widget whose taps are counted.
  final Widget child;

  /// How many taps open the tool.
  final int taps;

  /// How long the taps may take, counted from the first.
  final Duration window;

  /// Whether taps are counted; when `false`, [child] is shown as is.
  final bool enabled;

  /// The tool to open; [PocketLog.instance] when omitted.
  final PocketLog? tool;

  /// Runs instead of opening the tool, for apps that want to confirm first or
  /// remember the choice.
  final VoidCallback? onTriggered;

  @override
  State<PocketLogTrigger> createState() => _PocketLogTriggerState();
}

class _PocketLogTriggerState extends State<PocketLogTrigger> {
  int _count = 0;
  DateTime? _firstTap;

  void _onTap() {
    final now = DateTime.now();
    if (_firstTap == null || now.difference(_firstTap!) > widget.window) {
      _firstTap = now;
      _count = 0;
    }
    _count++;
    if (_count < widget.taps) return;
    _count = 0;
    _firstTap = null;
    if (widget.onTriggered case final callback?) {
      callback();
    } else {
      (widget.tool ?? PocketLog.instance).open();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerUp: (_) => _onTap(),
      child: widget.child,
    );
  }
}
