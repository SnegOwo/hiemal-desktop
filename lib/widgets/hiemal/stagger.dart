import 'package:flutter/material.dart';
import 'package:hiemal/theme/design_system.dart';

/// Entrance for list items and cards: fade in and drift 12dp from
/// right-and-up, 18ms per index, capped at eight (§5 of DESIGN.md).
///
/// The delay is part of the controller's own duration (an `Interval`), not a
/// `Future.delayed`: a pending timer would outlive widget tests and would keep
/// firing after the item is gone.
class HiemalStagger extends StatefulWidget {
  const HiemalStagger({
    super.key,
    required this.index,
    required this.child,
    this.beginScale = 1,
  });

  final int index;
  final Widget child;

  /// Optional entrance scale, e.g. 0.98. 1 keeps the plain fade-and-drift.
  final double beginScale;

  @override
  State<HiemalStagger> createState() => _HiemalStaggerState();
}

class _HiemalStaggerState extends State<HiemalStagger>
    with SingleTickerProviderStateMixin {
  late final Duration _delay = HiemalMotion.staggerDelay(widget.index);
  late final Duration _total = _delay + HiemalMotion.standard;
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: _total)..forward();
  late final Animation<double> _animation = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      _delay.inMilliseconds / _total.inMilliseconds,
      1,
      curve: HiemalMotion.enter,
    ),
  );

  @override
  void dispose() {
    (_animation as CurvedAnimation).dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (HiemalMotion.reduceMotion(context)) return widget.child;
    Widget child = FadeTransition(
      opacity: _animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: HiemalMotion.staggerDrift,
          end: Offset.zero,
        ).animate(_animation),
        child: widget.child,
      ),
    );
    if (widget.beginScale == 1) return child;
    return ScaleTransition(
      scale: Tween<double>(begin: widget.beginScale, end: 1)
          .animate(_animation),
      child: child,
    );
  }
}
