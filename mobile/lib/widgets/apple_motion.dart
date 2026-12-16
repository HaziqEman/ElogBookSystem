import 'package:flutter/material.dart';

/// Choreographed Apple-style entrance animation for cards, calendar rows, and panels.
///
/// Replays cleanly whenever [activationEpoch] increments while respecting
/// system reduced-motion settings. Uses only compositor transforms and opacity.
class AppleChoreographedItem extends StatefulWidget {
  const AppleChoreographedItem({
    required this.activationEpoch,
    required this.child,
    this.order = 0,
    this.startOffset = const Offset(0, 16),
    this.startScale = 0.975,
    this.stagger = const Duration(milliseconds: 34),
    this.duration = const Duration(milliseconds: 310),
    super.key,
  });

  final int activationEpoch;
  final int order;
  final Offset startOffset;
  final double startScale;
  final Duration stagger;
  final Duration duration;
  final Widget child;

  @override
  State<AppleChoreographedItem> createState() => _AppleChoreographedItemState();
}

class _AppleChoreographedItemState extends State<AppleChoreographedItem>
    with SingleTickerProviderStateMixin {
  static const Cubic _appleEase = Cubic(0.22, 1.0, 0.36, 1.0);

  late final AnimationController _controller;
  late Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _totalDuration(),
      value: 1.0,
    );
    _updateCurve();
  }

  Duration _totalDuration() =>
      widget.duration + widget.stagger * widget.order.clamp(0, 12);

  void _updateCurve() {
    final totalMs = _totalDuration().inMilliseconds;
    final delayMs = (widget.stagger.inMilliseconds * widget.order.clamp(0, 12))
        .toDouble();
    final begin = totalMs <= 0 ? 0.0 : (delayMs / totalMs).clamp(0.0, 0.72);
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(begin, 1.0, curve: _appleEase),
    );
  }

  @override
  void didUpdateWidget(covariant AppleChoreographedItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.order != oldWidget.order ||
        widget.duration != oldWidget.duration ||
        widget.stagger != oldWidget.stagger) {
      _controller.duration = _totalDuration();
      _updateCurve();
    }
    if (widget.activationEpoch != oldWidget.activationEpoch &&
        widget.activationEpoch > 0) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _curved,
        child: widget.child,
        builder: (context, child) {
          final t = _curved.value.clamp(0.0, 1.0);
          final inv = 1.0 - t;
          final scale = widget.startScale + (1.0 - widget.startScale) * t;
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(
                widget.startOffset.dx * inv,
                widget.startOffset.dy * inv,
              ),
              child: Transform.scale(scale: scale, child: child),
            ),
          );
        },
      ),
    );
  }
}
