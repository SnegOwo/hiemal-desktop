import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Tunables for the one smooth-scroll system. Tweak here.
class SmoothScrollConfig {
  const SmoothScrollConfig._();

  /// Time constant of the exponential approach (seconds). A single notch
  /// settles in roughly 3x this (~270ms).
  static const double tau = 0.09;

  /// Multiplier applied to the wheel event's own delta (which already
  /// reflects the Windows lines-per-notch setting).
  static const double wheelMultiplier = 1.0;

  /// Maximum pending distance, in viewport heights.
  static const double maxPendingViewports = 3.0;

  /// Below this distance the animation snaps to the target and stops.
  static const double settleEpsilon = 0.5;
}

/// Scroll position that turns wheel deltas into one continuous eased glide
/// instead of jumping per notch. Fast ticks just push the target further.
class SmoothScrollPosition extends ScrollPositionWithSingleContext {
  SmoothScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  double _target = 0;
  bool _animating = false;
  bool _inTick = false;
  Duration? _lastTick;
  Ticker? _ticker;

  @override
  void pointerScroll(double delta) {
    if (!hasPixels || !hasContentDimensions) {
      super.pointerScroll(delta);
      return;
    }
    final min = minScrollExtent;
    final max = maxScrollExtent;
    final base = _animating ? _target : pixels;
    var next =
        (base + delta * SmoothScrollConfig.wheelMultiplier).clamp(min, max);
    final cap = viewportDimension * SmoothScrollConfig.maxPendingViewports;
    if ((next - pixels).abs() > cap) {
      next = pixels + cap * (next > pixels ? 1 : -1);
    }
    _target = next;
    _start();
  }

  void _start() {
    if (_animating) return;
    _animating = true;
    _lastTick = null;
    _ticker ??= Ticker(_onTick, debugLabel: 'smoothScroll');
    _ticker!.start();
  }

  void _stop() {
    _animating = false;
    _lastTick = null;
    _ticker?.stop();
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == null
        ? 1 / 60
        : ((elapsed - _lastTick!).inMicroseconds / 1e6).clamp(0.001, 0.05);
    _lastTick = elapsed;
    final k = 1 - math.exp(-dt / SmoothScrollConfig.tau);
    final next = pixels + (_target - pixels) * k;
    _inTick = true;
    if ((_target - next).abs() < SmoothScrollConfig.settleEpsilon) {
      jumpTo(_target);
      _inTick = false;
      _stop();
    } else {
      jumpTo(next);
      _inTick = false;
    }
  }

  @override
  void didStartScroll() {
    // A drag or keyboard scroll takes over: drop the pending glide and
    // resync the target to where the user actually is.
    if (!_inTick) {
      _stop();
      _target = pixels;
    }
    super.didStartScroll();
  }

  @override
  void goBallistic(double velocity) {
    // jumpTo() calls goBallistic(0) from inside our own tick; only a real
    // user scroll should cancel the glide.
    if (!_inTick) {
      _stop();
      _target = pixels;
    }
    super.goBallistic(velocity);
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _ticker = null;
    super.dispose();
  }
}

/// Controller that creates [SmoothScrollPosition]s.
class SmoothScrollController extends ScrollController {
  SmoothScrollController(
      {super.initialScrollOffset, super.keepScrollOffset, super.debugLabel});

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return SmoothScrollPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        ...super.dragDevices,
        PointerDeviceKind.mouse,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildScrollbar(
      BuildContext context, Widget child, ScrollableDetails details) {
    // No visible scrollbar anywhere; scrolling still works.
    return child;
  }
}
