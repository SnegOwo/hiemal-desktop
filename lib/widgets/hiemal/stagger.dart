import 'package:flutter/material.dart';
import 'package:hiemal/widgets/shell/shell_controller.dart';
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
  /// On desktop there is room to make an entrance.
  bool _shell = false;

  /// Came in while scrolling: nobody waits for a turn then.
  bool _scrolled = false;
  late final Duration _delay = _shell
      ? const Duration(milliseconds: 38) *
          (_scrolled ? 0 : widget.index.clamp(0, 14))
      : HiemalMotion.staggerDelay(widget.index);
  late final Duration _total = _delay +
      (_shell ? const Duration(milliseconds: 560) : HiemalMotion.standard);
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shell = ShellScope.of(context);
    final position = Scrollable.maybeOf(context)?.position;
    _scrolled =
        position != null && position.hasPixels && position.pixels > 80;
  }

  @override
  void dispose() {
    (_animation as CurvedAnimation).dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (HiemalMotion.reduceMotion(context)) return widget.child;
    if (_shell) {
      return AnimatedBuilder(
        animation: _animation,
        child: widget.child,
        builder: (context, child) {
          final left = 1 - _animation.value;
          // Settled: out of the way, not a layer that stays around.
          return Opacity(
            opacity: _animation.value.clamp(0.0, 1.0),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0012)
                ..translateByDouble(0, 34 * left, 0, 1)
                ..rotateX(-.55 * left),
              child: child,
            ),
          );
        },
      );
    }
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
      scale:
          Tween<double>(begin: widget.beginScale, end: 1).animate(_animation),
      child: child,
    );
  }
}
