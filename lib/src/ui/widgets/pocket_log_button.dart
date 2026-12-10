import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../pocket_log_style.dart';

/// The draggable button that opens the tool.
class PocketLogButton extends StatefulWidget {
  /// Creates a button that calls [onTap] when tapped.
  const PocketLogButton({
    super.key,
    required this.onTap,
    this.style = const PocketLogButtonStyle(),
    this.badgeCount,
    this.simulating,
    this.simulatingLabel = 'Network simulation on',
  });

  /// Runs when the button is tapped.
  final VoidCallback onTap;

  /// How the button looks and moves.
  final PocketLogButtonStyle style;

  /// Shown as a red badge while above zero.
  final ValueListenable<int>? badgeCount;

  /// Shows a mark while true: network simulation is on.
  final ValueListenable<bool>? simulating;

  /// What screen readers say for the [simulating] mark.
  final String simulatingLabel;

  @override
  State<PocketLogButton> createState() => _PocketLogButtonState();
}

class _PocketLogButtonState extends State<PocketLogButton> {
  /// Where the button sits, as a fraction of the area it can move in, so it
  /// keeps its place across rotation and resizing.
  late Alignment _alignment = widget.style.initialAlignment;
  Offset? _dragPosition;
  bool _idle = false;
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    _scheduleIdle();
  }

  @override
  void didUpdateWidget(PocketLogButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style.initialAlignment != widget.style.initialAlignment) {
      _alignment = widget.style.initialAlignment;
    }
    if (oldWidget.style.idleOpacity != widget.style.idleOpacity) {
      _wake();
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  void _scheduleIdle() {
    _idleTimer?.cancel();
    if (widget.style.idleOpacity == null) return;
    _idleTimer = Timer(widget.style.idleDelay, () {
      if (mounted) setState(() => _idle = true);
    });
  }

  void _wake() {
    if (_idle) setState(() => _idle = false);
    _scheduleIdle();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final padding = MediaQuery.maybePaddingOf(context) ?? EdgeInsets.zero;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = style.size;
        final left = padding.left + style.margin;
        final top = padding.top + style.margin;
        final right =
            constraints.maxWidth - padding.right - style.margin - size;
        final bottom =
            constraints.maxHeight - padding.bottom - style.margin - size;
        final area = Rect.fromLTRB(
          left,
          top,
          right < left ? left : right,
          bottom < top ? top : bottom,
        );

        Offset toOffset(Alignment a) => Offset(
              lerpDouble(area.left, area.right, (a.x + 1) / 2)!,
              lerpDouble(area.top, area.bottom, (a.y + 1) / 2)!,
            );
        Alignment toAlignment(Offset o) => Alignment(
              area.width == 0 ? 0 : (o.dx - area.left) / area.width * 2 - 1,
              area.height == 0 ? 0 : (o.dy - area.top) / area.height * 2 - 1,
            );

        final position = _dragPosition ?? toOffset(_alignment);
        final opacity = _idle ? style.idleOpacity ?? 1.0 : 1.0;

        return Stack(
          children: [
            AnimatedPositioned(
              duration: _dragPosition != null
                  ? Duration.zero
                  : const Duration(milliseconds: 280),
              curve: Curves.easeOutBack,
              left: position.dx,
              top: position.dy,
              child: AnimatedOpacity(
                opacity: opacity,
                duration: const Duration(milliseconds: 300),
                child: GestureDetector(
                  // Follow the finger from where it went down, not from
                  // where the drag was recognised.
                  dragStartBehavior: DragStartBehavior.down,
                  onTap: () {
                    _wake();
                    widget.onTap();
                  },
                  onPanStart: (_) {
                    _wake();
                    setState(() => _dragPosition = position);
                  },
                  onPanUpdate: (details) => setState(() {
                    final moved = (_dragPosition ?? position) + details.delta;
                    _dragPosition = Offset(
                      moved.dx.clamp(area.left, area.right),
                      moved.dy.clamp(area.top, area.bottom),
                    );
                  }),
                  onPanEnd: (details) {
                    final current = _dragPosition ?? position;
                    final velocity = details.velocity.pixelsPerSecond;
                    var target = current;
                    if (style.snapToEdge) {
                      final centerX = current.dx + size / 2 + velocity.dx * 0.1;
                      target = Offset(
                        centerX < constraints.maxWidth / 2
                            ? area.left
                            : area.right,
                        (current.dy + velocity.dy * 0.05).clamp(
                          area.top,
                          area.bottom,
                        ),
                      );
                    }
                    setState(() {
                      _dragPosition = null;
                      _alignment = toAlignment(target);
                    });
                    _scheduleIdle();
                  },
                  child: Semantics(
                    button: true,
                    label: style.tooltip,
                    child: _SimulatingMark(
                      active: widget.simulating,
                      label: widget.simulatingLabel,
                      child: _Badge(
                        count: widget.badgeCount,
                        child: style.child ?? _DefaultButton(style: style),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A small mark at the bottom left while network simulation is on, so a
/// rule left on never goes unnoticed.
class _SimulatingMark extends StatelessWidget {
  const _SimulatingMark({
    required this.active,
    required this.label,
    required this.child,
  });

  final ValueListenable<bool>? active;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final active = this.active;
    if (active == null) return child;
    return ValueListenableBuilder<bool>(
      valueListenable: active,
      child: child,
      builder: (context, on, child) => Stack(
        clipBehavior: Clip.none,
        children: [
          child!,
          if (on)
            Positioned(
              left: -4,
              bottom: -4,
              child: Semantics(
                label: label,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: _amber,
                    shape: BoxShape.circle,
                    border: Border.all(color: _ring, width: 2),
                  ),
                  child: const Icon(
                    Icons.network_check_rounded,
                    size: 10,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.count, required this.child});

  final ValueListenable<int>? count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    if (count == null) return child;
    return ValueListenableBuilder<int>(
      valueListenable: count,
      child: child,
      builder: (context, value, child) => Stack(
        clipBehavior: Clip.none,
        children: [
          child!,
          if (value > 0)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _red,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: _ring, width: 2),
                ),
                child: Text(
                  value > 99 ? '99+' : '$value',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DefaultButton extends StatelessWidget {
  const _DefaultButton({required this.style});

  final PocketLogButtonStyle style;

  @override
  Widget build(BuildContext context) {
    final size = style.size;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: style.backgroundColor ?? _ring.withValues(alpha: 0.94),
        boxShadow: const [
          BoxShadow(
              color: Color(0x2E000000), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Icon(
        style.icon,
        color: style.foregroundColor ?? const Color(0xFFE8E9EC),
        size: size * 0.5,
      ),
    );
  }
}

/// The button's graphite, also the ring that sets its badges apart.
const _ring = Color(0xFF1C1D21);

/// A simulation is on.
const _amber = Color(0xFFFF8D28);

/// Requests failed.
const _red = Color(0xFFFF383C);
